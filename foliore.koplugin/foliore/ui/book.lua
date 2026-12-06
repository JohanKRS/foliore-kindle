--[[--
A book's page: the cover large, with the start of its About still in view;
the title, the author and the series, the stars (a tap gives or takes them)
and Read beside the title; then the About, and after it the metadata as the
web shows them until Edit (each field's icon, name and value, a dash when
empty). It scrolls; a tap on the cover, or the book in the bottom bar (Start
reading, Continue reading or Read again), opens the book; a book read to its
end, at its first page.
]]
local Base = require("foliore/ui/base")
local Chrome = require("foliore/ui/chrome")
local Covers = require("foliore/ui/covers")
local Geom = require("ui/geometry")
local I18n = require("foliore/i18n")
local Languages = require("foliore/languages")
local Library = require("foliore/ui/library")
local Organize = require("foliore/ui/organize")
local Popover = require("foliore/ui/popover")
local Store = require("foliore/store")
local Sync = require("foliore/sync")
local Theme = require("foliore/theme")

local S = Theme.S

local Book = Base:extend{
    name = "foliore_book",
    -- Covers are pictures: the Kindle dithers them when it refreshes.
    dithered = true,
}

function Book:setup()
    self.offset = self.offset or 0
    self.unlisten = Sync.listen(function(event)
        if (event.phase == "done" and event.changed) or event.id == self.id then
            self.dirty = true
            self:layout()
            self:refresh("ui")
        end
    end)
    self:layout()
end

function Book:onCloseWidget()
    if self.unlisten then
        self.unlisten()
        self.unlisten = nil
    end
end

function Book:book()
    return Store.book(self.id) or self.fallback
end

-- The bottom bar's word for each way of reading (Organize.readAction).
local READ_LABEL = { start = "nav.startReading", continue = "nav.continue", again = "nav.readAgain" }

--- Opens the book: a book read to its end, and not opened since, from its first page.
function Book:read()
    local book = self:book()
    self.onRead(book, Organize.readAction(book) == "again")
end

--- The page's faces, at the size and weight of Settings › Text (k: the size's factor).
local function faces()
    return {
        title = Theme.reading("title", 33),
        author = Theme.reading("body", 16),
        series = Theme.reading("body", 15),
        about = Theme.reading("text", 16.5),
        field = Theme.reading("body", 14),
        value = Theme.reading("body", 15),
        mark = Theme.face(Theme.SANS_BOLD, 13.5),
        k = Theme.textScale(),
    }
end

function Book:onFolioreTextChanged()
    self:layout()
end

--- A list (authors, tags) as the web writes it in a field: "a, b".
local function listed(value)
    if type(value) == "table" then
        return table.concat(value, ", ")
    end
    return value
end

--- The web's metadata rows, in its order (views/book.js): icon, the field's name, the value as text.
local function metadata(book)
    local index = tonumber(book.seriesIndex)
    if index and index == math.floor(index) then
        index = string.format("%d", index)
    end
    return {
        { "read", "field.title", book.title },
        { "short-text", "field.subtitle", book.subtitle },
        { "person", "field.authors", listed(book.authors) },
        { "sort", "field.sortAuthor", book.sortAuthor },
        { "bookmark", "field.series", book.seriesName },
        { "numbers", "field.seriesIndex", index or book.seriesIndex },
        { "language", "field.language", book.language and Languages.name(book.language, I18n.language()) },
        { "business", "field.publisher", book.publisher },
        { "calendar", "field.publishedDate", book.publishedDate },
        { "tag", "field.tags", listed(book.tags) },
        { "description", "field.isbn", book.isbn },
    }
end

