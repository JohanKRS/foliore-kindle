--[[--
Statistics (the approved mockups, kindle-app/estatisticas/): the web's
sections in the web's order, down a page that scrolls. The numbers; the books
being read; the books read in a year, as piles of spines in their covers'
colours (those abandoned striped, in the month they were left); the reading's rhythm (streaks, the days of the last
months, the hours and the days of the week); the ratings; authors and series;
languages and genres; the years the books came out.

Everything comes from the library this Kindle keeps but the time spent
reading, which GET stats gives (the last answer is kept, for when there is no
network) with the time read here and not sent yet.
]]
local Api = require("foliore/api")
local Base = require("foliore/ui/base")
local Chrome = require("foliore/ui/chrome")
local Covers = require("foliore/ui/covers")
local I18n = require("foliore/i18n")
local Store = require("foliore/store")
local StatsModel = require("foliore/statsmodel")
local Sync = require("foliore/sync")
local Theme = require("foliore/theme")
local Tones = require("foliore/ui/tones")
local UIManager = require("ui/uimanager")
local logger = require("logger")

local S = Theme.S

local HOUR_MS = 3600000
-- The page's margins and the width between them, in the mockups' units.
local PAD = 36
local CW = 560

-- Where each face's glyphs sit in a line (ascender, descender, per em): Cormorant and Noto Sans.
local METRICS = { serif = { 0.924, 0.287 }, sans = { 1.069, 0.293 } }

