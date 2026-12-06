--[[--
A word's definitions, in Foliore's window, as the web's card: by the word
(under it, above it when there is no room), the word in the titles' type, ✦ to
ask the AI about it (with the AI's key for the reader), a chip for each
language the definitions are in, and the definitions, with the words they link
to opening in the same window and ‹ to go back. A tap outside closes it.

It takes the place of KOReader's own window (DictQuickLookup) for Foliore's
books: KOReader still finds the word (its lookup, in the dictionaries the sync
brought, dictionaries.lua); install() hands what it found to this window.
Only the dictionaries of the book's language show when they have the word;
the others when they alone have it.
]]
local Device = require("device")
local Dictionaries = require("foliore/dictionaries")
local Geom = require("ui/geometry")
local GestureRange = require("ui/gesturerange")
local HtmlBoxWidget = require("ui/widget/htmlboxwidget")
local I18n = require("foliore/i18n")
local InputContainer = require("ui/widget/container/inputcontainer")
local Languages = require("foliore/languages")
local Store = require("foliore/store")
local Theme = require("foliore/theme")
local UIManager = require("ui/uimanager")
local Refresh = require("foliore/ui/refresh")
local logger = require("logger")
local util = require("util")
local Screen = Device.screen

local S = Theme.S

-- In the mockups' pixels: the window's width and margins, the space to the word, the chips.
local WIDTH, PAD, GAP, MARGIN, CHIP_H = 440, 22, 12, 8, 34

local Lookup = InputContainer:extend{
    name = "foliore_dictionary",
}

--- A language's name, as a chip says it (capitalised) or inside a sentence (as the language writes it there).
local function languageName(code, in_sentence)
    local ui = I18n.language()
    local name = Languages.name(code, ui)
    if in_sentence and (ui == "pt-BR" or ui == "es" or ui == "fr" or ui == "it") then
        local first = name:match("^[%z\1-\127\194-\244][\128-\191]*") or ""
        local ok, lower = pcall(function()
            return require("ffi/utf8proc").lowercase(first)
        end)
        name = (ok and lower or first:lower()) .. name:sub(#first + 1)
    end
    return name
end

--[[--
What KOReader found, as the window shows it: the dictionaries of the book's
language when they have the word (else all), grouped by the language of the
definitions, those in the book's language first (an English word explained in
English, then translated), each group { label, words (Wiktionary's code, or
nil), definitions (the same, or nil), entries = { { word, html, css, res, dict } } }.
]]
function Lookup.group(results, book_words)
    local known = {}
    for _, entry in pairs(Dictionaries.known()) do
        known[entry.name] = entry
    end
    local wanted = {}
    for _, code in ipairs(book_words or {}) do
        wanted[code] = true
    end
    local found, of_book = {}, false
    for _, result in ipairs(results or {}) do
        if not result.no_result and result.dict ~= "" and result.definition then
            local entry = known[result.dict]
            found[#found + 1] = { result = result, entry = entry }
            of_book = of_book or (entry and wanted[entry.words]) or false
        end
    end
    local groups, by_key = {}, {}
    for _, item in ipairs(found) do
        local entry = item.entry
        if not of_book or not entry or wanted[entry.words] then
            local key = entry and ("lang:" .. entry.definitions) or ("dict:" .. item.result.dict)
            local group = by_key[key]
            if not group then
                group = {
                    label = entry and languageName(entry.definitions) or item.result.dict,
                    words = entry and entry.words or nil,
                    definitions = entry and entry.definitions or nil,
                    entries = {},
                }
                by_key[key] = group
                groups[#groups + 1] = group
            end
            local result = item.result
            group.entries[#group.entries + 1] = {
                word = result.word,
                html = result.is_html and result.definition or nil,
                text = not result.is_html and result.definition or nil,
                css = result.css,
                res = result.dictionary_resource_directory,
                dict = result.dict,
            }
        end
    end
    -- The book's own language first; the others keep the order they came in.
    local own, others = {}, {}
    for _, group in ipairs(groups) do
        local list = group.definitions and wanted[group.definitions] and own or others
        list[#list + 1] = group
    end
    for _, group in ipairs(others) do
        own[#own + 1] = group
    end
    return own
end

--[[--
A font of KOReader's (fonts/noto) as MuPDF finds it from the folder it reads a
definition's pictures in: MuPDF knows Noto Sans by itself, but not Noto Serif,
and it looks for the fonts a style sheet names in that folder, so the path
climbs from there to the root and down to KOReader's fonts.
]]
local function fontUrl(from, file)
    local lfs = require("libs/libkoreader-lfs")
    local depth = select(2, from:gsub("/[^/]+", ""))
    return string.rep("../", depth) .. (lfs.currentdir() .. "/fonts/noto/" .. file):gsub("^/", "")
end

--[[--
The window's style sheet for MuPDF, which draws the definitions: a serif for
the text, as the web's card, the part of speech in italics, the sections'
names small, the linked words in the brass (underlined, as e-ink needs). It
comes after the dictionary's own, and wins over it.
]]
local function css(p, from)
    local faces = ""
    if from then
        for _, face in ipairs({ { "NotoSerif-Regular.ttf", "normal", "normal" }, { "NotoSerif-Italic.ttf", "normal", "italic" },
            { "NotoSerif-Bold.ttf", "bold", "normal" }, { "NotoSerif-BoldItalic.ttf", "bold", "italic" } }) do
            faces = faces .. string.format('@font-face { font-family: "Foliore Serif"; src: url("%s"); font-weight: %s; font-style: %s; }\n',
                fontUrl(from, face[1]), face[2], face[3])
        end
    end
    return faces .. string.format([[
@page { margin: 0; }
body { margin: 0; font-family: "Foliore Serif", serif; line-height: 1.4; color: %s; }
section, div { margin: 0; padding: 0; }
p { margin: 0.25em 0; }
h4 { font-family: 'Noto Sans'; font-size: 0.86em; font-style: italic; font-weight: normal; color: %s; margin: 0.7em 0 0.2em 0; }
section section h4, h5, h6 { font-family: 'Noto Sans'; font-size: 0.72em; font-style: normal; font-weight: bold; color: %s; margin: 1em 0 0.15em 0; }
ol, ul { margin: 0.2em 0; padding: 0 0 0 1.5em; }
li { margin: 0.15em 0; }
dl, dd { margin: 0; padding: 0; }
dd { margin: 0; }
a, .mw-parser-output a, section a { color: %s !important; text-decoration: underline !important; }
.ipa { font-family: 'Noto Sans'; }
.escopo, .skin-nightmode-reset-color { color: %s !important; }
table { border-collapse: collapse; font-size: 0.85em; }
td, th { padding: 0.1em 0.4em; border: 1px solid %s; }
.foliore-word { font-weight: bold; margin: 0.9em 0 0 0; }
.foliore-text { white-space: pre-wrap; }
]], p.hex.ink, p.hex.muted, p.hex.muted, p.hex.brass_ink, p.hex.muted, p.hex.line)
end

--- Text in capitals, its HTML entities (&nbsp;) as they were.
local function capitals(text)
    local ok, Utf8Proc = pcall(require, "ffi/utf8proc")
    if not ok then
        return text
    end
    local out = {}
    local last = 1
    for start, entity, stop in text:gmatch("()(&[#%w]+;)()") do
        out[#out + 1] = Utf8Proc.uppercase_dumb(text:sub(last, start - 1))
        out[#out + 1] = entity
        last = stop
    end
    out[#out + 1] = Utf8Proc.uppercase_dumb(text:sub(last))
    return table.concat(out)
end

--- A group's definitions as one HTML body (each word above its own, when there are several).
local function body(group)
    local function tidy(html)
        -- Wiktionary's empty paragraphs at the end of a section would make room for nothing.
        html = html:gsub("<p>%s*<br%s*/?>%s*</p>", ""):gsub("<p>%s*</p>", "")
        -- The names of the sections in capitals, as the web's (MuPDF has no text-transform).
        return (html:gsub("(<section>%s*)(<h[45][^>]*>.-</h[45]>)", function(open, heading)
            return open .. heading:gsub(">([^<]+)<", function(text)
                return ">" .. capitals(text) .. "<"
            end)
        end))
    end
    local parts = {}
    for _, entry in ipairs(group.entries) do
        if #group.entries > 1 then
            parts[#parts + 1] = '<p class="foliore-word">' .. util.htmlEscape(entry.word or "") .. "</p>"
        end
        if entry.html then
            parts[#parts + 1] = tidy(entry.html)
        else
            parts[#parts + 1] = '<p class="foliore-text">' .. util.htmlEscape(entry.text or "") .. "</p>"
        end
    end
    return table.concat(parts, "\n")
end

--[[--
Lookup:new{ word, results, boxes (the word's on the screen), book_words (the
codes of the book's language), ask (the ✦'s action, or nil), onFollow(word,
dict) (a linked word: looks it up), onClose }.
]]
function Lookup:init()
    local sw, sh = Screen:getWidth(), Screen:getHeight()
    self.dimen = Geom:new{ x = 0, y = 0, w = sw, h = sh }
    self.trail = { { word = self.word, groups = Lookup.group(self.results, self.book_words), tab = 1 } }
    if Device:isTouchDevice() then
        local everywhere = { GestureRange:new{ ges = "tap", range = self.dimen } }
        self.ges_events = {
            TapLookup = everywhere,
            SwipeLookup = { GestureRange:new{ ges = "swipe", range = self.dimen } },
            HoldLookup = { GestureRange:new{ ges = "hold", range = self.dimen } },
        }
    end
    if Device:hasKeys() then
        self.key_events = {
            NextLookup = { { Device.input.group.PgFwd } },
            PrevLookup = { { Device.input.group.PgBack } },
            CloseLookup = { { Device.input.group.Back } },
        }
    end
    self:layout()
end

function Lookup:current()
    return self.trail[#self.trail]
end

--- Where everything is, for what the window shows now: the head, the chips, the definitions (as tall as they need).
function Lookup:layout()
    local sw, sh = Screen:getWidth(), Screen:getHeight()
    local level = self:current()
    local group = level.groups[level.tab]
    local w = math.min(S(WIDTH), sw - 2 * S(MARGIN))
    local inner = w - 2 * S(PAD)
    self.face_word = Theme.face(Theme.SERIF, 30)
    self.face_small = Theme.face(Theme.SANS, 13.5)
    self.face_chip = Theme.face(Theme.SANS, 14)
    self.face_chip_on = Theme.face(Theme.SANS_BOLD, 14)

    local head = S(64)
    local other = group and group.words and not self:ofBook(group.words) and languageName(group.words) or nil
    self.other = other
    local chips = #level.groups > 1 and (S(CHIP_H) + S(12)) or 0
    local top = head + (other and S(22) or 0) + chips
    local bottom = S(16)

    -- The room by the word: under it, else above it, else the larger side.
    local word = Geom.boundingBox(self.boxes or {}) or Geom:new{ x = math.floor(sw / 2), y = math.floor(sh / 3), w = 0, h = 0 }
    local below = sh - S(MARGIN) - (word.y + word.h + S(GAP))
    local above = word.y - S(GAP) - S(MARGIN)
    local most = math.min(S(560), math.max(below, above))

    if self.html then
        self.html:free()
        self.html = nil
    end
    local body_h
    if group then
        local most_body = math.max(S(80), most - top - bottom)
        self.html = HtmlBoxWidget:new{ dimen = Geom:new{ x = 0, y = 0, w = inner, h = most_body } }
        local p = Theme.palette()
        local first = group.entries[1]
        -- The folder MuPDF reads from: the dictionary's pictures, or KOReader's own folder (for the fonts).
        local from = first.res or require("libs/libkoreader-lfs").currentdir()
        local style = (first.css or "") .. "\n" .. css(p, from)
        local ok, err = pcall(self.html.setContent, self.html, body(group), style, S(16.5), false, false, from)
        if not ok then
            logger.warn("Foliore: the definitions could not be drawn", err)
        end
        if self.html.page_count == 1 then
            -- It fits: the window is as tall as the definitions (no second MuPDF layout needed,
            -- as HtmlBoxWidget renders lazily to self.dimen on first paint).
            local used = self.html:getSinglePageHeight() or most_body
            body_h = math.min(most_body, used + S(6))
            if body_h < most_body then
                self.html.dimen.h = body_h
            end
        else
            body_h = most_body
        end
        self.html.page_number = math.min(level.page or 1, self.html.page_count)
        level.page = self.html.page_number
    else
        -- No definitions: why, in as many lines as it takes.
        local text
        if level.missing then
            text = I18n.t("dictionary.missing", { language = languageName(level.missing, true) })
        else
            text = I18n.t("dictionary.notFound", { word = level.word or "" })
        end
        self.face_note = Theme.face(Theme.SANS, 15)
        self.note = Theme.wrap(text, self.face_note, inner)
        body_h = S(6) + #self.note * S(22)
    end
    local h = top + body_h + bottom

    local y
    if h <= below then
        y = word.y + word.h + S(GAP)
        self.below = true
    elseif h <= above then
        y = word.y - S(GAP) - h
        self.below = false
    elseif below >= above then
        y = sh - S(MARGIN) - h
        self.below = true
    else
        y = S(MARGIN)
        self.below = false
    end
    local x = math.max(S(MARGIN), math.min(sw - S(MARGIN) - w, word.x + math.floor(word.w / 2) - math.floor(w / 2)))
    local before = self.box
    self.box = Geom:new{ x = x, y = y, w = w, h = h }
    self.top = top
    self.body = Geom:new{ x = x + S(PAD), y = y + top, w = inner, h = body_h }
    return before
end

function Lookup:ofBook(words)
    for _, code in ipairs(self.book_words or {}) do
        if code == words then
            return true
        end
    end
    return #(self.book_words or {}) == 0
end

function Lookup:paintTo(bb)
    local ok, err = xpcall(self.paint, debug.traceback, self, bb)
    if not ok then
        logger.err("Foliore: painting the definitions failed:", err)
    end
end

--- A chip: the language's name in a pill, filled when it is the one shown.
local function chip(bb, p, x, y, w, h, label, on, face, face_on)
    local line = math.max(1, S(1))
    if on then
        Theme.pill(bb, x, y, w, h, p.on_border)
        Theme.pill(bb, x + line, y + line, w - 2 * line, h - 2 * line, p.on_bg)
    else
        Theme.pill(bb, x, y, w, h, p.field)
        Theme.pill(bb, x + line, y + line, w - 2 * line, h - 2 * line, p.bg)
    end
    local f = on and face_on or face
    Theme.text(bb, x + math.floor((w - Theme.textWidth(label, f)) / 2), y + math.floor(h / 2) + S(5), label, f,
        on and p.on_ink or p.ink)
end

function Lookup:paint(bb)
    local p = Theme.palette()
    local box = self.box
    local level = self:current()
    local group = level.groups[level.tab]
    self.targets = {}
    Theme.roundRect(bb, box.x, box.y, box.w, box.h, p.bg, S(10))
    Theme.border(bb, box.x, box.y, box.w, box.h, math.max(1, S(1.5)), p.ink, S(10))

    local left = box.x + S(PAD)
    local right = box.x + box.w - S(PAD)
    if #self.trail > 1 then
        Theme.paintIcon(bb, "back", left - S(4), box.y + S(20), S(26), p.hex.ink)
        self.targets[#self.targets + 1] = { x = box.x, y = box.y, w = S(56), h = S(64), action = function()
            self:back()
        end }
        left = left + S(32)
    end
    if self.ask then
        Theme.paintIcon(bb, "auto-awesome", right - S(26), box.y + S(19), S(26), p.hex.brass)
        self.targets[#self.targets + 1] = { x = right - S(48), y = box.y, w = S(48) + S(PAD), h = S(64), action = function()
            self:close()
            self.ask(self:current().word)
        end }
    end
    local headword = group and group.entries[1] and group.entries[1].word or level.word or ""
    -- Composed accents (ó, not o and ´): the titles' type draws each character apart.
    local composed, Utf8Proc = pcall(require, "ffi/utf8proc")
    if composed then
        headword = Utf8Proc.normalize_NFC(headword) or headword
    end
    Theme.text(bb, left, box.y + S(46), headword, self.face_word, p.ink, right - left - (self.ask and S(40) or 0))

    local y = box.y + S(64)
    if self.other then
        Theme.text(bb, box.x + S(PAD), y + S(8), self.other, self.face_small, p.muted, box.w - 2 * S(PAD))
        y = y + S(22)
    end
    if #level.groups > 1 then
        local x = box.x + S(PAD)
        for index, each in ipairs(level.groups) do
            local on = index == level.tab
            local cw = Theme.textWidth(each.label, on and self.face_chip_on or self.face_chip) + S(32)
            if x + cw > right then
                break
            end
            chip(bb, p, x, y, cw, S(CHIP_H), each.label, on, self.face_chip, self.face_chip_on)
            self.targets[#self.targets + 1] = { x = x, y = y - S(6), w = cw, h = S(CHIP_H) + S(12), action = function()
                self:showTab(index)
            end }
            x = x + cw + S(8)
        end
        y = y + S(CHIP_H) + S(12)
    end

    local b = self.body
    if self.html then
        self.html:paintTo(bb, b.x, b.y)
        if self.html.page_count > 1 then
            -- Where the definitions are: a thin bar on the right, as a list's.
            local track_x = box.x + box.w - S(9)
            local share = b.h / self.html.page_count
            Theme.rect(bb, track_x, b.y, math.max(1, S(2)), b.h, p.line)
            Theme.rect(bb, track_x - math.max(0, S(0.5)), b.y + math.floor(share * (self.html.page_number - 1)),
                math.max(2, S(3)), math.max(S(12), math.floor(share)), p.muted)
        end
    else
        for i, line in ipairs(self.note or {}) do
            Theme.text(bb, b.x, b.y + S(16) + (i - 1) * S(22), line, self.face_note, p.muted, b.w)
        end
    end
end

--- Repaints the window, and the page where it was when it moved or changed size.
function Lookup:refresh(before)
    local region = before and before:combine(self.box) or self.box
    if before and (before.h ~= self.box.h or before.y ~= self.box.y) then
        UIManager:setDirty("all", "ui", region)
    else
        UIManager:setDirty(self, "ui", region)
    end
end

function Lookup:showTab(index)
    local level = self:current()
    if level.tab == index then
        return
    end
    level.tab = index
    level.page = 1
    self:refresh(self:layout())
end

--- A linked word's definitions, found: shown in the window, ‹ goes back.
function Lookup:push(word, results)
    self.following = nil
    local groups = Lookup.group(results, nil)
    if #groups == 0 then
        return
    end
    self.trail[#self.trail + 1] = { word = word, groups = groups, tab = 1 }
    self:refresh(self:layout())
end

function Lookup:back()
    if #self.trail > 1 then
        table.remove(self.trail)
        self:refresh(self:layout())
    end
end

function Lookup:turn(delta)
    local html = self.html
    if not html or html.page_count <= 1 then
        return false
    end
    local page = math.max(1, math.min(html.page_count, html.page_number + delta))
    if page == html.page_number then
        return false
    end
    html:freeBb()
    html:setPageNumber(page)
    self:current().page = page
    UIManager:setDirty(self, "ui", self.body)
    return true
end

function Lookup:onTapLookup(_, ges)
    local pos = ges.pos
    if not pos:intersectWith(self.box) then
        self:close()
        return true
    end
    for i = #(self.targets or {}), 1, -1 do
        local t = self.targets[i]
        if pos.x >= t.x and pos.x < t.x + t.w and pos.y >= t.y and pos.y < t.y + t.h then
            t.action()
            return true
        end
    end
    if self.html and pos:intersectWith(self.body) then
        local link = self.html:getLinkByPosition({ x = pos.x - self.body.x, y = pos.y - self.body.y })
        local uri = link and link.uri
        local word = uri and (uri:match("^bword://(.+)$") or (not uri:find("://", 1, true) and uri))
        if word and word ~= "" and self.onFollow then
            local level = self:current()
            local group = level.groups[level.tab]
            self.following = true
            self.onFollow(util.htmlEntitiesToUtf8 and util.htmlEntitiesToUtf8(word) or word, group.entries[1].dict)
            return true
        end
        -- A tap on the definitions turns their page, as a tap on a book's: the right half on, the left back.
        self:turn(pos.x >= self.body.x + self.body.w / 2 and 1 or -1)
    end
    return true
end

function Lookup:onSwipeLookup(_, ges)
    if not ges.pos:intersectWith(self.box) then
        self:close()
        return true
    end
    local d = ges.direction
    if d == "north" or d == "west" or d == "northwest" or d == "southwest" then
        self:turn(1)
    elseif d == "south" or d == "east" or d == "northeast" or d == "southeast" then
        self:turn(-1)
    end
    return true
end

function Lookup:onHoldLookup(_, ges)
    if not ges.pos:intersectWith(self.box) then
        self:close()
    end
    return true
end

function Lookup:onNextLookup()
    self:turn(1)
    return true
end

function Lookup:onPrevLookup()
    self:turn(-1)
    return true
end

function Lookup:onCloseLookup()
    if #self.trail > 1 then
        self:back()
    else
        self:close()
    end
    return true
end

function Lookup:show()
    UIManager:show(self, "ui", self.box)
    return self
end

function Lookup:close()
    if self.closed then
        return
    end
    self.closed = true
    UIManager:close(self, Refresh.WINDOW, self.box)
    if self.html then
        self.html:free()
        self.html = nil
    end
    if self.onClose then
        self.onClose()
    end
end

--[[--
Foliore's window instead of KOReader's, in a book of Foliore's: the reader's
dictionary hands it what it found. plugin: Foliore in the reader (main.lua).
]]
function Lookup.install(plugin)
    local dictionary = plugin.ui and plugin.ui.dictionary
    if not dictionary or dictionary.foliore_window then
        return
    end
    dictionary.foliore_window = true
    local own = dictionary.showDict
    dictionary.showDict = function(this, word, results, boxes, link, dict_close_callback)
        if not plugin.reading then
            return own(this, word, results, boxes, link, dict_close_callback)
        end
        local ok, err = pcall(Lookup.open, plugin, this, word, results, boxes, dict_close_callback)
        if not ok then
            logger.warn("Foliore: the definitions could not open", err)
            return own(this, word, results, boxes, link, dict_close_callback)
        end
    end
    -- As on the web, the word and its forms (the dictionaries know them), not words that only look alike,
    -- and no word found says so in the window (not in KOReader's offer of a fuzzy search).
    dictionary.disable_fuzzy_search = true
    local offer = dictionary.showNoResultsDialog
    dictionary.showNoResultsDialog = function(this, ...)
        if not plugin.reading then
            return offer(this, ...)
        end
        this:dismissLookupInfo()
        return false
    end
    Lookup.prefer(plugin.ui)
end

--- The codes of the words of the book's language (Foliore's details, else the EPUB's).
local function bookWords(plugin)
    local book = plugin.reading and Store.book(plugin.reading.id)
    local language = book and book.language
    if not language or language == "" then
        language = plugin.ui.doc_props and plugin.ui.doc_props.language
    end
    return Dictionaries.wordsFor(language)
end

--[[--
The dictionaries of the book's language first, in KOReader's own lookup too
(a book's preferred dictionaries): those defined in the book's language, then
in the order of the definitions' languages.
]]
function Lookup.prefer(ui)
    local plugin = ui and ui.foliore
    local dictionary = ui and ui.dictionary
    if not plugin or not plugin.reading or not dictionary then
        return
    end
    local words = bookWords(plugin)
    local wanted = {}
    for _, code in ipairs(words) do
        wanted[code] = true
    end
    -- Defined in the book's own language first, then as the reader orders them.
    local rank, count = {}, 0
    for _, list in ipairs({ words, Dictionaries.order() }) do
        for _, code in ipairs(list) do
            if not rank[code] then
                count = count + 1
                rank[code] = count
            end
        end
    end
    local mine = {}
    for _, entry in pairs(Dictionaries.known()) do
        if wanted[entry.words] then
            mine[#mine + 1] = entry
        end
    end
    table.sort(mine, function(a, b)
        local ra, rb = rank[a.definitions] or 99, rank[b.definitions] or 99
        if ra ~= rb then
            return ra < rb
        end
        return a.id < b.id
    end)
    local names = {}
    for _, entry in ipairs(mine) do
        names[#names + 1] = entry.name
    end
    dictionary.preferred_dictionaries = names
    dictionary:updateSdcvDictNamesOptions()
end
Dictionaries.prefer = Lookup.prefer

function Lookup.open(plugin, dictionary, word, results, boxes, dict_close_callback)
    dictionary:dismissLookupInfo()
    if results and results.lookup_cancelled then
        if dictionary.highlight then
            dictionary.highlight:clear()
        end
        return
    end
    local window = plugin.lookup
    if window and not window.closed and window.following then
        window:push(word, results)
        return
    end
    if window and not window.closed then
        window.onClose = nil
        window:close()
    end
    local highlight = dictionary.highlight
    local selected = highlight and highlight.selected_text
    local words = bookWords(plugin)
    local ask
    if require("foliore/ai").reader() and selected then
        ask = function()
            plugin:askAbout(selected)
            if highlight then
                highlight:clear()
            end
        end
    end
    window = Lookup:new{
        word = word,
        results = results,
        boxes = boxes,
        book_words = words,
        ask = ask,
        onFollow = function(linked, dict)
            local Trapper = require("ui/trapper")
            Trapper:wrap(function()
                dictionary:stardictLookup(linked, { dict }, false, nil, nil)
            end)
        end,
        onClose = function()
            plugin.lookup = nil
            if highlight then
                highlight:clear()
            end
            if dict_close_callback then
                dict_close_callback()
            end
        end,
    }
    local level = window:current()
    if #level.groups == 0 then
        -- No definition: the book's language may have no dictionary here yet.
        local have = false
        local wanted = {}
        for _, code in ipairs(words) do
            wanted[code] = true
        end
        for _, entry in pairs(Dictionaries.known()) do
            have = have or wanted[entry.words] or false
        end
        if not have and words[1] then
            level.missing = words[1]
            window:layout()
        end
    end
    plugin.lookup = window
    window:show()
end

return Lookup
