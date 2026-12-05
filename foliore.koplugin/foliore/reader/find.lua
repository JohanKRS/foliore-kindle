--[[--
Searching the book, as the web's reader does: a word or a phrase, typed with
the Kindle's keyboard, found everywhere in the book (up to 250 places, case
and accents aside), each with its chapter and the words around it. A tap
goes there, the words found marked on the page.
]]
local I18n = require("foliore/i18n")
local InputText = require("ui/widget/inputtext")
local Panel = require("foliore/reader/panel")
local Theme = require("foliore/theme")
local UIManager = require("ui/uimanager")
local logger = require("logger")

local S = Theme.S

local MAX = 250
-- Case and accents aside, as KOReader's own search does by default.
local FLAGS = 0x01FF
-- After the last key, the search waits this long for the next.
local WAIT = 1

local Find = Panel:extend{
    name = "foliore_find",
    anchor = "top-right",
    max_h = 430,
    head_h = 56,
}

--- Find:new{ ui (the ReaderUI), state (kept by the book while it is open: the query last searched and the result last gone to), onGo, onClose }.
function Find:prepare()
    self.state = self.state or {}
    local query = self.state.query
    self.results = {}
    self.list = {}
    -- Named before the field, which calls back already while it is made.
    self.search_later = function()
        self:search()
    end
    self.input = InputText:new{
        text = query or "",
        hint = I18n.t("reader.searchHint"),
        face = Theme.face(Theme.SANS, 15),
        width = self.box.w - S(48) - S(56),
        bordersize = 0,
        padding = 0,
        margin = 0,
        focused = true,
        parent = self,
        scroll = false,
        strike_callback = function()
            self:later()
        end,
        enter_callback = function()
            self:search()
            self.input:onCloseKeyboard()
        end,
    }
    self[1] = self.input
    if query and query ~= "" then
        self:search()
        if self.state.index and self.list[self.state.index] then
            self:reveal(self.state.index)
        end
    end
end

function Find:header(bb, p, box)
    local height = S(56)
    local field = { x = box.x + S(12), y = box.y + S(8), w = box.w - S(24), h = S(40) }
    Theme.border(bb, field.x, field.y, field.w, field.h, math.max(1, S(1)), p.field, math.floor(field.h / 2))
    Theme.paintIcon(bb, "search", field.x + S(14), field.y + S(9), S(22), p.hex.muted)
    local size = self.input:getSize()
    self.input:paintTo(bb, field.x + S(46), field.y + math.floor((field.h - size.h) / 2))
    self:tap(field.x, field.y, field.w - S(44), field.h, function()
        self.input:onShowKeyboard()
    end)
    if self.input:getText() ~= "" then
        Theme.paintIcon(bb, "close", field.x + field.w - S(34), field.y + S(9), S(22), p.hex.muted)
        self:tap(field.x + field.w - S(44), field.y, S(44), field.h, function()
            self.input:setText("")
            self.results = {}
            self.list = {}
            self.empty = nil
            self.searched = nil
            self.state.query, self.state.index = nil, nil
            self.ui.document:clearSelection()
            self:refresh()
            self.input:onShowKeyboard()
        end)
    end
    return height
end

function Find:rows()
    return self.list
end

function Find:later()
    UIManager:unschedule(self.search_later)
    UIManager:scheduleIn(WAIT, self.search_later)
end

--- Searches the book for the text typed (two letters at least).
function Find:search()
    UIManager:unschedule(self.search_later)
    if self.closed then
        return
    end
    local text = self.input:getText():gsub("^%s+", ""):gsub("%s+$", "")
    if #text < 2 then
        self.results, self.list, self.empty, self.searched = {}, {}, nil, nil
        self.state.query, self.state.index = nil, nil
        self:refresh()
        return
    end
    if text == self.searched then
        return
    end
    self.searched = text
    if text ~= self.state.query then
        self.state.query, self.state.index = text, nil
    end
    local ok, results = pcall(self.ui.document.findAllText, self.ui.document, text, true, 5, MAX, false, FLAGS)
    if not ok then
        logger.warn("Foliore: the search failed", results)
        results = nil
    end
    self.results = results or {}
    self:build()
    self.offset = 0
    self:refresh()