--- Places the page's parts in what scrolls (the text is broken into lines once).
function Book:layout()
    local book = self:book()
    if not book then
        return
    end
    local f = faces()
    local w = Theme.S(632)
    local L = {}
    L.cover_w = S(300)
    L.cover_h = math.floor(L.cover_w * Covers.ratio(book.id, true) + 0.5)
    L.cover_x = math.floor((w - L.cover_w) / 2)
    L.cover_y = S(18)
    local y = L.cover_y + L.cover_h + S(16)
    L.title_y = y
    L.mark_w = S(76)
    L.title = Theme.wrap(book.title or "", f.title, w - S(88) - L.mark_w - S(8))
    L.title_line = math.floor(f.title.size * 1.1 + 0.5)
    y = y + #L.title * L.title_line + S(5)
    L.author_y = y
    y = y + S(22 * f.k)
    L.series = Library.series(book)
    if L.series then
        L.series_y = y + S(2)
        y = y + S(24 * f.k)
    end
    L.stars_y = y + S(6)
    y = L.stars_y + S(30) + S(14)
    L.about_y = y
    L.about_line = math.floor(f.about.size * 1.38 + 0.5)
    L.about = {}
    for _, paragraph in ipairs(Theme.paragraphs(book.description)) do
        for _, line in ipairs(Theme.wrap(paragraph, f.about, w - S(88))) do
            L.about[#L.about + 1] = line
        end
        L.about[#L.about + 1] = false
    end
    if L.about[#L.about] == false then
        L.about[#L.about] = nil
    end
    local gaps = 0
    for _, line in ipairs(L.about) do
        if line == false then
            gaps = gaps + 1
        end
    end
    y = y + (#L.about - gaps) * L.about_line + gaps * math.floor(L.about_line * 0.5)

    -- The metadata, under the ornament: the names' column as wide as the longest word among them (at least 120),
    -- names and values broken into lines in their columns, each row at least 40 tall with its lines in the middle.
    L.rule_y = y + S(28)
    y = L.rule_y + S(20)
    L.icon = S(20 * f.k)
    L.icon_col = S(36 * f.k)
    L.field_line = math.floor(f.field.size * 1.25 + 0.5)
    L.value_line = math.floor(f.value.size * 1.4 + 0.5)
    local rows = metadata(book)
    local names = S(120)
    for _, row in ipairs(rows) do
        row.name = I18n.t(row[2])
        for word in row.name:gmatch("%S+") do
            names = math.max(names, Theme.textWidth(word, f.field) + S(8))
        end
    end
    L.names_col = names
    local value_w = w - S(88) - L.icon_col - names
    L.meta = {}
    for _, row in ipairs(rows) do
        local value = row[3] and tostring(row[3]):gsub("^%s+", ""):gsub("%s+$", "") or ""
        local item = {
            icon = row[1],
            names = Theme.wrap(row.name, f.field, names - S(8)),
            blank = value == "",
        }
        item.values = item.blank and { "—" } or Theme.wrap(value, f.value, value_w)
        local inner = math.max(#item.names * L.field_line, #item.values * L.value_line, L.icon)
        item.y = y
        item.h = math.max(S(40 * f.k), inner + S(12))
        L.meta[#L.meta + 1] = item
        y = y + item.h
    end
    y = y + S(30)
    self.L = L
    self.content = y
end

function Book:paint(bb)
    local p = Theme.palette()
    local f = faces()
    local w, h = bb:getWidth(), bb:getHeight()
    local book = self:book()
    local top = S(Chrome.HEADER) + 1
    local bottom = h - S(Chrome.BAR)
    self.scroll = { top = top, height = bottom - top, content = self.content or 0 }
    Theme.rect(bb, 0, top, w, bottom - top, p.bg)
    if book and self.L then
        self:paintBook(bb, book, top - self.offset, p, f)
    end
    Chrome.backHeader(self, bb, { onBack = self.onBack, onAI = self.onAI, ai_open = self.ai_open })
    Chrome.bottomBar(self, bb, {
        active = "book",
        book = book,
        label = book and I18n.t(READ_LABEL[Organize.readAction(book)]),
        onLibrary = self.onBack,
        onBook = function() self:read() end,
        onAccount = self.onAccount,
    })
end

function Book:paintBook(bb, book, y0, p, f)
    local L = self.L
    local w = bb:getWidth()
    local line = math.max(1, S(1))
    local view_top = self.scroll.top
    local view_bottom = view_top + self.scroll.height

    -- The cover, with a hairline around it (a light cover on the white page).
    local cx, cy = L.cover_x, y0 + L.cover_y
    if cy + L.cover_h > view_top and cy < view_bottom then
        Covers.paint(bb, book, cx, cy, L.cover_w, L.cover_h, true, S(5))
        Theme.border(bb, cx - line, cy - line, L.cover_w + 2 * line, L.cover_h + 2 * line, line, p.line, S(5))
        local fraction = Library.progress(book)
        if fraction then
            Chrome.progress(bb, cx, cy + L.cover_h - S(6), L.cover_w, S(6), fraction)
        end
        local tap_top = math.max(cy, view_top)
        local tap_bottom = math.min(cy + L.cover_h, view_bottom)
        if tap_bottom > tap_top then
            self:tap(cx, tap_top, L.cover_w, tap_bottom - tap_top, function() self:read() end)
        end
    end

    -- The title, the author, the series.
    local x = S(44)
    local base = y0 + L.title_y + Theme.ascent(f.title) - S(4)
    for _, text in ipairs(L.title) do
        if base + L.title_line > view_top and base - L.title_line < view_bottom then
            Theme.text(bb, x, base, text, f.title, p.ink)
        end
        base = base + L.title_line
    end
    local ay = y0 + L.author_y + S(17 * f.k)
    if ay + S(24 * f.k) > view_top and ay - S(24 * f.k) < view_bottom then
        local author = book.authors and book.authors[1] or I18n.t("book.unknownAuthor")
        Theme.text(bb, x, ay, author, f.author, p.muted, w - S(88) - L.mark_w)
    end
    if L.series then
        local sy = y0 + L.series_y
        if sy + S(24 * f.k) > view_top and sy < view_bottom then
            Theme.paintIcon(bb, "bookmark", x - S(2), sy + S(1), S(18 * f.k), p.hex.brass_ink)
            Theme.text(bb, x + S(20 * f.k), sy + S(15 * f.k), L.series, f.series, p.brass_ink, w - S(88 + 20 * f.k) - L.mark_w)
        end
    end

    -- The stars: a tap on one gives that many, on the last one given takes them.
    local size, step = S(30), S(36)
    local sty = y0 + L.stars_y
    if sty + size > view_top and sty < view_bottom then
        local rating = book.rating or 0
        for i = 1, 5 do
            local sx = x - S(2) + (i - 1) * step
            Theme.paintIcon(bb, i <= rating and "star" or "star-border", sx, sty, size, p.hex.brass)
            self:tap(sx - S(3), sty - S(8), step, size + S(16), function()
                if i == rating then
                    self:rate(nil)
                else
                    self:rate(i)
                end
            end)
        end
    end

    -- Read (or Abandoned), beside the title.
    local isize = S(32)
    local my = y0 + L.title_y + S(2)
    if my + isize + S(28) > view_top and my < view_bottom then
        local state = Library.state(book)
        local icon = state == "read" and "done" or state == "abandoned" and "abandoned" or "done-outline"
        local color = state == "read" and "moss" or state == "abandoned" and "abandoned" or "muted"
        local label = I18n.t(state == "abandoned" and "book.abandoned" or "book.finished")
        local mx = w - S(44) - L.mark_w
        Theme.paintIcon(bb, icon, mx + math.floor((L.mark_w - isize) / 2), my, isize, p.hex[color])
        local lw = Theme.textWidth(label, f.mark)
        Theme.text(bb, mx + math.floor((L.mark_w - lw) / 2), my + isize + S(17), label, f.mark, p[color])
        self:tap(mx - S(8), my - S(8), L.mark_w + S(16), isize + S(36), function()
            self:mark(state, Geom:new{ x = mx, y = my, w = L.mark_w, h = isize + S(24) })
        end)
    end

    -- The About.
    local about_y = y0 + L.about_y + Theme.ascent(f.about)
    local about_gap = math.floor(L.about_line * 0.5)
    for _, text in ipairs(L.about) do
        if text then
            if about_y >= view_bottom + L.about_line then
                break
            end
            if about_y > view_top - L.about_line then
                Theme.text(bb, x, about_y, text, f.about, p.ink)
            end
            about_y = about_y + L.about_line
        else
            about_y = about_y + about_gap
        end
    end

    -- The metadata, as text.
    local ry = y0 + L.rule_y
    if ry > view_top and ry < view_bottom then
        local half = math.floor((w - S(88)) / 2)
        Theme.ornament(bb, x + half, ry, half)
    end
    local names_x = x + L.icon_col
    local values_x = names_x + L.names_col
    for _, item in ipairs(L.meta) do
        local top = y0 + item.y
        if top >= view_bottom then
            break
        end
        if top + item.h > view_top then
            local mid = top + math.floor(item.h / 2)
            Theme.paintIcon(bb, item.icon, x, mid - math.floor(L.icon / 2), L.icon, p.hex.muted)
            local ny = mid - math.floor(#item.names * L.field_line / 2)
            for i, text in ipairs(item.names) do
                Theme.text(bb, names_x, ny + (i - 1) * L.field_line + Theme.ascent(f.field) + S(1), text, f.field, p.muted)
            end
            local vy = mid - math.floor(#item.values * L.value_line / 2)
            for i, text in ipairs(item.values) do
                Theme.text(bb, values_x, vy + (i - 1) * L.value_line + Theme.ascent(f.value) + S(2), text, f.value,
                    item.blank and p.field or p.ink)
            end
        end
    end
end

--- Gives the book rating stars (nil takes them): shown at once, sent now or at the next sync.
function Book:rate(rating)
    local book = self:book()
    book.rating = rating
    self.dirty = true
    Sync.send("books/rating", { ids = { book.id }, rating = rating }, "rating:" .. book.id)
    local region
    if self.L and self.scroll then
        local y = self.scroll.top + self.L.stars_y - self.offset - S(4)
        local top = math.max(self.scroll.top, y)
        local bottom = math.min(self.scroll.top + self.scroll.height, y + S(38))
        if bottom > top then
            region = Geom:new{ x = S(38), y = top, w = S(36) * 5 + S(8), h = bottom - top }
        end
    end
    self:refresh("ui", region)
end

--- Read: a book not read is marked read; one read or abandoned offers the other marks.
function Book:mark(state, anchor)
    if state == "unread" then
        return self:setState("read")
    end
    local items = {}
    if state == "read" then
        items[1] = { icon = "abandoned", label = I18n.t("book.markAbandoned"), color = "abandoned", action = function() self:setState("abandoned") end }
    else
        items[1] = { icon = "done", label = I18n.t("book.markRead"), color = "moss", action = function() self:setState("read") end }
    end
    items[2] = { icon = "remove-done", label = I18n.t("book.markUnread"), action = function() self:setState("unread") end }
    Popover:new{ anchor = anchor, items = items, width = S(320) }:show()
end

function Book:setState(status)
    local book = self:book()
    local now = os.time() * 1000
    local reading = book.reading or {}
    if status == "read" then
        reading.finishedAt, reading.abandonedAt = now, nil
        book.reading = reading
    elseif status == "abandoned" then
        reading.abandonedAt = now
        book.reading = reading
    else
        -- Not read: its progress and its place go, and it opens from the start.
        book.reading = nil
        book.position = nil
        Store.forgetPlace(book.id)
    end
    self.dirty = true
    Sync.send("reading/status", { ids = { book.id }, status = status }, "status:" .. book.id)
    self:layout()
    self:refresh("ui")
end

return Book