--- The baseline of a line of text px tall in a box lh tall from top (all in the mockups' units).
local function base(top, px, lh, kind)
    local m = METRICS[kind or "sans"]
    lh = lh or (m[1] + m[2]) * px
    return top + (lh - (m[1] + m[2]) * px) / 2 + m[1] * px
end

local function sans(px, lh)
    return lh or (METRICS.sans[1] + METRICS.sans[2]) * px
end

local Stats = Base:extend{
    name = "foliore_stats",
    -- Covers are pictures: the Kindle dithers them when it refreshes.
    dithered = true,
}

-- ---- The time read ----

local function knownTime()
    local time = {}
    for _, row in ipairs(Store.get("stats_time") or {}) do time[#time + 1] = row end
    for _, entry in ipairs(Store.queue()) do
        local body = entry.body
        if entry.route == "reading/position" and body and body.seconds and body.at then
            time[#time + 1] = { math.floor(body.at / HOUR_MS), body.id, body.seconds }
        end
    end
    return time
end

local function online()
    local ok, NetworkMgr = pcall(require, "ui/network/manager")
    return not ok or NetworkMgr:isConnected() ~= false
end

-- ---- The screen ----

--- Stats:new{ onOpen(book), onSeries(name), onLibrary, onRead(book), onAccount }.
function Stats:setup()
    self.offset = self.offset or 0
    self.all_series = false
    self.time = knownTime()
    self:compute()
    self.stop_tones = Tones.measure(Store.books(), function()
        self:soon()
    end)
    Api.defer(function() self:fetch() end, 0.3)
end

function Stats:onCloseWidget()
    self.closed = true
    if self.stop_tones then
        self.stop_tones()
        self.stop_tones = nil
    end
end

--- Asks the server for the hours read (after sending the time read here), and shows them.
function Stats:fetch()
    if self.closed or not online() then
        return
    end
    if not Sync.sendQueued() and #Store.queue() > 0 then return end
    local result = Api.request({ route = "stats", timeout = { 8, 20 } })
    if self.closed then
        return
    end
    if result.status == 200 and result.json and type(result.json.time) == "table" then
        local rows = {}
        for _, row in ipairs(result.json.time) do
            if type(row) == "table" and type(row[1]) == "number" and type(row[3]) == "number" then
                rows[#rows + 1] = { row[1], tostring(row[2]), row[3] }
            end
        end
        Store.set("stats_time", rows)
        Store.save()
        self.time = knownTime()
        self:compute()
        self:refresh("ui")
    elseif result.status ~= 200 then
        logger.info("Foliore: the statistics' time could not be fetched", result.status, result.error)
    end
end

function Stats:compute()
    self.stats = StatsModel.compute(Store.books(), self.time, os.time() * 1000)
    local years = {}
    for year in pairs(self.stats.years) do
        years[year] = true
    end
    for year in pairs(self.stats.left) do
        years[year] = true
    end
    local this_year = os.date("*t").year
    local list = {}
    for year in pairs(years) do
        list[#list + 1] = year
    end
    table.sort(list)
    if #list > 0 and not years[this_year] then
        list[#list + 1] = this_year
        table.sort(list)
    end
    self.years = list
    if not self.year or not years[self.year] then
        self.year = list[#list]
    end
    self.current_book = require("foliore/ui/library").current()
    self:layout()
end

--- Repaints soon, once for a burst of changes (the covers' colours, measured a few at a time).
function Stats:soon()
    if self.pending or self.closed then
        return
    end
    self.pending = true
    UIManager:scheduleIn(0.6, function()
        self.pending = false
        if not self.closed then
            self:refresh("ui")
        end
    end)
end

-- ---- Drawing helpers ----

--- A place that answers a tap, within the part that scrolls.
function Stats:hit(x, y, w, h, action)
    local s = self.scroll
    local top, bottom = math.max(y, s.top), math.min(y + h, s.top + s.height)
    if bottom > top then
        self:tap(x, top, w, bottom - top, action)
    end
end

--- A book's colour for this screen (its cover's), lightened toward the background by fade (0 to 1).
local function tone(book, fade)
    local hex = Tones.hex(book)
    if fade and fade > 0 then
        hex = Tones.mix(hex, Theme.palette().hex.bg, fade)
    end
    return Tones.color(hex, Theme.color())
end

local function mixed(a, b, t)
    return Tones.color(Tones.mix(a, b, t), Theme.color())
end

--- A book's cover filling the box (cut to its middle, as object-fit: cover), with round corners.
local function coverBox(bb, book, x, y, w, h, radius)
    local p = Theme.palette()
    local tw, th, ratio = Covers.dimensions(book.id, false)
    local iw, ih = w, math.floor(w * ratio + 0.5)
    if ih < h then
        iw, ih = math.floor(h / ratio + 0.5), h
    end
    -- Only decode the full-resolution cover when the thumbnail is smaller than the target box.
    local full = w > S(120) and not (tw and th and tw >= iw and th >= ih)
    local image = (full and Covers.get(book.id, iw, ih, true)) or Covers.get(book.id, iw, ih, false)
    if image then
        bb:blitFrom(image, x, y, math.floor((image:getWidth() - w) / 2), math.floor((image:getHeight() - h) / 2), w, h)
        Covers.corners(bb, x, y, w, h, radius, p.bg)
    else
        Covers.paint(bb, book, x, y, w, h, false, radius)
    end
end

--- A bar with its right end round (the web's bars), left end square.
local function bar(bb, x, y, w, h, color)
    Theme.pill(bb, x, y, w, h, color, true)
end

--- A column rising from its foot, its top corners round.
local function column(bb, x, foot, w, h, color, radius)
    if h <= 0 then
        return
    end
    local r = math.min(radius, math.floor(h / 2), math.floor(w / 2))
    if r >= 1 then
        Theme.roundRect(bb, x, foot - h, w, h, color, r)
        Theme.rect(bb, x, foot - r, w, r, color)
    else
        Theme.rect(bb, x, foot - h, w, h, color)
    end
end

--- Five stars, filled to value (3.6: three stars and most of the fourth).
local function stars(bb, x, y, size, gap, value)
    local p = Theme.palette()
    local track = Theme.icon("star", size, p.hex.faint)
    local fill = Theme.icon("star", size, p.hex.brass)
    for i = 0, 4 do
        local sx = x + i * (size + gap)
        if track then
            bb:alphablitFrom(track, sx, y, 0, 0, size, size)
        end
        local part = math.max(0, math.min(1, value - i))
        if fill and part > 0 then
            bb:alphablitFrom(fill, sx, y, 0, 0, math.floor(size * part + 0.5), size)
        end
    end
end

local function capitalized(text)
    local first, rest = text:match("^([%z\1-\127\194-\244][\128-\191]*)(.*)$")
    if not first then
        return text
    end
    if #first == 1 then
        return first:upper() .. rest
    end
    if first:byte(1) == 0xC3 and first:byte(2) >= 0xA0 and first:byte(2) <= 0xBE then
        return "\195" .. string.char(first:byte(2) - 32) .. rest
    end
    return text
end

-- ---- Layout: the page as blocks, each painted when in view ----

-- The page's figures are lining (as the web's, lining-nums), its titles' too.
local function faces()
    return {
        number = Theme.face(Theme.SERIF, 44, true),
        label = Theme.face(Theme.SANS, 14.5),
        h2 = Theme.face(Theme.SERIF, 31, true),
        h3 = Theme.face(Theme.SERIF, 22, true),
        big = Theme.face(Theme.SERIF, 66, true),
        side = Theme.face(Theme.SERIF, 24, true),
        small = Theme.face(Theme.SANS, 13.5),
        tiny = Theme.face(Theme.SANS, 13),
        tinier = Theme.face(Theme.SANS, 12.5),
        cal = Theme.face(Theme.SANS, 11.5),
        tiny_bold = Theme.face(Theme.SANS_BOLD, 13),
        pace = Theme.face(Theme.SERIF, 32, true),
        book = Theme.face(Theme.SERIF_BOLD, 18, true),
        person = Theme.face(Theme.SERIF_BOLD, 21, true),
        row = Theme.face(Theme.SANS, 14.5),
        bars = Theme.face(Theme.SANS, 15.5),
        link = Theme.face(Theme.SANS, 14),
        empty = Theme.face(Theme.SERIF, 24, true),
    }
end

--- Adds a block h units tall; paint(bb, y) gets its top in pixels on the screen.
function Stats:add(h, paint)
    self.blocks[#self.blocks + 1] = { y = self.y, h = h, paint = paint }
    self.y = self.y + h
end

function Stats:layout()
    self.blocks = {}
    self.y = 0
    self.f = faces()
    local stats = self.stats
    if stats.total == 0 then
        local f = self.f
        self:add(200, function(bb, y)
            local p = Theme.palette()
            local text = I18n.t("stats.emptyTitle")
            local w = bb:getWidth()
            Theme.text(bb, math.floor((w - Theme.textWidth(text, f.empty)) / 2), y + S(120), text, f.empty, p.muted)
        end)
    else
        self:figures()
        if #stats.reading > 0 then
            self:bookRow(I18n.t("stats.readingNow"), stats.reading, function(book, percent)
                return I18n.t("stats.percent", { percent = percent })
            end)
        end
        -- Only with a book read or left on a date (books marked read without one have no year).
        if #self.years > 0 then
            self:shelf()
        end
        if stats.time.readCount > 0 then
            self:rhythm()
        end
        if stats.ratings.count > 0 then
            self:ratings()
        end
        self:people()
        self:collection()
    end
    self:add(40, function() end)
    self.content = S(self.y)
end

--[[--
Where a page down from offset goes: the next section's title comes to the top
when it shows on this screen; in a section taller than the screen, the first
block that did not fit whole does. Nothing is skipped either way.
]]
function Stats:pageDown(offset)
    local height = self.scroll.height
    for _, block in ipairs(self.blocks) do
        local at = S(block.y)
        if block.section and at > offset then
            if at <= offset + height then
                return at
            end
            break
        end
    end
    for _, block in ipairs(self.blocks) do
        local at = S(block.y)
        if at > offset and S(block.y + block.h) > offset + height then
            return at
        end
    end
end

--[[--
A page: down to the next section (see pageDown); up, back where the page down
came from, so a page up undoes one. Coming from elsewhere, up goes to the title
of a section that starts within a screen above, or else to the first block a
page down from which comes back here.
]]
function Stats:pageStep(dir)
    local s = self.scroll
    if not s or not self.blocks then
        return Base.pageStep(self, dir)
    end
    local max = math.max(0, s.content - s.height)
    local offset, target = self.offset, nil
    self.trail = self.trail or {}
    local trail = self.trail
    if dir > 0 then
        target = self:pageDown(offset)
        target = target and math.min(target, max)
        if target and target ~= offset then
            trail[#trail + 1] = { from = offset, to = target }
        end
    else
        local last = trail[#trail]
        if last and last.to == offset then
            trail[#trail] = nil
            target = last.from
        else
            self.trail = {}
            for _, block in ipairs(self.blocks) do
                local at = S(block.y)
                if at >= offset then
                    break
                end
                if block.section and at >= offset - s.height then
                    target = at
                end
            end
            if not target then
                for _, block in ipairs(self.blocks) do
                    local at = S(block.y)
                    if at >= offset then
                        break
                    end
                    local down = at >= offset - s.height and self:pageDown(at)
                    if down and math.min(down, max) >= offset then
                        target = at
                        break
                    end
                end
            end
        end
    end
    if not target or target == offset then
        return Base.pageStep(self, dir)
    end
    return target - offset
end

--- Every gesture up or down turns a page, as in the library.
function Stats:fingerStep(dy)
    if math.abs(dy) < S(12) then
        return 0
    end
    return self:pageStep(dy > 0 and 1 or -1)
end

function Stats:rule()
    self:add(23, function(bb, y)
        Theme.ornament(bb, S(PAD) + math.floor(S(CW) / 2), y + S(22), math.floor(S(CW) / 2))
    end)
end

function Stats:h2(text, aside)
    local f = self.f
    self:add(62.1, function(bb, y)
        local p = Theme.palette()
        Theme.text(bb, S(PAD), y + S(base(18, 31, 34.1, "serif")), text, f.h2, p.ink)
        if aside then
            aside(bb, y)
        end
    end)
    -- A section's title: where a page down stops.
    self.blocks[#self.blocks].section = true
end

function Stats:h3(text)
    local f = self.f
    self:add(50.6, function(bb, y)
        Theme.text(bb, S(PAD), y + S(base(16, 22, nil, "serif")), text, f.h3, Theme.palette().ink)
    end)
end

-- ---- Sections ----

function Stats:figures()
    local stats, f = self.stats, self.f
    local figures = {
        { "books", stats.total },
        { "read", stats.finished },
        { "reading", #stats.reading },
    }
    if #stats.abandoned > 0 then
        figures[#figures + 1] = { "abandoned", #stats.abandoned }
    end
    figures[#figures + 1] = { "authors", #stats.authors }
    figures[#figures + 1] = { "series", #stats.series }
    if stats.time.total > 0 then
        figures[#figures + 1] = { "hours", math.floor(stats.time.total / 3600 + 0.5) }
    end
    -- In rows of four at most, as even as they can be (four and three, three and three), each
    -- row's figures sharing its whole width (so the blocks are centred on the page): no row ends
    -- with a gap.
    local rows = math.ceil(#figures / 4)
    local laid, first = {}, 1
    for row = 1, rows do
        local n = math.floor((#figures - first + 1) / (rows - row + 1) + 0.999)
        laid[row] = { first = first, n = n }
        first = first + n
    end
    self:add(22 + rows * 70 + (rows - 1) * 18, function(bb, y)
        local p = Theme.palette()
        for row, r in ipairs(laid) do
            local col_w = CW / r.n
            local top = 22 + (row - 1) * 88
            for col = 0, r.n - 1 do
                local figure = figures[r.first + col]
                local x = PAD + col * col_w
                if col > 0 then
                    Theme.rect(bb, S(x), y + S(top), math.max(1, S(1)), S(70), p.line)
                end
                -- Number and label centred in their block.
                local cx = S(x + col_w / 2)
                local number = I18n.number(figure[2])
                local label = I18n.t("stats.figure." .. figure[1], { count = figure[2] })
                local lw = math.min(Theme.textWidth(label, f.label), S(col_w - 20))
                Theme.text(bb, cx - math.floor(Theme.textWidth(number, f.number) / 2), y + S(base(top, 44, 44, "serif")),
                    number, f.number, p.ink)
                Theme.text(bb, cx - math.floor(lw / 2), y + S(base(top + 50, 14.5)), label, f.label, p.muted, S(col_w - 20))
            end
        end
    end)
end

--- A row of covers (up to six) with how far each was read: the books being read.
function Stats:bookRow(title, books, meta)
    local f = self.f
    self:rule()
    self:h2(title)
    local shown = {}
    for i = 1, math.min(6, #books) do
        shown[i] = books[i]
    end
    local w, h, gap = 166, 249, 22
    local line = 18 * 1.15
    for first = 1, #shown, 3 do
        local cards, lines = {}, 1
        for i = first, math.min(first + 2, #shown) do
            local book = shown[i]
            local title_lines = Theme.wrap(book.title or "", f.book, S(w), 3)
            lines = math.max(lines, #title_lines)
            local percent = math.floor((book.reading.fraction or 0) * 100)
            cards[#cards + 1] = { book = book, lines = title_lines, percent = percent, meta = meta(book, percent) }
        end
        local row_h = h + 8 + 4 + 8 + lines * line + 3 + sans(13)
        self:add(row_h + (first + 3 <= #shown and 18 or 0), function(bb, y)
            local p = Theme.palette()
            for i, card in ipairs(cards) do
                local x = PAD + (i - 1) * (w + gap)
                coverBox(bb, card.book, S(x), y, S(w), S(h), S(4))
                local ty = y + S(h + 8)
                Theme.rect(bb, S(x), ty, S(w), math.max(2, S(4)), p.faint)
                Theme.rect(bb, S(x), ty, math.floor(S(w) * card.percent / 100 + 0.5), math.max(2, S(4)), p.brass)
                local top = h + 8 + 4 + 8
                for j, text in ipairs(card.lines) do
                    Theme.text(bb, S(x), y + S(base(top + (j - 1) * line, 18, line, "serif")), text, f.book, p.ink)
                end
                top = top + #card.lines * line + 3
                if card.meta ~= "" then
                    Theme.text(bb, S(x), y + S(base(top, 13)), card.meta, f.tiny, p.muted, S(w))
                end
                self:hit(S(x), y, S(w), S(top + sans(13)), function()
                    self.onOpen(card.book)
                end)
            end
        end)
    end
end

--- Books read in a year: the count, a few facts, and the piles of spines by month.
function Stats:shelf()
    local stats, f = self.stats, self.f
    local formats = I18n.formats()
    local year = self.year or os.date("*t").year
    local this_year, this_month = os.date("*t").year, os.date("*t").month
    local months = stats.years[year] or {}
    local left = stats.left[year] or {}
    local count, left_count, most = 0, 0, 3
    for m = 1, 12 do
        local read, gone = months[m] and #months[m] or 0, left[m] and #left[m] or 0
        count, left_count = count + read, left_count + gone
        most = math.max(most, read + gone)
    end
    local index = 1
    for i, y in ipairs(self.years) do
        if y == year then
            index = i
        end
    end
    local elapsed = year == this_year and this_month or 12
    local busiest
    for m = 1, 12 do
        local n = months[m] and #months[m] or 0
        if n > (busiest and #months[busiest] or 0) then
            busiest = m
        end
    end
    local spans = {}
    for m = 1, 12 do
        for _, entry in ipairs(months[m] or {}) do
            local counted = stats.time.perBook[entry.book.id]
            if counted and counted.first <= entry.at then
                spans[#spans + 1] = math.floor((StatsModel.shiftDay(entry.at, 0) - StatsModel.shiftDay(counted.first, 0)) / StatsModel.DAY_MS + 0.5) + 1
            end
        end
    end
    local facts = { { I18n.number(count / elapsed, 1), I18n.t("stats.perMonth") } }
    if busiest then
        facts[#facts + 1] = { capitalized(formats.months[busiest]), I18n.t("stats.busiestMonth", { count = #months[busiest] }) }
    end
    if #spans > 0 then
        local sum = 0
        for _, s in ipairs(spans) do
            sum = sum + s
        end
        local days = math.floor(sum / #spans + 0.5)
        facts[#facts + 1] = { I18n.t("stats.days", { count = days }), I18n.t("stats.perBook") }
    end

    self:rule()
    local years = self.years
    self:h2(I18n.t("stats.readIn", { year = year }), #years > 1 and function(bb, y)
        local p = Theme.palette()
        local size = S(40)
        local cy = y + S(31)
        for i, step in ipairs({ -1, 1 }) do
            local x = S(PAD + CW - 40 - (i == 1 and 50 or 0))
            local target = years[index + step]
            local border = target and p.field or p.line
            Theme.border(bb, x, cy - math.floor(size / 2), size, size, math.max(1, S(1)), border, math.floor(size / 2))
            local icon = S(22)
            Theme.paintIcon(bb, step < 0 and "chevron-left" or "chevron-right", x + math.floor((size - icon) / 2),
                cy - math.floor(icon / 2), icon, target and p.hex.ink or p.hex.line)
            if target then
                self:hit(x - S(5), cy - math.floor(size / 2) - S(5), size + S(10), size + S(10), function()
                    self.year = target
                    self:layout()
                    self:refresh("ui")
                end)
            end
        end
    end or nil)

    local left_line = left_count > 0 and I18n.t("stats.abandonedCount", { count = left_count }) or nil
    local big_h = 2 + 62.7 + sans(15) + (left_line and sans(13.5) + 2 or 0)
    local side_h = #facts * 32.4
    self:add(math.max(big_h, side_h), function(bb, y)
        local p = Theme.palette()
        Theme.text(bb, S(PAD), y + S(base(2, 66, 62.7, "serif")), I18n.number(count), f.big, p.ink)
        Theme.text(bb, S(PAD), y + S(base(2 + 62.7, 15)), I18n.t("stats.booksRead", { count = count }), Theme.face(Theme.SANS, 15), p.muted)
        if left_line then
            Theme.text(bb, S(PAD), y + S(base(2 + 62.7 + sans(15) + 2, 13)), left_line, f.tiny, p.muted)
        end
        local x = S(PAD + 230)
        for i, fact in ipairs(facts) do
            local top = (i - 1) * 32.4
            local baseline = y + S(base(top, 24, 26.4, "serif"))
            local vw = Theme.text(bb, x, baseline, fact[1], f.side, p.ink)
            Theme.text(bb, x + vw + S(8), baseline, fact[2], f.small, p.muted, S(PAD + CW) - x - vw - S(8))
        end
    end)

    -- The piles: spines get thinner when a month holds many books; the shelf is as tall as its tallest pile.
    local spine = math.max(5, math.min(13, math.floor((176 - (most - 1) * 3) / most)))
    local shelf_h = most * (spine + 3) + sans(13) + 4 + 2
    self:add(14 + shelf_h + 1.5 + 7 + sans(13), function(bb, y)
        local p = Theme.palette()
        local col = CW / 12
        local foot = y + S(14 + shelf_h)
        local line = math.max(1, S(1.5))
        Theme.rect(bb, S(PAD), foot, S(CW), line, p.ink)
        for m = 1, 12 do
            local cx = PAD + (m - 0.5) * col
            local pile = {}
            for _, entry in ipairs(months[m] or {}) do
                pile[#pile + 1] = { entry = entry }
            end
            for _, entry in ipairs(left[m] or {}) do
                pile[#pile + 1] = { entry = entry, abandoned = true }
            end
            local top = foot - S(2)
            for k, item in ipairs(pile) do
                local book = item.entry.book
                local sw = col * (70 + Tones.wobble(book.id, 24)) / 100
                local shift = col * (Tones.wobble(book.title or "", 12) - 6) / 100
                local x = S(cx - sw / 2 + shift / 2)
                local sy = top - S(spine) - (k - 1) * S(spine + 3)
                local w, h = S(sw), S(spine)
                if item.abandoned then
                    Theme.roundRect(bb, x, sy, w, h, tone(book, 0.55), math.max(1, S(2)))
                else
                    Theme.roundRect(bb, x, sy, w, h, tone(book), math.max(1, S(2)))
                    -- The bands near each end of a spine.
                    local band = mixed(Tones.hex(book), "#ffffff", 0.55)
                    local inset = math.max(1, S(3))
                    if h > 2 * inset + 1 then
                        Theme.rect(bb, x + S(4), sy + inset, math.max(1, S(2)), h - 2 * inset, band)
                        Theme.rect(bb, x + w - S(4) - math.max(1, S(2)), sy + inset, math.max(1, S(2)), h - 2 * inset, band)
                    end
                end
                self:hit(x, sy - S(1), w, h + S(3), function()
                    self.onOpen(book)
                end)
            end
            local read = months[m] and #months[m] or 0
            if read > 0 then
                local text = I18n.number(read)
                local ty = top - #pile * S(spine + 3) + S(3) - S(4)
                Theme.text(bb, S(cx) - math.floor(Theme.textWidth(text, f.tiny) / 2), ty - S(METRICS.sans[2] * 13), text, f.tiny, p.muted)
            end
            local name = formats.months_narrow[m]
            local current = year == this_year and m == this_month
            local future = year == this_year and m > this_month
            local face = current and f.tiny_bold or f.tiny
            local color = current and p.ink or (future and mixed(p.hex.muted, p.hex.bg, 0.55) or p.muted)
            Theme.text(bb, S(cx) - math.floor(Theme.textWidth(name, face) / 2), foot + line + S(base(7, 13)), name, face, color)
        end
    end)
end

--- The rhythm: streaks and times, the days of the last half year, the hours and the days of the week.
function Stats:rhythm()
    local stats, f = self.stats, self.f
    local formats = I18n.formats()
    local now = stats.now
    local this_year = os.date("*t").year
    local tiles = {
        { I18n.t("stats.days", { count = stats.time.current }), I18n.t("stats.currentStreak") },
        { I18n.t("stats.days", { count = stats.time.longest }), I18n.t("stats.longestStreak") },
    }
    if stats.time.total > 0 then
        tiles[#tiles + 1] = { I18n.duration(stats.time.lastWeek), I18n.t("stats.lastWeek") }
    end
    if stats.time.year > 0 then
        tiles[#tiles + 1] = { I18n.duration(stats.time.year), I18n.t("stats.thisYear", { year = this_year }) }
    end
    self:rule()
    self:h2(I18n.t("stats.rhythm"))
    local rows = math.ceil(#tiles / 2)
    self:add(rows * 52 + (rows - 1) * 10, function(bb, y)
        local p = Theme.palette()
        for i, tile in ipairs(tiles) do
            local x = PAD + ((i - 1) % 2) * 280
            local top = math.floor((i - 1) / 2) * 62
            Theme.text(bb, S(x), y + S(base(top, 32, 33.6, "serif")), tile[1], f.pace, p.ink, S(270))
            Theme.text(bb, S(x), y + S(base(top + 33.6, 13.5)), tile[2], f.small, p.muted, S(270))
        end
    end)

    -- The calendar: a column per week (the last 26), a row per day, darker for more time read.
    local weeks = 26
    local first = formats.week_start
    local today = StatsModel.shiftDay(now, 0)
    local weekday = os.date("*t", math.floor(today / 1000)).wday - 1
    local back = (weekday - first + 7) % 7
    local start = StatsModel.shiftDay(today, -(back + (weeks - 1) * 7))
    local cells, month_labels = {}, {}
    for w = 0, weeks - 1 do
        for d = 0, 6 do
            local at = StatsModel.shiftDay(start, w * 7 + d)
            if at <= today then
                local key = StatsModel.dayKey(at)
                local day = stats.time.days[key]
                local secs = day and day.seconds or 0
                local level = 0
                if secs > 0 then
                    level = 1 + (secs >= 900 and 1 or 0) + (secs >= 1800 and 1 or 0) + (secs >= 3600 and 1 or 0)
                elseif stats.time.readDays[key] then
                    level = 1
                end
                cells[#cells + 1] = { w = w, d = d, level = level, at = at }
                if w <= weeks - 2 then
                    local t = os.date("*t", math.floor(at / 1000))
                    if t.day == 1 then
                        month_labels[#month_labels + 1] = { w = w, text = formats.months_short[t.month] }
                    end
                end
            end
        end
    end
    local cal_h = 14 + 15.7 + 3 + 7 * 13 + 6 * 3
    self:add(cal_h + 8 + 17, function(bb, y)
        local p = Theme.palette()
        local top = 14
        for _, label in ipairs(month_labels) do
            Theme.text(bb, S(PAD + 38 + label.w * 19), y + S(base(top, 11.5, 15.7)), label.text, f.cal, p.muted)
        end
        local grid = top + 15.7 + 3
        for _, row in ipairs({ 1, 3, 5 }) do
            local name = formats.weekdays[(first + row) % 7 + 1]
            Theme.text(bb, S(PAD), y + S(base(grid + row * 16, 11.5, 13)), name, f.cal, p.muted)
        end
        local radius = math.max(1, S(3))
        for _, cell in ipairs(cells) do
            Theme.roundRect(bb, S(PAD + 38 + cell.w * 19), y + S(grid + cell.d * 16), S(15), S(13), p["heat" .. cell.level], radius)
        end
        -- Less ▢▢▢▢▢ More, at the right.
        local ly = grid + 7 * 13 + 6 * 3 + 8
        local more = I18n.t("stats.more")
        local x = S(PAD + CW) - Theme.textWidth(more, f.tinier)
        Theme.text(bb, x, y + S(base(ly, 12.5, 13)), more, f.tinier, p.muted)
        x = x - S(4)
        for level = 4, 0, -1 do
            x = x - S(13)
            Theme.roundRect(bb, x, y + S(ly), S(13), S(13), p["heat" .. level], radius)
            x = x - S(4)
        end
        local less = I18n.t("stats.less")
        Theme.text(bb, x - Theme.textWidth(less, f.tinier), y + S(base(ly, 12.5, 13)), less, f.tinier, p.muted)
    end)

    -- The hours of the day and the days of the week, once time is counted.
    local hours, weekdays = stats.time.hours, stats.time.weekdays
    local peak_hour = 0
    for hour = 0, 23 do
        if hours[hour] > hours[peak_hour] then
            peak_hour = hour
        end
    end
    local peak = hours[peak_hour]
    if peak <= 0 then
        return
    end
    self:h3(I18n.t("stats.hours"))
    self:add(70 + 1 + 5 + sans(12.5) + 4, function(bb, y)
        local p = Theme.palette()
        local col = (CW - 23 * 4) / 24
        local foot = y + S(70)
        for hour = 0, 23 do
            local value = hours[hour]
            local height = value > 0 and math.max(0.04, value / peak) * 70 or 0
            local x = PAD + hour * (col + 4)
            column(bb, S(x), foot, S(x + col) - S(x), S(height), hour == peak_hour and p.brass or p.soft, math.max(1, S(2)))
        end
        Theme.rect(bb, S(PAD), foot, S(CW), math.max(1, S(1)), p.line)
        -- The peak's hour over its column.
        local label = formats.hours[peak_hour + 1]
        local lw = Theme.textWidth(label, f.tiny_bold)
        local px = S(PAD + peak_hour * (col + 4) + col / 2) - math.floor(lw / 2)
        px = math.min(px, S(PAD + CW) - lw)
        Theme.text(bb, px, foot - S(70) - S(4), label, f.tiny_bold, p.brass_ink)
        for _, hour in ipairs({ 0, 6, 12, 18 }) do
            Theme.text(bb, S(PAD + hour / 24 * CW), foot + S(1 + base(5, 12.5)), formats.hours[hour + 1], f.tinier, p.muted)
        end
    end)
    self:h3(I18n.t("stats.weekdays"))
    local order = {}
    for d = 0, 6 do
        order[#order + 1] = (first + d) % 7
    end
    local peak_day = order[1]
    for _, day in ipairs(order) do
        if weekdays[day] > weekdays[peak_day] then
            peak_day = day
        end
    end
    local most = math.max(1, weekdays[peak_day])
    self:add(54 + 6 + sans(13), function(bb, y)
        local p = Theme.palette()
        local col = (CW - 6 * 10) / 7
        local foot = y + S(54)
        for i, day in ipairs(order) do
            local value = weekdays[day]
            local height = value > 0 and math.max(0.04, value / most) * 54 or 0
            local x = PAD + (i - 1) * (col + 10)
            column(bb, S(x), foot, S(x + col) - S(x), S(height), day == peak_day and p.brass or p.soft, math.max(1, S(3)))
            local name = formats.weekdays[day + 1]
            local face = day == peak_day and f.tiny_bold or f.tiny
            Theme.text(bb, S(x + col / 2) - math.floor(Theme.textWidth(name, face) / 2), foot + S(base(6, 13)), name, face,
                day == peak_day and p.ink or p.muted)
        end
    end)
end

function Stats:ratings()
    local ratings, f = self.stats.ratings, self.f
    self:rule()
    self:h2(I18n.t("stats.ratings"))
    local most = 1
    for i = 1, 5 do
        most = math.max(most, ratings.counts[i])
    end
    local left_h = 62.7 + 6 + 22 + 6 + sans(13.5)
    self:add(math.max(left_h, 6 + 5 * 26), function(bb, y)
        local p = Theme.palette()
        Theme.text(bb, S(PAD), y + S(base(0, 66, 62.7, "serif")), I18n.number(ratings.average, 1), f.big, p.ink)
        stars(bb, S(PAD - 2), y + S(62.7 + 6), S(22), S(3), ratings.average)
        Theme.text(bb, S(PAD), y + S(base(62.7 + 6 + 22 + 6, 13.5)), I18n.t("stats.rated", { count = ratings.count }), f.small, p.muted)
        local x = PAD + 190
        local track = CW - 190 - 38 - 30
        for i, value in ipairs({ 5, 4, 3, 2, 1 }) do
            local top = 6 + (i - 1) * 26
            local baseline = y + S(base(top, 14.5, 26))
            local nw = Theme.text(bb, S(x), baseline, tostring(value), f.row, p.ink)
            Theme.paintIcon(bb, "star", S(x) + nw + S(3), y + S(top + 6), S(14), p.hex.brass)
            local n = ratings.counts[value]
            bar(bb, S(x + 38), y + S(top + 8.5), math.floor(S(track) * n / most + 0.5), S(9), p.brass)
            local text = I18n.number(n)
            Theme.text(bb, S(PAD + CW) - Theme.textWidth(text, f.row), baseline, text, f.row, p.ink)
        end
    end)
    if #ratings.best > 0 then
        self:h3(I18n.t("stats.favourites"))
        local best = {}
        for i = 1, math.min(6, #ratings.best) do
            best[i] = ratings.best[i]
        end
        self:add(120, function(bb, y)
            for i, book in ipairs(best) do
                local x = S(PAD + (i - 1) * 96)
                coverBox(bb, book, x, y, S(80), S(120), S(3))
                self:hit(x, y, S(80), S(120), function()
                    self.onOpen(book)
                end)
            end
        end)
    end
end

function Stats:people()
    local stats, f = self.stats, self.f
    local authors = {}
    for i = 1, math.min(6, #stats.authors) do
        authors[i] = stats.authors[i]
    end
    if #authors > 0 then
        self:rule()
        self:h2(I18n.t("stats.authors"))
        for _, author in ipairs(authors) do
            local meta = I18n.t("stats.bookCount", { count = author.count })
            if author.read > 0 then
                meta = meta .. " · " .. I18n.t("stats.readCount", { count = author.read })
            end
            self:person(author, meta, function(bb, x, cy)
                local p = Theme.palette()
                local w, h = S(120), math.max(2, S(6))
                Theme.pill(bb, x, cy - math.floor(h / 2), w, h, p.faint)
                local done = math.floor(w * author.read / author.count + 0.5)
                if done > 0 then
                    Theme.pill(bb, x, cy - math.floor(h / 2), math.max(done, h), h, p.moss)
                end
            end)
        end
    end
    if #stats.series > 0 then
        self:rule()
        self:h2(I18n.t("stats.series"))
        local shown = self.all_series and #stats.series or math.min(6, #stats.series)
        for i = 1, shown do
            local entry = stats.series[i]
            self:person(entry, I18n.t("stats.ofRead", { read = entry.read, count = entry.count }), function(bb, x, cy)
                local p = Theme.palette()
                local n = #entry.books
                local gap = S(4)
                local h = math.max(2, S(8))
                local seg = (S(120) - gap * (n - 1)) / n
                for k, book in ipairs(entry.books) do
                    local sx = x + math.floor((k - 1) * (seg + gap) + 0.5)
                    local sw = math.floor(k * (seg + gap) - gap + 0.5) - math.floor((k - 1) * (seg + gap) + 0.5)
                    local r = book.reading
                    local done = StatsModel.finished(book) and not StatsModel.reread(book)
                    local radius = math.max(1, S(2))
                    Theme.roundRect(bb, sx, cy - math.floor(h / 2), sw, h, done and p.moss or p.faint, radius)
                    local part = (not done and r and r.lastReadAt) and (r.fraction or 0) or 0
                    if part > 0 then
                        Theme.rect(bb, sx, cy - math.floor(h / 2), math.floor(sw * part + 0.5), h, p.brass)
                    end
                end
            end, entry.read == entry.count, function()
                self.onSeries(entry.label)
            end)
        end
        if #stats.series > 6 then
            local text = self.all_series and I18n.t("stats.showFewer") or I18n.t("stats.showAll", { count = #stats.series })
            self:add(12 + sans(14) + 4, function(bb, y)
                local p = Theme.palette()
                local tw = Theme.text(bb, S(PAD), y + S(base(12, 14)), text, f.link, p.brass_ink)
                self:hit(S(PAD) - S(8), y, tw + S(16), S(12 + sans(14) + 4), function()
                    self.all_series = not self.all_series
                    self:layout()
                    self:refresh("ui")
                end)
            end)
        end
    end
end

--- A row of the authors or the series: the fan of covers, the name and its count, and a gauge at the right.
function Stats:person(entry, meta, gauge, done, action)
    local f = self.f
    self:add(90, function(bb, y)
        local p = Theme.palette()
        local top = y + S(9)
        local lefts = { 2, 13, 24 }
        local n = math.min(3, #entry.books)
        for i = n, 1, -1 do
            local cx, cy = S(PAD + lefts[i]), top + S(3)
            local w, h = S(44), S(66)
            if i < n or n > 1 then
                local edge = math.max(1, S(1))
                Theme.roundRect(bb, cx - edge, cy - edge, w + 2 * edge, h + 2 * edge, p.bg, S(3))
            end
            coverBox(bb, entry.books[i], cx, cy, w, h, S(3))
        end
        local tx = S(PAD + 90)
        local room = S(PAD + CW - 120 - 16) - tx
        local block = 21 * 1.1 + sans(13.5)
        local ttop = 9 + (72 - block) / 2
        local nw = Theme.text(bb, tx, y + S(base(ttop, 21, 21 * 1.1, "serif")), entry.label, f.person, p.ink, room - (done and S(22) or 0))
        if done then
            Theme.paintIcon(bb, "done", tx + nw + S(5), y + S(ttop + 4), S(16), p.hex.moss)
        end
        Theme.text(bb, tx, y + S(base(ttop + 21 * 1.1, 13.5)), meta, f.small, p.muted, room)
        gauge(bb, S(PAD + CW - 120), y + S(9 + 36))
        if action then
            self:hit(S(PAD), y, S(CW), S(90), action)
        end
    end)
end

--- Ranked bars: one per part, largest first, the count at the right.
function Stats:bars(rows)
    local f = self.f
    local most = 1
    for _, row in ipairs(rows) do
        most = math.max(most, row.count)
    end
    self:add(#rows * 34, function(bb, y)
        local p = Theme.palette()
        local track = CW - 190 - 40
        for i, row in ipairs(rows) do
            local top = (i - 1) * 34
            local baseline = y + S(base(top, 15.5, 34))
            Theme.text(bb, S(PAD), baseline, row.label, f.bars, p.ink, S(180))
            local w = math.floor(S(track) * math.max(0.02, row.count / most) + 0.5)
            bar(bb, S(PAD + 190), y + S(top + 11.5), w, S(11), p.brass)
            local text = I18n.number(row.count)
            Theme.text(bb, S(PAD + CW) - Theme.textWidth(text, f.bars), baseline, text, f.bars, p.ink)
        end
    end)
end

function Stats:collection()
    local stats = self.stats
    local Languages = require("foliore/languages")
    local lang = I18n.language()
    local languages = {}
    for _, row in ipairs(stats.languages) do
        languages[#languages + 1] = { key = row.key, label = Languages.name(row.label, lang), count = row.count }
    end
    if #languages > 6 then
        local other = 0
        for i = 6, #languages do
            other = other + languages[i].count
            languages[i] = nil
        end
        languages[6] = { key = "other", label = I18n.t("stats.other"), count = other }
    end
    if #languages > 0 then
        self:rule()
        self:h2(I18n.t("stats.languages"))
        self:bars(languages)
    end
    local tags = {}
    for i = 1, math.min(8, #stats.tags) do
        tags[i] = stats.tags[i]
    end
    if #tags > 0 then
        self:rule()
        self:h2(I18n.t("stats.genres"))
        self:bars(tags)
    end
    if #stats.published > 1 then
        self:timeline(stats.published)
    end
end

--- When the books came out: a row for each year with books, in their decades, a dot per book in its cover's colour.
function Stats:timeline(entries)
    local f = self.f
    local rows = StatsModel.decadeRows(entries)
    self:rule()
    self:h2(I18n.t("stats.published"))
    local per_row = math.floor((CW - 52 - 11) / 18)
    local height = 0
    for _, row in ipairs(rows) do
        height = height + (row.gap and 10 or 22)
    end
    self:add(height, function(bb, y)
        local p = Theme.palette()
        local axis = S(PAD + 52)
        local top = 0
        for _, row in ipairs(rows) do
            if row.gap then
                -- Where decades without books were left out: the line cut by two strokes, rising to the right.
                local t = math.max(1, S(1))
                local w = S(6)
                for _, at in ipairs({ 3.5, 7 }) do
                    local y0 = y + S(top + at + 1)
                    for dx = 0, w - 1 do
                        Theme.rect(bb, axis - math.floor(w / 2) + dx, y0 - math.floor(dx * 0.55), 1, t, p.muted)
                    end
                end
                top = top + 10
            else
                Theme.rect(bb, axis, y + S(top), math.max(1, S(1)), S(22), p.line)
                if row.sep then
                    -- Between two decades in a row: a notch by the line.
                    Theme.rect(bb, axis - S(6), y + S(top), S(6), math.max(1, S(1)), p.line)
                end
                if row.label then
                    local text = tostring(row.decade)
                    Theme.text(bb, S(PAD + 40) - Theme.textWidth(text, f.small), y + S(base(top, 13.5, 22)), text, f.small, p.muted)
                end
                local count = #row.entries
                local shown = count > per_row and per_row - 1 or count
                for k = 1, shown do
                    local book = row.entries[k].book
                    local cx = S(PAD + 52 + 1 + 10 + (k - 1) * 18 + 7)
                    local cy = y + S(top + 11)
                    Theme.circle(bb, cx, cy, S(7), tone(book))
                    self:hit(cx - S(9), y + S(top), S(18), S(22), function()
                        self.onOpen(book)
                    end)
                end
                if shown < count then
                    local text = "+" .. I18n.number(count - shown)
                    Theme.text(bb, S(PAD + 52 + 1 + 10 + shown * 18), y + S(base(top, 13, 22)), text, f.tiny, p.muted)
                end
                top = top + 22
            end
        end
    end)
end

-- ---- Painting ----

function Stats:paint(bb)
    local p = Theme.palette()
    local w, h = bb:getWidth(), bb:getHeight()
    local top = S(Chrome.HEADER) + 1
    local bottom = h - S(Chrome.BAR)
    self.scroll = { top = top, height = bottom - top, content = self.content }
    Theme.rect(bb, 0, top, w, bottom - top, p.bg)
    local view_top, view_bottom = self.offset, self.offset + (bottom - top)
    for _, block in ipairs(self.blocks) do
        local y0, y1 = S(block.y), S(block.y + block.h)
        if y1 >= view_top and y0 <= view_bottom then
            block.paint(bb, top + y0 - self.offset)
        end
    end

    -- The header: the page's name, over the rule.
    Theme.rect(bb, 0, 0, w, top, p.bg)
    Theme.text(bb, S(PAD), S(45), I18n.t("stats.title"), Theme.face(Theme.SERIF, 36, true), p.ink)
    Theme.rule(bb, S(Chrome.HEADER))

    local current = self.current_book
    Chrome.bottomBar(self, bb, {
        active = "account",
        book = current,
        label = I18n.t("nav.continue"),
        onLibrary = self.onLibrary,
        onBook = function()
            if current then
                self.onRead(current)
            end
        end,
        onAccount = self.onAccount,
    })
end

return Stats
