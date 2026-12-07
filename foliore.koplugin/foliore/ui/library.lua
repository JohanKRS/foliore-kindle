--[[--
The library: every book of the account in a grid that scrolls, as on the web
(the covers whole, in their own proportions, bottoms in line; the title, the
author and the series under each), filtered, ordered and shown as Organize
says (ui/organize.lua): three in a row, or four or two; a series of two books
or more in a stack, when chosen, which opens the series' screen (this screen,
with series set: its books in their order). The header searches; the bottom
bar goes to the book being read and to the account. Every gesture up or down
turns a page of whole rows, as the Kindle's own library; a thin bar in the
right margin shows where the page is and, dragged or tapped, goes anywhere.

Only the rows in view are painted, and the covers are decoded as they come into
view, so a library of thousands of books scrolls as one of ten.
]]
local Base = require("foliore/ui/base")
local Chrome = require("foliore/ui/chrome")
local Covers = require("foliore/ui/covers")
local Eink = require("foliore/ui/eink")
local Geom = require("ui/geometry")
local I18n = require("foliore/i18n")
local Notification = require("ui/widget/notification")
local Organize = require("foliore/ui/organize")
local Refresh = require("foliore/ui/refresh")
local Store = require("foliore/store")
local Sync = require("foliore/sync")
local Theme = require("foliore/theme")
local Updater = require("foliore/updater")
local UIManager = require("ui/uimanager")

local S = Theme.S

local Library = Base:extend{
    name = "foliore_library",
    -- Covers are pictures: the Kindle dithers them when it refreshes.
    dithered = true,
}

local FINISHED = 0.995
-- The line under the header while a sync runs and nothing has come yet (a share of the width).
Library.SYNCING = 0.06
-- How long the line stays whole once a sync went through, before it goes.
Library.SYNCED_FOR = 2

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
    self.options = self.options or Organize.options()
    self.offset = self.offset or 0
    self.status = nil
    self.sync_progress = nil
    self.unlisten = Sync.listen(function(event)
        self:onSync(event)
    end)
    self:layout()
    if (Sync.running or require("foliore/dictionaries").downloading) and Sync.progress then
        self:onSync(Sync.progress)
    end
end

