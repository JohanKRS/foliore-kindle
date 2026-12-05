--[[--
The library: every book of the account in a grid of three that scrolls, as on
the web (the covers whole, in their own proportions, bottoms in line; the
title, the author and the series under each). The header searches; the bottom
bar goes to the book being read and to the account.

Only the rows in view are painted, and the covers are decoded as they come into
view, so a library of thousands of books scrolls as one of ten.
]]
local Base = require("foliore/ui/base")
local Chrome = require("foliore/ui/chrome")
local Covers = require("foliore/ui/covers")
local I18n = require("foliore/i18n")
local Notification = require("ui/widget/notification")
local Store = require("foliore/store")
local Sync = require("foliore/sync")
local Theme = require("foliore/theme")
local UIManager = require("ui/uimanager")

local S = Theme.S

local Library = Base:extend{
    name = "foliore_library",
}

local FINISHED = 0.995

--- The book being read: opened and not at its end, the last one read first (as the web's Continue reading).
function Library.current()
    local best
    for _, book in ipairs(Store.books()) do
        local r = book.reading
        if r and r.lastReadAt and not (r.fraction and r.fraction >= FINISHED) and not r.abandonedAt
            and (not r.finishedAt or r.lastReadAt > r.finishedAt) then
            if not best or r.lastReadAt > best.reading.lastReadAt then
                best = book
            end
        end
    end
    return best
end

--- Where the mark after the title stands: "read", "abandoned" or "unread".
function Library.state(book)
    local r = book.reading
    if r and r.abandonedAt then
        return "abandoned"
    end
    return r and r.finishedAt and "read" or "unread"
end

--- How far a book being read was read, or nil (a book read or abandoned shows none).
function Library.progress(book)
    local r = book.reading
    if not r or not r.fraction or r.fraction <= 0 or r.abandonedAt then
        return nil
    end
    if r.finishedAt and not (r.lastReadAt and r.lastReadAt > r.finishedAt and r.fraction < FINISHED) then
        return nil
    end
    return r.fraction
end

function Library.series(book)
    if not book.seriesName or book.seriesName == "" then
        return nil
    end
    if book.seriesIndex then
        local index = tonumber(book.seriesIndex)
        if index and index == math.floor(index) then
            index = string.format("%d", index)
        end
        return I18n.t("series", { name = book.seriesName, index = index or book.seriesIndex })
    end
    return book.seriesName
end

-- Letters with accents, as their plain letter, so "acao" finds "Ação".
local PLAIN = {}
for plain, accented in pairs({
    a = "áàâãäåā", c = "çćč", e = "éèêëēė", i = "íìîïī", n = "ñń", o = "óòôõöøō", u = "úùûüū", y = "ýÿ",
}) do
    for char in accented:gmatch("[\192-\244][\128-\191]*") do
        PLAIN[char] = plain
    end
end

local function fold(text)
    text = (text or ""):lower()
    -- Capitals with accents (À to Þ) to lower case, then to their plain letter.
    text = text:gsub("\195([\128-\158])", function(second)
        return "\195" .. string.char(second:byte() + 32)
    end)
    text = text:gsub("[\195-\197][\128-\191]", function(char)
        return PLAIN[char] or char
    end)
    return text
end

local function searchText(book)
    if not book._search then
        local parts = { book.title or "", book.subtitle or "", book.seriesName or "" }
        for _, author in ipairs(book.authors or {}) do
            parts[#parts + 1] = author
        end
        book._search = fold(table.concat(parts, " "))
    end
    return book._search
end

function Library:setup()
    self.query = self.query or ""
    self.offset = 0
    self.status = nil
    self.sync_progress = nil
    self.unlisten = Sync.listen(function(event)
        self:onSync(event)
    end)
    self:layout()
    if Sync.running and Sync.progress then
        self:onSync(Sync.progress)
    end
end

function Library:onCloseWidget()
    if self.unlisten then
        self.unlisten()
        self.unlisten = nil
    end
end

--- The books shown: all of them, or those the search finds.
function Library:list()
    local books = Store.books()
    local words = {}
    for word in fold(self.query):gmatch("%S+") do
        words[#words + 1] = word
    end
    if #words == 0 then
        return books
    end
    local found = {}
    for _, book in ipairs(books) do
        local text = searchText(book)
        local all = true
        for _, word in ipairs(words) do
            if not text:find(word, 1, true) then
                all = false
                break
            end
        end
        if all then
            found[#found + 1] = book
        end
    end
    return found
end

local function faces()
    return {
        title = Theme.face(Theme.SERIF_BOLD, 17.5),
        author = Theme.face(Theme.SANS, 13),
    }
end

--[[--
Places every book: each card's place in what scrolls, its cover's height and
its lines of text. Rows are as tall as their tallest cover and text.
]]
function Library:layout()
    local f = faces()
    local width = S(160)
    local mark = S(14) + S(5)
    local title_line = math.floor(f.title.size * 1.12 + 0.5)
    local small_line = math.floor(f.author.size * 1.25 + 0.5)
    self.lines = { title = title_line, small = small_line }

    local cards = {}
    local y = S(17) + (self.status and S(30) or 0)
    local books = self:list()
    local row = {}
    local function closeRow()
        if #row == 0 then
            return
        end
        local cover_h, text_h = 0, 0
        for _, card in ipairs(row) do
            cover_h = math.max(cover_h, card.cover_h)
            text_h = math.max(text_h, card.text_h)
        end
        for _, card in ipairs(row) do
            card.y = y
            card.slot = cover_h
        end
        y = y + cover_h + S(7) + text_h + S(14)
        row = {}
    end
    for i, book in ipairs(books) do
        local col = (i - 1) % 3
        if col == 0 then
            closeRow()
        end
        local state = Library.state(book)
        local title = Theme.wrap(book.title or "", f.title, width - (state ~= "unread" and mark or 0), 2)
        local series = Library.series(book)
        local card = {
            book = book,
            x = S(36) + col * S(200),
            w = width,
            cover_h = math.floor(width * Covers.ratio(book.id, false) + 0.5),
            title = title,
            state = state,
            author = book.authors and book.authors[1] or nil,
            series = series,
        }
        card.text_h = #title * title_line + S(2) + small_line + (series and (S(1) + small_line) or 0)
        cards[#cards + 1] = card
        row[#row + 1] = card
    end
    closeRow()
    self.cards = cards
    self.content = y + S(10)
end

function Library:paintCard(bb, card, top)
    local p = Theme.palette()
    local f = faces()
    local book = card.book
    local y = top + card.y - self.offset
    local cover_y = y + card.slot - card.cover_h
    Covers.paint(bb, book, card.x, cover_y, card.w, card.cover_h, false, S(4))
    local fraction = Library.progress(book)
    if fraction then
        Chrome.progress(bb, card.x, cover_y + card.cover_h - S(5), card.w, S(5), fraction)
    end
    self:tap(card.x, math.max(self.scroll.top, y), card.w, math.min(y + card.slot + S(7) + card.text_h, self.scroll.top + self.scroll.height) - math.max(self.scroll.top, y), function()
        self.onOpen(book)
    end)

    local ty = y + card.slot + S(7)
    local title_line = self.lines.title
    local ascent = Theme.ascent(f.title)
    local base = ty + math.floor((title_line - f.title.size * 1.21) / 2 + ascent)
    for i, line in ipairs(card.title) do
        local w = Theme.text(bb, card.x, base, line, f.title, p.ink)
        if i == #card.title and card.state ~= "unread" then
            local size = S(14)
            local icon = card.state == "read" and "done" or "abandoned"
            local color = card.state == "read" and p.hex.moss or p.hex.abandoned
            Theme.paintIcon(bb, icon, card.x + w + S(5), base - size + S(2), size, color)
        end
        base = base + title_line
    end
    ty = ty + #card.title * title_line + S(2)
    local small = self.lines.small
    local sbase = ty + math.floor((small - f.author.size * 1.36) / 2 + Theme.ascent(f.author))
    if card.author then
        Theme.text(bb, card.x, sbase, card.author, f.author, p.muted, card.w)
    end
    if card.series then
        Theme.text(bb, card.x, sbase + small + S(1), card.series, f.author, p.brass_ink, card.w)
    end
end

function Library:paint(bb)
    local p = Theme.palette()
    local w, h = bb:getWidth(), bb:getHeight()
    local top = S(Chrome.HEADER) + 1
    local bottom = h - S(Chrome.BAR)
    self.scroll = { top = top, height = bottom - top, content = self.content }
    Theme.rect(bb, 0, top, w, bottom - top, p.bg)

    if self.status then
        local face = Theme.face(Theme.SANS, 13.5)
        local tw = Theme.textWidth(self.status, face)
        Theme.text(bb, math.floor((w - tw) / 2), top + S(28) - self.offset, self.status, face, p.muted)
    end

    local view_top, view_bottom = self.offset, self.offset + (bottom - top)
    for _, card in ipairs(self.cards) do
        local card_bottom = card.y + card.slot + S(7) + card.text_h
        if card_bottom >= view_top and card.y <= view_bottom then
            self:paintCard(bb, card, top)
        elseif card.y > view_bottom then
            break
        end
    end

    if #self.cards == 0 and not self.status then
        local face = Theme.face(Theme.SERIF, 22)
        local text = I18n.t(self.query ~= "" and "library.noMatch" or "library.empty")
        local tw = Theme.textWidth(text, face)
        Theme.text(bb, math.floor((w - tw) / 2), top + S(120), text, face, p.muted)
    end

    Chrome.header(self, bb, {
        search = self.query,
        onSearch = function() self:search() end,
        onClear = function() self:setQuery("") end,
        onAI = self.onAI,
        ai_open = self.ai_open,
        onOrganize = self.onOrganize,
    })
    if self.sync_progress then
        Theme.rect(bb, 0, S(Chrome.HEADER) - S(1), math.floor(w * self.sync_progress), S(2), p.brass)
    end
    local current = Library.current()
    Chrome.bottomBar(self, bb, {
        active = "library",
        book = current,
        label = I18n.t("nav.continue"),
        onLibrary = function() self:toTop() end,
        onBook = function() if current then self.onRead(current) end end,
        onAccount = self.onAccount,
    })
end

function Library:onPullDown()
    Sync.start()
end

function Library:toTop()
    if self.offset ~= 0 or self.query ~= "" then
        self.offset = 0
        self.query = ""
        self:layout()
        self:refresh("ui")
    end
end

function Library:setQuery(query)
    self.query = query or ""
    self.offset = 0
    self:layout()
    self:refresh("ui")
end

function Library:search()
    local Search = require("foliore/ui/search")
    Search.open(self, self.query, function(query)
        self:setQuery(query)
    end)
end

--- Repaints soon, once for a burst of changes (covers arriving one by one).
function Library:soon(relayout)
    self.relayout = self.relayout or relayout
    if self.pending then
        return
    end
    self.pending = true
    UIManager:scheduleIn(0.4, function()
        self.pending = false
        if self.relayout then
            self.relayout = false
            self:layout()
        end
        self:refresh("ui")
    end)
end

--- A sync's progress as the line under the header says it: a first sync says what it does.
function Library:said(count)
    if self.first then
        return I18n.t("sync.first") .. " · " .. count
    end
    return count
end

function Library:onSync(event)
    local phase = event.phase
    local had_status = self.status ~= nil
    if phase == "list" then
        if #Store.books() == 0 then
            self.status = I18n.t("sync.first")
            self.first = true
        end
    elseif phase == "covers" then
        Covers.forget(event.id)
        self.status = self:said(I18n.t("sync.covers", { done = event.done, total = event.total }))
        self.sync_progress = event.total > 0 and event.done / event.total * 0.5 or nil
    elseif phase == "books" then
        self.status = self:said(I18n.t("sync.books", { done = event.done, total = event.total }))
        self.sync_progress = event.total > 0 and 0.5 + event.done / event.total * 0.5 or nil
    elseif phase == "done" then
        self.sync_progress = nil
        if self.first then
            self.first = false
            self.status = I18n.t("sync.done")
            UIManager:scheduleIn(4, function()
                if self.status == I18n.t("sync.done") then
                    self.status = nil
                    self:soon(true)
                end
            end)
        else
            self.status = nil
        end
        if event.changed then
            Covers.forget()
        end
    elseif phase == "offline" or phase == "error" then
        if phase == "offline" then
            Notification:notify(I18n.t("sync.offline"), Notification.SOURCE_ALWAYS_SHOW)
        end
        self.sync_progress = nil
        self.status = nil
        if self.first then
            self.first = false
        end
    end
    -- A first sync shows its progress; a later one only the books and covers it brings.
    if not self.first and phase ~= "done" and self.status and phase ~= "covers" and phase ~= "books" then
        self.status = nil
    end
    self:soon(phase ~= "books" or had_status ~= (self.status ~= nil))
end

return Library