end

--- Whether the text ends in a letter or a digit (Latin, Greek or Cyrillic), not a mark like "—" or "»".
local function endsInLetter(text)
    if text:match("%w$") then
        return true
    end
    local lead = text:match("([\192-\255])[\128-\191]*$")
    return lead ~= nil and lead:byte() >= 195 and lead:byte() <= 213
end

local function tail(text, face, width)
    if Theme.textWidth(text, face) <= width then
        return text
    end
    local words = {}
    for word in text:gmatch("%S+") do
        words[#words + 1] = word
    end
    while #words > 1 do
        table.remove(words, 1)
        local candidate = "…" .. table.concat(words, " ")
        if Theme.textWidth(candidate, face) <= width then
            return candidate
        end
    end
    return ""
end

function Find:build()
    local document = self.ui.document
    local face = Theme.face(Theme.SANS, 14.5)
    local bold = Theme.face(Theme.SANS_BOLD, 14.5)
    local small = Theme.face(Theme.SANS, 12.5)
    local width = self.box.w - S(40)
    self.list = {}
    for index, item in ipairs(self.results) do
        local page = document:getPageFromXPointer(item.start)
        local chapter = (self.ui.toc:getTocTitleByPage(page) or ""):gsub("%s+", " ")
        local word = (item.matched_word_prefix or "") .. (item.matched_text or "") .. (item.matched_word_suffix or "")
        local before = (item.prev_text or ""):gsub("%s+", " ")
        -- The words before end with the space before the word found, or touch it.
        local spaced = before:match(" $") and " " or ""
        -- A letter touching the word found is the end of a heading or a paragraph before it.
        if spaced == "" and endsInLetter(before) then
            spaced = " "
        end
        before = before:gsub("^ ", ""):gsub(" $", "")
        local after = (item.next_text or ""):gsub("%s+", " ")
        self.list[#self.list + 1] = {
            height = S(64),
            paint = function(bb, p, x, y, w)
                if index == self.state.index then
                    Theme.rect(bb, x + S(8), y + S(10), math.max(2, S(3)), S(46), p.brass)
                end
                Theme.text(bb, x + S(20), y + S(24), chapter, small, p.muted, width)
                local word_w = math.min(Theme.textWidth(word, bold), width)
                local room = width - word_w
                local left = tail(before, face, math.floor(room * 0.45))
                if left ~= "" then
                    left = left .. spaced
                end
                local tx = x + S(20)
                tx = tx + Theme.text(bb, tx, y + S(48), left, face, p.ink)
                tx = tx + Theme.text(bb, tx, y + S(48), word, bold, p.ink, width)
                local rest = x + S(20) + width - tx
                if rest > S(12) and after ~= "" then
                    local sep = after:match("^[%s%p]") and "" or " "
                    Theme.text(bb, tx, y + S(48), sep .. after, face, p.ink, rest)
                end
            end,
            action = function()
                self:go(item, index)
            end,
        }
    end
    self.empty = #self.list == 0 and self.searched and I18n.t("reader.noResults") or nil
end

function Find:go(item, index)
    self:close()
    local ui = self.ui
    ui.link:addCurrentLocationToStack()
    ui.rolling:onGotoXPointer(item.start, item.start)
    ui.document:getTextFromXPointers(item.start, item["end"], true)
    self.state.index = index
    if self.onGo then
        self.onGo()
    end
end

function Find:show()
    Panel.show(self)
    if #self.list == 0 then
        self.input:onShowKeyboard()
    end
    return self
end

function Find:onClosing()
    UIManager:unschedule(self.search_later)
    self.input:onCloseKeyboard()
end

return Find