--- Index of the first row whose bottom >= y (or #rows + 1).
local function firstRowAt(rows, y)
    local lo, hi = 1, #rows
    while lo <= hi do
        local mid = math.floor((lo + hi) / 2)
        if rows[mid].bottom < y then
            lo = mid + 1
        else
            hi = mid - 1
        end
    end
    return lo
end

--- The rows of the grid, each with where the list stands to show it at the top.
function Library:rows()
    return self.row_list or {}
end

--- Where a page down from offset goes: the first row that did not fit whole comes to the top.
local function pageDown(rows, offset, height)
    local start = firstRowAt(rows, offset + height)
    for i = start, #rows do
        local row = rows[i]
        if row.bottom > offset + height and row.at > offset then
            return row.at
        end
    end
end

--[[--
A page, as the Kindle's own library turns them: down, the row that did not fit
whole comes to the top; up, back to the page whose page down comes here, so a
page up undoes a page down.
]]
function Library:pageStep(dir)
    local rows, height = self:rows(), self.scroll.height
    local target
    if dir > 0 then
        target = pageDown(rows, self.offset, height)
    else
        local start = math.max(1, firstRowAt(rows, math.max(0, self.offset - height)) - 1)
        for i = start, #rows do
            local row = rows[i]
            if row.at >= self.offset then
                break
            end
            local down = pageDown(rows, row.at, height)
            if not down or down >= self.offset then
                target = row.at
                break
            end
        end
    end
    if not target then
        return Base.pageStep(self, dir)
    end
    return target - self.offset
end

--- Every gesture up or down turns a page of whole rows, as the Kindle's own library does.
function Library:fingerStep(dy)
    if math.abs(dy) < S(12) then
        return 0
    end
    return self:pageStep(dy > 0 and 1 or -1)
end

--- Where the covers on the screen are: per card, the place of its row's covers, within what scrolls.
function Library:coverPlaces()
    local s, places = self.scroll, {}
    if not s or not self.cards then
        return places
    end
    -- Wide enough for a stack's books behind, which lean out at the sides.
    local top, bottom, pad = s.top, s.top + s.height, S(8)
    for _, card in ipairs(self.cards) do
        local y = top + card.y - self.offset
        local y0, y1 = math.max(top, y), math.min(bottom, y + card.slot)
        if y1 > y0 then
            places[#places + 1] = { x = card.x - pad, y = y0, w = card.w + 2 * pad, h = y1 - y0 }
        end
    end
    return places
end

--- Rectangles that overlap or touch become the one around them, so no place is refreshed twice.
function Library.merged(rects)
    local out = {}
    for _, r in ipairs(rects) do
        local x0, y0, x1, y1 = r.x, r.y, r.x + r.w, r.y + r.h
        local i = 1
        while i <= #out do
            local o = out[i]
            if x0 <= o.x + o.w and o.x <= x1 and y0 <= o.y + o.h and o.y <= y1 then
                x0, y0 = math.min(x0, o.x), math.min(y0, o.y)
                x1, y1 = math.max(x1, o.x + o.w), math.max(y1, o.y + o.h)
                table.remove(out, i)
                i = 1
            else
                i = i + 1
            end
        end
        out[#out + 1] = { x = x0, y = y0, w = x1 - x0, h = y1 - y0 }
    end
    return out
end

--- The rectangles inside region (all its width, at most) that none of rects (inside it, not overlapping) covers.
function Library.rest(region, rects)
    local ys = { region.y, region.y + region.h }
    for _, r in ipairs(rects) do
        ys[#ys + 1] = r.y
        ys[#ys + 1] = r.y + r.h
    end
    table.sort(ys)
    local out, x_end = {}, region.x + region.w
    for i = 1, #ys - 1 do
        local y0, y1 = ys[i], ys[i + 1]
        if y1 > y0 then
            local spans = {}
            for _, r in ipairs(rects) do
                if r.y <= y0 and r.y + r.h >= y1 then
                    spans[#spans + 1] = { r.x, r.x + r.w }
                end
            end
            table.sort(spans, function(a, b) return a[1] < b[1] end)
            local free, x = {}, region.x
            for _, span in ipairs(spans) do
                if span[1] > x then
                    free[#free + 1] = { x, span[1] }
                end
                x = math.max(x, span[2])
            end
            if x < x_end then
                free[#free + 1] = { x, x_end }
            end
            for _, f in ipairs(free) do
                -- The same span right under one already taken makes it taller.
                local grown = false
                for _, o in ipairs(out) do
                    if o.x == f[1] and o.w == f[2] - f[1] and o.y + o.h == y0 then
                        o.h = o.h + y1 - y0
                        grown = true
                        break
                    end
                end
                if not grown then
                    out[#out + 1] = { x = f[1], y = y0, w = f[2] - f[1], h = y1 - y0 }
                end
            end
        end
    end
    return out
end

--[[--
Refreshes the grid after it moved or changed (mode, region: as Base:refresh). On
the colour screen, the places where covers were before (before) and where they
are now get the stronger refresh of the Kindle's own library, and everything
else the light one, all at once and each pixel once (a second pass over the
covers shows as a blink). Elsewhere, the grid's own refresh.
]]
function Library:refreshGrid(mode, region, before)
    if mode ~= "ui" or not Eink.active() then
        return self:refresh(mode, region)
    end
    region = region or Geom:new{ x = 0, y = 0, w = self.dimen.w, h = self.dimen.h }
    -- Once painted: the places are where the grid now is.
    UIManager:setDirty(self, function()
        local places = {}
        for _, r in ipairs(before or {}) do
            places[#places + 1] = r
        end
        for _, r in ipairs(self:coverPlaces()) do
            places[#places + 1] = r
        end
        local inside = {}
        for _, r in ipairs(Library.merged(places)) do
            local x0, y0 = math.max(r.x, region.x), math.max(r.y, region.y)
            local x1, y1 = math.min(r.x + r.w, region.x + region.w), math.min(r.y + r.h, region.y + region.h)
            if x1 > x0 and y1 > y0 then
                inside[#inside + 1] = { x = x0, y = y0, w = x1 - x0, h = y1 - y0 }
            end
        end
        local rest = Library.rest(region, inside)
        if #inside == 0 or #rest == 0 then
            return mode, region
        end
        -- A repaint that leaves UIManager no refresh gets one of the whole screen: the last light part goes through it.
        local last = table.remove(rest)
        if not Eink.refresh(inside, rest) then
            return mode, region
        end
        return mode, Geom:new(last)
    end)
end

function Library:scrollBy(dy)
    self.places_before = self:coverPlaces()
    return Base.scrollBy(self, dy)
end

function Library:scrollRefresh(mode, region)
    -- A scroll that flashes clears everything.
    if mode ~= Refresh.SCROLL then
        return self:refresh(mode, region)
    end
    self:refreshGrid(mode, region, self.places_before)
end

-- The scrollbar: a thin bar at the screen's edge, in the margin, so it pushes
-- nothing aside. A finger anywhere in the margin drags it; a tap there jumps.
local BAR_W, BAR_ZONE = 4, 26

--- Where the bar runs and how long its thumb is (nil when everything fits).
function Library:barTrack()
    local s = self.scroll
    if not s or not self.content or s.content <= s.height + S(4) then
        return nil
    end
    local top, height = s.top + S(10), s.height - S(20)
    return {
        x = self.dimen.w - S(7) - S(BAR_W), w = S(BAR_W), top = top, height = height,
        thumb = math.max(S(44), math.floor(height * s.height / s.content)),
        max = s.content - s.height,
    }
end

function Library:inBar(pos)
    local s = self.scroll
    return self:barTrack() ~= nil and pos.x >= self.dimen.w - S(BAR_ZONE)
        and pos.y >= s.top and pos.y < s.top + s.height
end

--- The place for a finger at y on the bar (the thumb's middle under it), at the top of a row.
function Library:barOffset(y)
    local t = self:barTrack()
    local f = (y - t.top - t.thumb / 2) / math.max(1, t.height - t.thumb)
    local want = math.floor(math.max(0, math.min(1, f)) * t.max + 0.5)
    if want >= t.max - S(8) then
        return t.max
    end
    local rows = self:rows()
    local n = #rows
    if n == 0 then
        return 0
    end
    local lo, hi = 1, n
    while lo < hi do
        local mid = math.floor((lo + hi) / 2)
        if rows[mid].at < want then
            lo = mid + 1
        else
            hi = mid
        end
    end
    local best = rows[lo].at
    if lo > 1 and math.abs(rows[lo - 1].at - want) <= math.abs(best - want) then
        best = rows[lo - 1].at
    end
    return math.min(best, t.max)
end

function Library:paintBar(bb, p)
    local t = self:barTrack()
    if not t then
        return
    end
    local offset = self.bar_preview or self.offset
    local y = t.top + math.floor((t.height - t.thumb) * offset / t.max + 0.5)
    local line = math.max(1, S(1))
    Theme.rect(bb, t.x + math.floor((t.w - line) / 2), t.top, line, t.height, p.line)
    Theme.roundRect(bb, t.x, y, t.w, t.thumb, p.muted, math.floor(t.w / 2))
end

function Library:barRegion()
    local s = self.scroll
    return Geom:new{ x = self.dimen.w - S(BAR_ZONE), y = s.top, w = S(BAR_ZONE), h = s.height }
end

--- The finger moves on the bar: only the thumb follows it, the covers wait for the finger to lift.
function Library:dragBar(y)
    local next_preview = self:barOffset(y)
    if next_preview ~= self.bar_preview then
        self.bar_preview = next_preview
        self:refresh("ui", self:barRegion())
    end
    return true
end

--- The finger lifts off the bar (or taps it): the list goes where the thumb is.
function Library:dropBar(y, ges)
    self.on_bar, self.touch, self.pan_from = nil, nil, nil
    local target = self:barOffset(y)
    local had_preview = self.bar_preview ~= nil
    self.bar_preview = nil
    self.scrolled_at = ges.time
    if target ~= self.offset then
        self:scrollBy(target - self.offset)
    elseif had_preview then
        self:refresh("ui", self:barRegion())
    end
    return true
end

function Library:onFolioreTouch(arg, ges)
    self.on_bar = self:inBar(ges.pos) or nil
    self.bar_preview = nil
    return Base.onFolioreTouch(self, arg, ges)
end

function Library:onFoliorePan(arg, ges)
    if self.on_bar then
        return self:dragBar(ges.pos.y)
    end
    return Base.onFoliorePan(self, arg, ges)
end

function Library:onFolioreHoldPan(arg, ges)
    if self.on_bar then
        return self:dragBar(ges.pos.y)
    end
    return Base.onFolioreHoldPan(self, arg, ges)
end

function Library:onFolioreHold(arg, ges)
    if self.on_bar then
        return true
    end
    return Base.onFolioreHold(self, arg, ges)
end

function Library:onFoliorePanRelease(arg, ges)
    if self.on_bar then
        return self:dropBar(ges.pos.y, ges)
    end
    return Base.onFoliorePanRelease(self, arg, ges)
end

function Library:onFolioreHoldRelease(arg, ges)
    if self.on_bar then
        return self:dropBar(ges.pos.y, ges)
    end
    return Base.onFolioreHoldRelease(self, arg, ges)
end

function Library:onFolioreSwipe(arg, ges)
    if self.on_bar then
        return self:dropBar((ges.end_pos or ges.pos).y, ges)
    end
    return Base.onFolioreSwipe(self, arg, ges)
end

function Library:onFolioreTap(arg, ges)
    if self.on_bar then
        return self:dropBar(ges.pos.y, ges)
    end
    return Base.onFolioreTap(self, arg, ges)
end

--- After a scroll, the covers of the adjacent pages are decoded in scroll direction while nothing happens.
function Library:prefetch(dir)
    self.prefetching = (self.prefetching or 0) + 1
    local generation = self.prefetching
    local s = self.scroll
    local rows = self:rows()
    if not s or #rows == 0 then
        return
    end
    local cards = self.cards
    local queue = {}
    local function pushBook(book, w)
        if not book or not Store.have(book.id).cover then
            return
        end
        local h = math.floor(w * Covers.ratio(book.id, false) + 0.5)
        if not Covers.has(book.id, w, h, false) then
            queue[#queue + 1] = { id = book.id, w = w, h = h }
        end
    end
    local function addRow(row)
        for idx = row.first, row.last do
            local card = cards[idx]
            pushBook(card.book, card.w)
            if card.stack then
                local books = card.stack.books
                pushBook(books[2], card.w)
                pushBook(books[3], card.w)
            end
        end
    end
    local function collectRange(from, to, reverse)
        local a = firstRowAt(rows, from)
        if reverse then
            local b = a
            while b <= #rows and rows[b].top <= to do
                b = b + 1
            end
            for i = b - 1, a, -1 do
                addRow(rows[i])
            end
        else
            for i = a, #rows do
                if rows[i].top > to then
                    break
                end
                addRow(rows[i])
            end
        end
    end
    local view_top, view_bottom = self.offset, self.offset + s.height
    if dir and dir < 0 then
        collectRange(view_top - s.height, view_top, true)
        collectRange(view_bottom, view_bottom + s.height, false)
    else
        collectRange(view_bottom, view_bottom + s.height, false)
        collectRange(view_top - s.height, view_top, true)
    end
    if #queue == 0 then
        return
    end
    local index = 0
    local function next()
        if self.prefetching ~= generation then
            return
        end
        while true do
            index = index + 1
            local item = queue[index]
            if not item then
                return
            end
            if not Covers.has(item.id, item.w, item.h, false) then
                Covers.get(item.id, item.w, item.h, false)
                UIManager:scheduleIn(0.015, next)
                return
            end
        end
    end
    UIManager:scheduleIn(0.05, next)
end

function Library:onScrolled(dir)
    self:prefetch(dir)
end

--- Settings › Text changed: the cards' lines take another room.
function Library:onFolioreTextChanged()
    self:layout()
end

function Library:onCloseWidget()
    self.closed = true
    self.prefetching = (self.prefetching or 0) + 1
    if self.unlisten then
        self.unlisten()
        self.unlisten = nil
    end
end

--- The books the search finds (all of them, with no search).
function Library:found()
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

--- What the grid shows, in its order: books ({ book }) and stacks ({ series = { name, books } }).
function Library:entries()
    if self.of_series then
        return Organize.entries(Store.books(), self.options, false, self.of_series)
    end
    return Organize.entries(self:found(), self.options, self.query:match("%S") ~= nil)
end

-- The covers' width, the gap between them and the type, for each size (in the mockups' units, a screen 632 wide).
-- Each size's columns fill the width between the margins (632 = 2 × 28 + columns × width + gaps).
local SIZES = {
    small = { columns = 4, width = 130, gap = 18, title = 15.5, small = 12 },
    medium = { columns = 3, width = 176, gap = 24, title = 17.5, small = 13 },
    large = { columns = 2, width = 272, gap = 32, title = 20, small = 14.5 },
}
local MARGIN = Chrome.MARGIN
-- How far a stack's books behind rise at their far corner, tilted as on the web.
local RISE = 5

--- The faces of a card's lines, at the size and weight of Settings › Text.
local function faces(size)
    size = SIZES[size] or SIZES.medium
    return {
        title = Theme.reading("title", size.title),
        author = Theme.reading("body", size.small),
        rating = Theme.reading("bold", size.small - 0.5),
        mark = S(14 * Theme.textScale()),
    }
end

--- The rating's star and number, at the end of the author's line (the web's Show › Rating).
local function ratingWidth(rating, f)
    return f.rating.size + S(2) + Theme.textWidth(tostring(rating), f.rating)
end

--- The line over the grid, when filters leave books out: which, and Show all.
function Library:filterLine()
    local names = Organize.filters(self.options, self.of_series)
    if #names == 0 then
        return nil
    end
    return I18n.t("library.filteredBy", { filters = table.concat(names, ", ") })
end

--[[--
Places every book and stack: each card's place in what scrolls, its cover's
height and its lines of text. Rows are as tall as their tallest cover and text.
]]
function Library:layout()
    local o = self.options
    local size = SIZES[o.size] or SIZES.medium
    local f = faces(o.size)
    local width = S(size.width)
    local mark = f.mark + S(5)
    local title_line = math.floor(f.title.size * 1.12 + 0.5)
    local small_line = math.floor(f.author.size * 1.25 + 0.5)
    self.lines = { title = title_line, small = small_line }
    self.filters = self:filterLine()
    self.current_book = Library.current()

    local wrap_key = (o.size or "medium") .. "|" .. Theme.textScale() .. "|" .. Theme.textWeight()
    if self.wrap_key ~= wrap_key then
        self.wrap_key = wrap_key
        self.wrap_cache = {}
    end
    local wrap_cache = self.wrap_cache

    local cards = {}
    local rows = {}
    local y = S(17) + (self:topLine() and S(30) or 0) + (self.filters and S(30) or 0)
    local row = {}
    local row_first = 1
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
        local bottom = y + cover_h + S(7) + text_h
        rows[#rows + 1] = {
            top = y,
            at = #rows == 0 and 0 or y - S(17),
            bottom = bottom,
            first = row_first,
            last = #cards,
        }
        y = bottom + (text_h > 0 and S(14) or S(16))
        row = {}
        row_first = #cards + 1
    end
    local function height(book)
        return math.floor(width * Covers.ratio(book.id, false) + 0.5)
    end
    for i, entry in ipairs(self:entries()) do
        local col = (i - 1) % size.columns
        if col == 0 then
            closeRow()
        end
        local card = { x = S(MARGIN) + col * (width + S(size.gap)), w = width }
        local book = entry.book
        if book then
            card.book = book
            card.front_h = height(book)
            card.cover_h = card.front_h
            card.state = Library.state(book)
            if o.showSeries then
                if self.of_series then
                    local index = tonumber(book.seriesIndex)
                    if index then
                        card.series = I18n.t("library.seriesNumber", {
                            number = index == math.floor(index) and string.format("%d", index) or tostring(index) })
                    end
                else
                    card.series = Library.series(book)
                end
            end
            card.author = o.showAuthor and book.authors and book.authors[1] or nil
            card.rating = o.showRating and tonumber(book.rating) or nil
            if card.rating and card.rating <= 0 then
                card.rating = nil
            end
        else
            local books = entry.series.books
            card.stack = entry.series
            card.book = books[1]
            card.front_h = height(books[1])
            card.cover_h = card.front_h
            for k = 2, math.min(3, #books) do
                card.cover_h = math.max(card.cover_h, height(books[k]) + S(RISE))
            end
            local all = true
            for _, b in ipairs(books) do
                all = all and Library.state(b) == "read"
            end
            card.state = all and "read" or "unread"
            card.author = o.showAuthor and books[1].authors and books[1].authors[1] or nil
            card.series = o.showSeries and I18n.t("library.stackCount", { count = #books }) or nil
        end
        local name = card.stack and card.stack.name or book.title or ""
        if o.showTitle then
            local avail = width - (card.state ~= "unread" and mark or 0)
            local cache_k = name .. "\0" .. avail
            local wrapped = wrap_cache[cache_k]
            if not wrapped then
                wrapped = Theme.wrap(name, f.title, avail, 2)
                wrap_cache[cache_k] = wrapped
            end
            card.title = wrapped
        else
            card.title = {}
        end
        local has_small = card.author or card.rating
        card.text_h = #card.title * title_line + ((has_small or card.series) and #card.title > 0 and S(2) or 0)
            + (has_small and small_line or 0) + (card.series and ((has_small and S(1) or 0) + small_line) or 0)
        cards[#cards + 1] = card
        row[#row + 1] = card
    end
    closeRow()
    self.cards = cards
    self.row_list = rows
    self.content = y + S(10)
    if self.scroll then
        self.scroll.content = self.content
    end
end

--[[--
A book behind a stack's first, turned as on the web around one of its foot's
corners: rising to the right (to_right) its top leans out to the left, past the
front cover's side, or the other way round. Drawn as small shears, in bands of
columns of equal rise and rows of equal lean, leaving out what the front cover,
painted over it (from front_y down), hides. bottom: where its foot is.
]]
function Library:paintBehind(bb, book, x, bottom, w, rise, to_right, front_y)
    local p = Theme.palette()
    local h = math.floor(w * Covers.ratio(book.id, false) + 0.5)
    -- As a turn: the far corner rises by rise, so the top leans out by rise × h / w.
    local lean = math.floor(rise * h / math.max(1, w) + 0.5)
    local image = Covers.get(book.id, w, h, false)
    local own
    if not image then
        own = require("ffi/blitbuffer").new(w, h, bb:getType())
        Covers.placeholder(own, book, 0, 0, w, h)
        image = own
    end
    local function bands(n, value)
        local out, i = {}, 0
        while i < n do
            local v, start = value(i), i
            i = i + 1
            while i < n and value(i) == v do
                i = i + 1
            end
            out[#out + 1] = { start, i, v }
        end
        return out
    end
    local cols = bands(w, function(c)
        local t = to_right and c or (w - 1 - c)
        return math.floor(rise * t / math.max(1, w - 1) + 0.5)
    end)
    local rows = bands(h, function(r)
        return math.floor(lean * (h - 1 - r) / math.max(1, h - 1) + 0.5)
    end)
    local out_dir = to_right and -1 or 1
    local front_right = x + w
    local line = math.max(1, S(1))
    for _, row in ipairs(rows) do
        local r0, r1, dx = row[1], row[2], row[3] * out_dir
        for _, col in ipairs(cols) do
            local c0, c1, dy = col[1], col[2], col[3]
            local cx, cy, cw, ch = x + c0 + dx, bottom - h - dy + r0, c1 - c0, r1 - r0
            if not (front_y and cy >= front_y and cx >= x and cx + cw <= front_right) then
                bb:blitFrom(image, cx, cy, c0, r0, cw, ch)
                -- A thin edge keeps a dark cover behind from melting into a dark page: its top...
                if r0 == 0 then
                    Theme.rect(bb, cx, cy, cw, math.min(line, ch), p.line)
                end
            end
        end
        -- ...and its sides, the one leaning out and the one that rises.
        local near_dy = cols[to_right and 1 or #cols][3]
        local far_dy = cols[to_right and #cols or 1][3]
        local ly, fy = bottom - h - near_dy + r0, bottom - h - far_dy + r0
        local lx = to_right and x + dx or x + w - line + dx
        local fx = to_right and x + w - line + dx or x + dx
        Theme.rect(bb, lx, ly, line, r1 - r0, p.line)
        Theme.rect(bb, fx, fy, line, r1 - r0, p.line)
    end
    if own then
        own:free()
    end
end

function Library:paintCard(bb, card, top, p, f, title_offset, small_offset)
    local book = card.book
    local y = top + card.y - self.offset
    local bottom = y + card.slot
    local front_h = card.front_h or math.floor(card.w * Covers.ratio(book.id, false) + 0.5)
    local cover_y = bottom - front_h
    if card.stack then
        -- The second book tilts to the right, the third to the left; the third is the lowest.
        local books = card.stack.books
        if books[3] then
            self:paintBehind(bb, books[3], card.x, bottom, card.w, S(RISE), false, cover_y)
        end
        self:paintBehind(bb, books[2], card.x, bottom, card.w, S(RISE), true, cover_y)
    end
    Covers.paint(bb, book, card.x, cover_y, card.w, front_h, false, S(4))
    local fraction = not card.stack and Library.progress(book)
    if fraction then
        Chrome.progress(bb, card.x, cover_y + front_h - S(5), card.w, S(5), fraction)
    end
    local action = function()
        if card.stack then
            self.onSeries(card.stack.name)
        else
            self.onOpen(book)
        end
    end
    local tap_top = math.max(self.scroll.top, y)
    self:tap(card.x, tap_top, card.w, math.min(y + card.slot + S(7) + card.text_h, self.scroll.top + self.scroll.height) - tap_top, action)

    local ty = y + card.slot + S(7)
    local title_line = self.lines.title
    local base = ty + title_offset
    for i, line in ipairs(card.title) do
        local w = Theme.text(bb, card.x, base, line, f.title, p.ink)
        if i == #card.title and card.state ~= "unread" then
            local size = f.mark
            local icon = card.state == "read" and "done" or "abandoned"
            local color = card.state == "read" and p.hex.moss or p.hex.abandoned
            Theme.paintIcon(bb, icon, card.x + w + S(5), base - size + S(2), size, color)
        end
        base = base + title_line
    end
    ty = ty + #card.title * title_line + (#card.title > 0 and S(2) or 0)
    local small = self.lines.small
    local sbase = ty + small_offset
    if card.author or card.rating then
        local room = card.w
        if card.rating then
            -- A star and the number at the end of the author's line.
            local rw = ratingWidth(card.rating, f)
            local star = f.rating.size
            local rx = card.x + card.w - rw
            Theme.paintIcon(bb, "star", rx, sbase - star + S(2), star, p.hex.brass)
            Theme.text(bb, rx + star + S(2), sbase, tostring(card.rating), f.rating, p.brass_ink)
            room = card.w - rw - S(6)
        end
        if card.author then
            Theme.text(bb, card.x, sbase, card.author, f.author, p.muted, room)
        end
        sbase = sbase + small + S(1)
    end
    if card.series then
        Theme.text(bb, card.x, sbase, card.series, f.author, p.brass_ink, card.w)
    end
end

function Library:paint(bb)
    local p = Theme.palette()
    local w, h = bb:getWidth(), bb:getHeight()
    local top = S(Chrome.HEADER) + 1
    local bottom = h - S(Chrome.BAR)
    self.scroll = { top = top, height = bottom - top, content = self.content }
    self.offset = math.max(0, math.min(self.offset, self.content - self.scroll.height))
    Theme.rect(bb, 0, top, w, bottom - top, p.bg)

    local line, action, act = self:topLine()
    if line then
        local face = Theme.face(Theme.SANS, 13.5)
        local ly = top + S(28) - self.offset
        if ly > top - S(30) and ly < bottom + S(30) then
            if action then
                -- "Not downloaded: Dom Casmurro · Try again", centred, Try again in brass.
                local bold = Theme.face(Theme.SANS_BOLD, 13.5)
                local sep = "  ·  "
                local sw, aw = Theme.textWidth(sep, face), Theme.textWidth(action, bold)
                local room = w - S(36) - sw - aw
                local tw = math.min(Theme.textWidth(line, face), room)
                local x = math.floor((w - tw - sw - aw) / 2)
                x = x + Theme.text(bb, x, ly, line, face, p.muted, room)
                x = x + Theme.text(bb, x, ly, sep, face, p.muted)
                Theme.text(bb, x, ly, action, bold, p.brass_ink)
                if ly > top then
                    -- Where the line is, for what opens under it (an update's notes: ui/changes.lua).
                    local line_box = { y = ly - S(20), h = S(28) }
                    self:tap(x - S(10), ly - S(24), aw + S(20), S(36), function() act(line_box) end)
                end
            else
                local tw = Theme.textWidth(line, face)
                Theme.text(bb, math.floor((w - tw) / 2), ly, line, face, p.muted)
            end
        end
    end
    if self.filters then
        -- "Showing only: Reading · Show all", centred, Show all in brass.
        local ly = top + S(28) + (line and S(30) or 0) - self.offset
        if ly > top - S(30) and ly < bottom + S(30) then
            local face = Theme.face(Theme.SANS, 13.5)
            local bold = Theme.face(Theme.SANS_BOLD, 13.5)
            local all = I18n.t("library.clearFilters")
            local sep = "  ·  "
            local fw, sw, aw = Theme.textWidth(self.filters, face), Theme.textWidth(sep, face), Theme.textWidth(all, bold)
            local x = math.floor((w - fw - sw - aw) / 2)
            x = x + Theme.text(bb, x, ly, self.filters, face, p.muted)
            x = x + Theme.text(bb, x, ly, sep, face, p.muted)
            Theme.text(bb, x, ly, all, bold, p.brass_ink)
            if ly > top then
                self:tap(x - S(10), ly - S(24), aw + S(20), S(36), function() self:showAll() end)
            end
        end
    end

    local view_top, view_bottom = self.offset, self.offset + (bottom - top)
    local rows = self:rows()
    local start_row = firstRowAt(rows, view_top)
    if start_row <= #rows and rows[start_row].top <= view_bottom then
        local f = faces(self.options.size)
        local title_offset = math.floor((self.lines.title - f.title.size * 1.21) / 2 + Theme.ascent(f.title))
        local small_offset = math.floor((self.lines.small - f.author.size * 1.36) / 2 + Theme.ascent(f.author))
        local cards = self.cards
        for r = start_row, #rows do
            local row = rows[r]
            if row.top > view_bottom then
                break
            end
            for idx = row.first, row.last do
                self:paintCard(bb, cards[idx], top, p, f, title_offset, small_offset)
            end
        end
    end

    self:paintBar(bb, p)

    if #self.cards == 0 and not line then
        local face = Theme.face(Theme.SERIF, 22)
        local none = self.query ~= "" or self.filters or #Store.books() > 0
        local text = I18n.t(none and "library.noMatch" or "library.empty")
        local tw = Theme.textWidth(text, face)
        Theme.text(bb, math.floor((w - tw) / 2), top + S(120), text, face, p.muted)
    end

    if self.of_series then
        Chrome.backHeader(self, bb, { label = self.of_series, onBack = self.onBack })
    else
        Chrome.header(self, bb, {
            search = self.query,
            onSearch = function() self:search() end,
            onClear = function() self:setQuery("") end,
            onAI = self.onAI,
            ai_open = self.ai_open,
            onOrganize = self.onOrganize,
            organize_open = self.organize_open,
        })
    end
    if self.sync_progress then
        Theme.ruleProgress(bb, S(Chrome.HEADER), self.sync_progress, p.brass)
    end
    if not self.prefetched then
        self.prefetched = true
        self:prefetch(1)
    end
    local current = self.current_book
    Chrome.bottomBar(self, bb, {
        active = "library",
        book = current,
        label = I18n.t("nav.continue"),
        onLibrary = function()
            if self.of_series then
                (self.onLibrary or self.onBack)()
            else
                self:toTop()
            end
        end,
        onBook = function() if current then self.onRead(current) end end,
        onAccount = self.onAccount,
    })
end

--- The header's region around the AI or Organize icon, so opening/closing their windows refreshes only the icon.
function Library:headerButtonRegion(which)
    local w = self.dimen.w
    local icon = S(26)
    local x = which == "ai" and (w - S(Chrome.MARGIN) - icon - S(52)) or (w - S(Chrome.MARGIN) - icon)
    return Geom:new{ x = x - S(12), y = 0, w = icon + S(24), h = S(Chrome.HEADER) }
end

function Library:toTop()
    if self.offset ~= 0 or self.query ~= "" then
        local before = self:coverPlaces()
        self.offset = 0
        self.query = ""
        self:layout()
        self:refreshGrid("ui", nil, before)
    end
end

--- Organize's choices changed: the grid shows them, from its top.
function Library:organize(options)
    local before = self:coverPlaces()
    self.options = options
    self.offset = 0
    self:layout()
    self:refreshGrid("ui", nil, before)
end

--- The filters off (the line over the grid's Show all), as the web's.
function Library:showAll()
    local options = {}
    for k, v in pairs(self.options) do
        options[k] = v
    end
    options.reading, options.series = "all", "all"
    Organize.save(options)
    if self.onOptions then
        self.onOptions(options)
    else
        self:organize(options)
    end
end

function Library:setQuery(query, region)
    query = query or ""
    if query == self.query then
        return
    end
    local before = not region and self:coverPlaces()
    self.query = query
    self.offset = 0
    self:layout()
    if before then
        self:refreshGrid("ui", nil, before)
    else
        self:refresh("ui", region)
    end
end

function Library:search()
    local Search = require("foliore/ui/search")
    Search.open(self, self.query, function(query, region)
        self:setQuery(query, region)
    end)
end

--[[--
The line above the books: the sync's (with Try again when it can be tried
again), else an update's (foliore/updater.lua). Its text, and an action's
label and function.
]]
function Library:topLine()
    if self.status then
        return self.status, self.retry and I18n.t("sync.retry") or nil, function() require("foliore/wifi").syncNow() end
    end
    return Updater.line()
end

--- Repaints soon, once for a burst of changes (covers arriving one by one).
function Library:soon(relayout, region)
    self.relayout = self.relayout or relayout
    if relayout or not region then
        self.pending_region = nil
        self.pending_full = true
    elseif not self.pending_full then
        self.pending_region = self.pending_region and self.pending_region:combine(region) or region
    end
    if self.pending then
        return
    end
    self.pending = true
    UIManager:scheduleIn(0.4, function()
        self.pending = false
        if self.closed then
            return
        end
        local target_region = self.pending_full and nil or self.pending_region
        self.pending_full = false
        self.pending_region = nil
        if self.relayout then
            self.relayout = false
            self:layout()
        end
        self:refresh("ui", target_region)
    end)
end

--- A sync's progress as the line under the header says it: a first sync says what it does.
function Library:said(count)
    if self.first then
        return I18n.t("sync.first") .. " · " .. count
    end
    return count
end

--- What a sync did not bring, as the line names it: "Dom Casmurro", or "Dom Casmurro and 2 more".
function Library.missedNames(missed)
    local names, seen = {}, {}
    local dictionaries = (Store.get("dictionaries") or {}).list or {}
    for _, item in ipairs(missed or {}) do
        local name
        if item.kind == "dictionary" then
            for _, entry in ipairs(dictionaries) do
                if entry.id == item.id then name = entry.name end
            end
            name = name or item.id
        elseif item.kind == "dictionaries" then
            name = I18n.t("sync.dictionariesName")
        else
            local book = item.id and Store.book(item.id)
            name = book and book.title
        end
        if name and not seen[name] then
            seen[name] = true
            names[#names + 1] = name
        end
    end
    if #names == 0 then
        return nil
    elseif #names == 1 then
        return names[1]
    end
    return I18n.t("sync.more", { title = names[1], count = #names - 1 })
end

--- The header and the line under it, where a sync's progress shows.
function Library:headerRegion()
    return Geom:new{ x = 0, y = 0, w = self.dimen.w, h = S(Chrome.HEADER + 38) }
end

function Library:onSync(event)
    local phase = event.phase
    local had_status = self.status ~= nil
    local prev_status = self.status
    local had_progress = self.sync_progress ~= nil
    local prev_progress = self.sync_progress
    local prev_retry = self.retry
    self.retry = nil
    if phase == "list" or phase == "connecting" then
        if phase == "list" and #Store.books() == 0 then
            self.status = I18n.t("sync.first")
            self.first = true
        elseif not self.first and (not self.sync_progress or self.sync_progress == 1)
            and not require("device").screen_saver_mode then
            -- A sync under way: a short line under the header, until it ends or brings something.
            self.sync_progress = Library.SYNCING
        end
    elseif phase == "covers" then
        Covers.forget(event.id)
        self.status = self:said(I18n.t("sync.covers", { done = event.done, total = event.total }))
        self.sync_progress = event.total > 0 and event.done / event.total * 0.5 or nil
    elseif phase == "books" then
        self.status = self:said(I18n.t("sync.books", { done = event.done, total = event.total }))
        self.sync_progress = event.total > 0 and 0.5 + event.done / event.total * 0.5 or nil
    elseif phase == "dictionaries" then
        -- After the books, in the background: only the line says it, until the last one came.
        self.status = event.done < event.total and I18n.t("sync.dictionaries", { done = event.done + 1, total = event.total }) or nil
    elseif phase == "done" then
        self.sync_progress = nil
        if (event.failures or 0) > 0 then
            self.first = false
            local names = event.error ~= "space" and Library.missedNames(event.missed)
            self.status = names and I18n.t("sync.missed", { names = names })
                or I18n.t(event.error == "space" and "sync.space" or "sync.partial", { count = event.failures })
            -- Low storage stays until there is room; anything else can be tried again now.
            self.retry = event.error ~= "space"
        elseif self.first then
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
            -- It went through: the line runs to the end for a moment, then goes.
            if had_progress and not require("device").screen_saver_mode then
                self.sync_progress = 1
                UIManager:scheduleIn(Library.SYNCED_FOR, function()
                    if self.sync_progress == 1 and not self.closed then
                        self.sync_progress = nil
                        self:soon(false, self:headerRegion())
                    end
                end)
            end
        end
    elseif phase == "offline" or phase == "error" or phase == "cancelled" then
        local asleep = require("device").screen_saver_mode
        if phase == "error" and not asleep then Notification:notify(I18n.error(event.error), Notification.SOURCE_ALWAYS_SHOW) end
        if phase == "offline" and not asleep and not event.quiet then
            Notification:notify(I18n.t("sync.offline"), Notification.SOURCE_ALWAYS_SHOW)
        end
        self.sync_progress = nil
        self.status = nil
        if self.first then
            self.first = false
        end
    end
    -- A first sync shows its progress; a later one only the books and covers it brings.
    if not self.first and phase ~= "done" and self.status and phase ~= "covers" and phase ~= "books"
        and phase ~= "dictionaries" then
        self.status = nil
    end
    local status_changed = had_status ~= (self.status ~= nil)
    if phase == "list" or phase == "connecting" then
        if self.status ~= prev_status then
            self:soon(true)
        elseif self.sync_progress ~= prev_progress then
            self:soon(false, self:headerRegion())
        end
    elseif phase == "books" or phase == "dictionaries" then
        if status_changed then
            self:soon(true)
        elseif self.status ~= prev_status or self.sync_progress ~= nil then
            self:soon(false, self:headerRegion())
        end
    elseif phase == "done" then
        if event.changed or status_changed or self.status ~= prev_status or self.retry ~= prev_retry then
            self:soon(event.changed or status_changed)
        elseif had_progress then
            -- Only the line changed.
            self:soon(false, self:headerRegion())
        end
    elseif phase == "offline" or phase == "error" or phase == "cancelled" then
        if had_status or had_progress then
            self:soon(status_changed)
        end
    else
        self:soon(true)
    end
end

return Library
