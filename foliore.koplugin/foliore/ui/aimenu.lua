--[[--
The ✦'s menu (mockup 02): talking about the library (and, on a book's page,
about the book), the two newest conversations, and all of them. A small
window under the ✦; a tap outside closes it.
]]
local Ai = require("foliore/ai")
local Covers = require("foliore/ui/covers")
local Device = require("device")
local Geom = require("ui/geometry")
local GestureRange = require("ui/gesturerange")
local I18n = require("foliore/i18n")
local InputContainer = require("ui/widget/container/inputcontainer")
local Store = require("foliore/store")
local Theme = require("foliore/theme")
local UIManager = require("ui/uimanager")
local Refresh = require("foliore/ui/refresh")
local logger = require("logger")
local Screen = Device.screen

local S = Theme.S

local RECENT = 2

local AiMenu = InputContainer:extend{
    name = "foliore_ai_menu",
}

--- What a conversation is about, over its words: the library, or its book's title.
function AiMenu.label(conversation)
    if conversation.kind == "library" then
        return I18n.t("chat.libraryKind")
    end
    local book = Store.book(conversation.bookIds[1])
    return book and book.title or ""
end

--- Its words: its name (the first question), or what was said last ("You:" before the reader's own).
function AiMenu.words(conversation)
    local summary = type(conversation.summary) == "table" and conversation.summary or {}
    local text = tostring(summary.title or summary.text or ""):gsub("%*%*", ""):gsub("%s+", " ")
    if not summary.title and summary.who == "me" and text ~= "" then
        text = I18n.t("chat.you") .. " " .. text
    end
    return text
end

--[[--
AiMenu:new{ anchor (the ✦'s place), book (the book whose page it opens on),
onLibrary, onBook, onConversation(conversation), onAll, onClose }.
]]
function AiMenu:init()
    local sw, sh = Screen:getWidth(), Screen:getHeight()
    self.dimen = Geom:new{ x = 0, y = 0, w = sw, h = sh }
    self.list = Ai.kept()
    self:place()
    if Device:isTouchDevice() then
        self.ges_events = {
            TapMenu = { GestureRange:new{ ges = "tap", range = self.dimen } },
        }
    end
end

--- The rows: what each says and does, and its height.
function AiMenu:rows()
    local rows = {}
    if self.book and Ai.reader() and Store.readable(self.book.id) then
        rows[#rows + 1] = { kind = "start", icon = "read", label = I18n.t("chat.bookOpen"), action = self.onBook, h = S(80) }
    end
    rows[#rows + 1] = { kind = "start", icon = "question-answer", label = I18n.t("chat.libraryOpen"), action = self.onLibrary, h = S(80) }
    for i = 1, math.min(RECENT, #self.list) do
        local conversation = self.list[i]
        rows[#rows + 1] = { kind = "recent", conversation = conversation, h = S(84), action = function()
            self.onConversation(conversation)
        end }
    end
    if #self.list > 0 then
        rows[#rows + 1] = { kind = "all", label = I18n.t("chat.all"), action = self.onAll, h = S(60) }
    end
    return rows
end

function AiMenu:place()
    local sw = Screen:getWidth()
    local width = math.min(S(412), sw - S(24))
    local height = S(6)
    for _, row in ipairs(self:rows()) do
        height = height + row.h
    end
    height = height + S(6)
    local x = math.min(sw - S(26) - width, self.anchor.x + self.anchor.w - width + S(70))
    x = math.max(S(12), x)
    self.box = Geom:new{ x = x, y = self.anchor.y + self.anchor.h + S(10), w = width, h = height }
end

function AiMenu:paintTo(bb)
    local ok, err = xpcall(self.paint, debug.traceback, self, bb)
    if not ok then
        logger.err("Foliore: painting the ✦'s menu failed:", err)
    end
end

function AiMenu:paint(bb)
    local p = Theme.palette()
    local box = self.box
    Theme.roundRect(bb, box.x, box.y, box.w, box.h, p.bg, S(10))
    local title = Theme.face(Theme.SANS_BOLD, 16)
    local small = Theme.face(Theme.SANS, 13)
    local x0, x1 = box.x + S(16), box.x + box.w - S(16)
    local y = box.y + S(6)
    self.hits = {}
    local rows = self:rows()
    for i, row in ipairs(rows) do
        local mid = y + math.floor(row.h / 2)
        local text_x = x0 + S(44) + S(18)
        if row.kind == "start" then
            Theme.border(bb, x0, mid - S(22), S(44), S(44), math.max(1, S(1)), p.line, S(22))
            Theme.paintIcon(bb, row.icon, x0 + S(11), mid - S(11), S(22), p.hex.ink)
            Theme.text(bb, text_x, mid + S(6), row.label, title, p.ink, x1 - S(30) - text_x)
        elseif row.kind == "recent" then
            local conversation = row.conversation
            if conversation.kind == "library" then
                Theme.border(bb, x0, mid - S(22), S(44), S(44), math.max(1, S(1)), p.line, S(10))
                Theme.paintIcon(bb, "library", x0 + S(11), mid - S(11), S(22), p.hex.ink)
            else
                local book = Store.book(conversation.bookIds[1])
                if book then
                    Covers.paint(bb, book, x0 + S(7), mid - S(23), S(30), S(46), false, S(2))
                end
            end
            Theme.text(bb, text_x, mid - S(14), AiMenu.label(conversation), small, p.muted, x1 - S(30) - text_x)
            local lines = Theme.wrap(AiMenu.words(conversation), title, x1 - S(30) - text_x, 2)
            for j, line in ipairs(lines) do
                Theme.text(bb, text_x, mid + S(10) + (j - 1) * S(21) - (#lines - 1) * S(4), line, title, p.ink)
            end
        else
            Theme.text(bb, x0, mid + S(6), row.label, title, p.ink, x1 - S(30) - x0)
        end
        Theme.paintIcon(bb, "chevron-right", x1 - S(22), mid - S(11), S(22), p.hex.ink)
        self.hits[#self.hits + 1] = { y = y, h = row.h, action = row.action }
        -- A line under the first rows and over "All conversations".
        local nxt = rows[i + 1]
        if nxt and (row.kind == "start" and nxt.kind ~= "start" or nxt.kind == "all") then
            Theme.rect(bb, x0, y + row.h, x1 - x0, math.max(1, S(1)), p.line)
        end
        y = y + row.h
    end
    Theme.border(bb, box.x, box.y, box.w, box.h, math.max(1, S(1.5)), p.ink, S(10))
end

function AiMenu:onTapMenu(_, ges)
    local pos = ges.pos
    local box = self.box
    local hit
    if pos.x >= box.x and pos.x < box.x + box.w then
        for _, row in ipairs(self.hits or {}) do
            if pos.y >= row.y and pos.y < row.y + row.h then
                hit = row
            end
        end
    end
    self:close()
    if hit and hit.action then
        hit.action()
    end
    return true
end

--- The newest conversations came: the menu shows them.
function AiMenu:update(list)
    if self.closed or not list then
        return
    end
    local before = self.box
    self.list = list
    self:place()
    UIManager:setDirty("all", "ui", before:combine(self.box))
end

function AiMenu:show()
    UIManager:show(self, "ui", self.box)
    Ai.list(function(list)
        self:update(list)
    end)
    return self
end

function AiMenu:close()
    if self.closed then
        return
    end
    self.closed = true
    UIManager:close(self, Refresh.WINDOW, self.box)
    if self.onClose then
        self.onClose()
    end
end

return AiMenu
