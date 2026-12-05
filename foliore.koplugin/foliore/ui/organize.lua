--[[--
Organize, as on the web's upright tablet (mockup 03): the library's filters
(where the reading is, with a series or without), the series in stacks, its
order, the covers' size and what shows under them, kept on the Kindle as the
web keeps them in its browser. And the small window under the header's
button that chooses them: the library changes under it as the choices are
made; a tap outside, or on the button, closes it.

The filters and orders are the web's (assets/js/views/library.js).
]]
local Device = require("device")
local Geom = require("ui/geometry")
local GestureRange = require("ui/gesturerange")
local I18n = require("foliore/i18n")
local InputContainer = require("ui/widget/container/inputcontainer")
local Settings = require("foliore/settings")
local Theme = require("foliore/theme")
local UIManager = require("ui/uimanager")
local logger = require("logger")
local Screen = Device.screen

local S = Theme.S

local Organize = {}

local FINISHED = 0.995

Organize.READING = { "all", "unread", "reading", "read", "abandoned" }
Organize.SERIES = { "all", "with", "without" }
Organize.SORTS = { "importedNewest", "recentlyRead", "titleAsc", "titleDesc", "authorAsc", "authorDesc", "yearDesc",
    "yearAsc", "ratingDesc", "ratingAsc", "series" }
-- The covers' size: four, three or two books in a row.
Organize.SIZES = { "small", "medium", "large" }
Organize.COLUMNS = { small = 4, medium = 3, large = 2 }
Organize.SHOW = { "showTitle", "showAuthor", "showSeries", "showRating" }
Organize.DEFAULTS = {
    reading = "all", series = "all", stacks = false, sort = "importedNewest", size = "medium",
    showTitle = true, showAuthor = true, showSeries = true, showRating = false,
}

local KEY = "library"

local function has(list, value)
    for _, v in ipairs(list) do
        if v == value then
            return true
        end
    end
    return false
end

--- The options kept on the Kindle (the defaults for what was never chosen).
function Organize.options()
    local saved = Settings.get(KEY) or {}
    local function pick(name, allowed)
        return has(allowed, saved[name]) and saved[name] or Organize.DEFAULTS[name]
    end
    local function flag(name)
        if type(saved[name]) == "boolean" then
            return saved[name]
        end
        return Organize.DEFAULTS[name]
    end
    return {
        reading = pick("reading", Organize.READING),
        series = pick("series", Organize.SERIES),
        stacks = flag("stacks"),
        sort = pick("sort", Organize.SORTS),
        size = pick("size", Organize.SIZES),
        showTitle = flag("showTitle"),
        showAuthor = flag("showAuthor"),
        showSeries = flag("showSeries"),
        showRating = flag("showRating"),
    }
end

function Organize.save(options)
    Settings.set(KEY, options)
end

function Organize.isDefault(options)
    for name, value in pairs(Organize.DEFAULTS) do
        if options[name] ~= value then
            return false
        end
    end
    return true
end

-- The books: where the reading is, as the web's filters say it.

local function finished(book)
    return book.reading and book.reading.finishedAt and true or false
end

local function abandoned(book)
    return book.reading and book.reading.abandonedAt and true or false
end

local function reread(book)
    local r = book.reading
    return finished(book) and r.lastReadAt and r.lastReadAt > r.finishedAt and not (r.fraction and r.fraction >= FINISHED)
end

--- Opened and not at its end, or read and opened again since; not one abandoned.
local function beingRead(book)
    local r = book.reading
    return r and r.lastReadAt and not (r.fraction and r.fraction >= FINISHED)
        and (not finished(book) or reread(book)) and not abandoned(book) and true or false
end

function Organize.hasSeries(book)
    return type(book.seriesName) == "string" and book.seriesName:match("%S") ~= nil
end

--- A book read again is both being read and read, as its tile shows.
function Organize.matchesReading(book, reading)
    if reading == "read" then
        return finished(book)
    elseif reading == "reading" then
        return beingRead(book)
    elseif reading == "abandoned" then
        return abandoned(book)
    elseif reading == "unread" then
        return not finished(book) and not beingRead(book) and not abandoned(book)
    end
    return true
end

function Organize.matchesSeries(book, series)
    if series == "with" then
        return Organize.hasSeries(book)
    elseif series == "without" then
        return not Organize.hasSeries(book)
    end
    return true
end

-- The orders.

local PLAIN = {}
for plain, accented in pairs({
    a = "áàâãäåā", c = "çćč", e = "éèêëēė", i = "íìîïī", n = "ñń", o = "óòôõöøō", u = "úùûüū", y = "ýÿ",
}) do
    for char in accented:gmatch("[\192-\244][\128-\191]*") do
        PLAIN[char] = plain
    end
end

--- Text as it is compared: lower case, letters without their accents, numbers by their value ("2" before "10").
function Organize.fold(text)
    text = (text or ""):lower()
    text = text:gsub("\195([\128-\158])", function(second)
        return "\195" .. string.char(second:byte() + 32)
    end)
    text = text:gsub("[\195-\197][\128-\191]", function(char)
        return PLAIN[char] or char
    end)
    return text
end

local function sortKey(text)
    return (Organize.fold(text):gsub("^%s+", ""):gsub("%s+$", ""):gsub("%d+", function(digits)
        return string.format("%012d", tonumber(digits) or 0)
    end))
end

local function authorOf(book)
    if type(book.sortAuthor) == "string" and book.sortAuthor:match("%S") then
        return book.sortAuthor
    end
    for _, author in ipairs(book.authors or {}) do
        if author:match("%S") then
            return author
        end
    end
    return nil
end

local function yearOf(book)
    local year = tostring(book.publishedDate or ""):match("%d%d%d%d")
    return year and tonumber(year) or nil
end

local function index(book)
    return tonumber(book.seriesIndex)
end

--[[--
The books in an order of the web's; ties fall back to the title, and books
without the value sorted go last.
]]
function Organize.sort(books, sort)
    local keys = {}
    local function title(book)
        local key = keys[book]
        if not key then
            key = sortKey(book.title)
            keys[book] = key
        end
        return key
    end
    local function byTitle(a, b)
        return title(a) < title(b)
    end
    -- A book with the value before one without it; nil when both have it, or both lack it.
    local function missing(va, vb)
        if (va == nil) ~= (vb == nil) then
            return va ~= nil
        end
        return nil
    end
    local function newest(a, b)
        local ai, bi = a.importedAt or "", b.importedAt or ""
        if ai ~= bi then
            return ai > bi
        end
        return byTitle(a, b)
    end
    local compare
    if sort == "authorAsc" or sort == "authorDesc" then
        local authors = {}
        for _, book in ipairs(books) do
            local author = authorOf(book)
            authors[book] = author and sortKey(author) or nil
        end
        local asc = sort == "authorAsc"
        compare = function(a, b)
            local ka, kb = authors[a], authors[b]
            local m = missing(ka, kb)
            if m ~= nil then
                return m
            end
            if ka and ka ~= kb then
                return asc == (ka < kb)
            end
            return byTitle(a, b)
        end
    elseif sort == "yearDesc" or sort == "yearAsc" then
        local asc = sort == "yearAsc"
        compare = function(a, b)
            local ya, yb = yearOf(a), yearOf(b)
            local m = missing(ya, yb)
            if m ~= nil then
                return m
            end
            if ya and ya ~= yb then
                return asc == (ya < yb)
            end
            return byTitle(a, b)
        end
    elseif sort == "ratingDesc" or sort == "ratingAsc" then
        local asc = sort == "ratingAsc"
        compare = function(a, b)
            local ra, rb = tonumber(a.rating), tonumber(b.rating)
            local m = missing(ra, rb)
            if m ~= nil then
                return m
            end
            if ra and ra ~= rb then
                return asc == (ra < rb)
            end
            return byTitle(a, b)
        end
    elseif sort == "recentlyRead" then
        -- Books never opened keep the newest-first order below the ones read.
        compare = function(a, b)
            local la, lb = a.reading and tonumber(a.reading.lastReadAt), b.reading and tonumber(b.reading.lastReadAt)
            local m = missing(la, lb)
            if m ~= nil then
                return m
            end
            if la and la ~= lb then
                return la > lb
            end
            return newest(a, b)
        end
    elseif sort == "titleAsc" then
        compare = byTitle
    elseif sort == "titleDesc" then
        compare = function(a, b)
            return byTitle(b, a)
        end
    elseif sort == "series" then
        local names = {}
        for _, book in ipairs(books) do
            names[book] = Organize.hasSeries(book) and sortKey(book.seriesName) or nil
        end
        compare = function(a, b)
            local na, nb = names[a], names[b]
            local m = missing(na, nb)
            if m ~= nil then
                return m
            end
            if na and na ~= nb then
                return na < nb
            end
            local ia, ib = index(a) or math.huge, index(b) or math.huge
            if ia ~= ib then
                return ia < ib
            end
            return byTitle(a, b)
        end
    else
        compare = newest
    end
    local sorted = {}
    for i, book in ipairs(books) do
        sorted[i] = book
    end
    -- table.sort is not stable: the last tie, the place in the list, keeps it so.
    local place = {}
    for i, book in ipairs(sorted) do
        place[book] = i
    end
    table.sort(sorted, function(a, b)
        if a == b then
            return false
        end
        if compare(a, b) then
            return true
        end
        if compare(b, a) then
            return false
        end
        return place[a] < place[b]
    end)
    return sorted
end

--- A series' books in their order: by number, those without one last, then by title.
function Organize.byVolume(books)
    local sorted = Organize.sort(books, "titleAsc")
    local place = {}
    for i, book in ipairs(sorted) do
        place[book] = i
    end
    table.sort(sorted, function(a, b)
        local ia, ib = index(a), index(b)
        if (ia == nil) ~= (ib == nil) then
            return ia ~= nil
        end
        if ia and ia ~= ib then
            return ia < ib
        end
        return place[a] < place[b]
    end)
    return sorted
end

local function seriesKey(name)
    return (Organize.fold(name):gsub("^%s+", ""):gsub("%s+$", ""):gsub("%s+", " "))
end

--[[--
What the grid shows, in its order: books ({ book }) and, with the series in
stacks (not while searching: a search finds books), a stack for each series
of two books or more ({ series = { name, books } }), where its first book
would stand; in an order by title, where its name would. On a series' screen
(series: its name), its books in their order, with the reading filter only.
]]
function Organize.entries(books, options, searching, series)
    local entries = {}
    if series then
        local key = seriesKey(series)
        local own = {}
        for _, book in ipairs(books) do
            if Organize.hasSeries(book) and seriesKey(book.seriesName) == key
                and Organize.matchesReading(book, options.reading) then
                own[#own + 1] = book
            end
        end
        for _, book in ipairs(Organize.byVolume(own)) do
            entries[#entries + 1] = { book = book }
        end
        return entries
    end
    local shown = {}
    for _, book in ipairs(books) do
        if Organize.matchesSeries(book, options.series) and Organize.matchesReading(book, options.reading) then
            shown[#shown + 1] = book
        end
    end
    shown = Organize.sort(shown, options.sort)
    if not options.stacks or searching then
        for _, book in ipairs(shown) do
            entries[#entries + 1] = { book = book }
        end
        return entries
    end
    local groups = {}
    for _, book in ipairs(shown) do
        if Organize.hasSeries(book) then
            local key = seriesKey(book.seriesName)
            groups[key] = groups[key] or {}
            table.insert(groups[key], book)
        end
    end
    local placed = {}
    for _, book in ipairs(shown) do
        local key = Organize.hasSeries(book) and seriesKey(book.seriesName) or nil
        local group = key and groups[key]
        if not group or #group < 2 then
            entries[#entries + 1] = { book = book }
        elseif not placed[key] then
            placed[key] = true
            local ordered = Organize.byVolume(group)
            local name = ordered[1].seriesName:gsub("^%s+", ""):gsub("%s+$", "")
            entries[#entries + 1] = { series = { name = name, books = ordered } }
        end
    end
    if options.sort == "titleAsc" or options.sort == "titleDesc" then
        local keys, place = {}, {}
        for i, entry in ipairs(entries) do
            keys[entry] = sortKey(entry.book and entry.book.title or entry.series.name)
            place[entry] = i
        end
        local asc = options.sort == "titleAsc"
        table.sort(entries, function(a, b)
            if keys[a] ~= keys[b] then
                return asc == (keys[a] < keys[b])
            end
            return place[a] < place[b]
        end)
    end
    return entries
end

--- The filters on, by name, for the line over the grid ("Showing only: Reading, With series").
function Organize.filters(options, series)
    local names = {}
    if options.reading ~= "all" then
        names[#names + 1] = I18n.t("readingFilter." .. options.reading)
    end
    if not series and options.series ~= "all" then
        names[#names + 1] = I18n.t("seriesFilter." .. options.series)
    end
    return names
end

-- The window.

local Menu = InputContainer:extend{
    name = "foliore_organize",
}
Organize.Menu = Menu

local PAD, LEGEND, CHIP, GAP, GROUP, RESET = 16, 27, 36, 8, 9, 44

--[[--
The groups of choices, as the web's window has them: each a legend and its
chips; a chip { label, on, set (the options it makes) }; an item of chips
that keep to one row (an order and its reverse) is { chips = { … } }.
]]
function Menu:groups()
    local o = self.options
    local function choose(name, value)
        return function()
            local next = {}
            for k, v in pairs(o) do
                next[k] = v
            end
            next[name] = value
            return next
        end
    end
    local function one(name, values, key)
        local items = {}
        for _, value in ipairs(values) do
            items[#items + 1] = { label = I18n.t(key(value)), on = o[name] == value, set = choose(name, value) }
        end
        return items
    end
    local sorts = {}
    for i = 1, #Organize.SORTS, 2 do
        local pair = { chips = {} }
        for j = i, math.min(i + 1, #Organize.SORTS) do
            local value = Organize.SORTS[j]
            table.insert(pair.chips, { label = I18n.t("sort." .. value), on = o.sort == value, set = choose("sort", value) })
        end
        sorts[#sorts + 1] = pair
    end
    local shows = {}
    for _, name in ipairs(Organize.SHOW) do
        shows[#shows + 1] = { label = I18n.t("organize." .. name), on = o[name], set = choose(name, not o[name]) }
    end
    return {
        { legend = I18n.t("organize.reading"), items = one("reading", Organize.READING, function(v) return "readingFilter." .. v end) },
        { legend = I18n.t("organize.series"), items = one("series", Organize.SERIES, function(v) return "seriesFilter." .. v end),
            toggle = { label = I18n.t("organize.stacks"), on = o.stacks, set = choose("stacks", not o.stacks) } },
        { legend = I18n.t("organize.sort"), items = sorts },
        { legend = I18n.t("organize.coverSize"), items = one("size", Organize.SIZES, function(v) return "organize.size." .. v end) },
        { legend = I18n.t("organize.display"), items = shows },
    }
end

--[[--
Lays the chips of a group in rows width wide, as the web's do: each as wide as
its words at least, never on two lines; the rows as even in number as they can
be (three and two rather than four and one), each row filled, its chips as
even as their words let them be. Returns the rows: { { x, w, chip } … }.
]]
function Menu:flow(items, width, face)
    local gap = S(GAP)
    local pad = S(14)
    local function natural(chip)
        return Theme.textWidth(chip.label, face) + 2 * pad
    end
    -- Each item: its chips, its natural width and its weight (a pair, two).
    local list = {}
    for _, item in ipairs(items) do
        local chips = item.chips or { item }
        local w = 0
        for _, chip in ipairs(chips) do
            w = w + natural(chip)
        end
        list[#list + 1] = { chips = chips, natural = w + gap * (#chips - 1), weight = #chips }
    end
    local function rows(cap)
        local out, row, used, count = {}, {}, 0, 0
        for _, item in ipairs(list) do
            local need = (#row > 0 and gap or 0) + item.natural
            if #row > 0 and (used + need > width or count >= cap) then
                out[#out + 1] = row
                row, used, count = {}, 0, 0
                need = item.natural
            end
            row[#row + 1] = item
            used = used + need
            count = count + 1
        end
        if #row > 0 then
            out[#out + 1] = row
        end
        return out
    end
    local laid = rows(math.huge)
    if #laid > 1 and #list > #laid then
        local even = rows(math.ceil(#list / #laid))
        if #even == #laid then
            laid = even
        end
    end
    -- Within a row the room is shared by weight, an item narrower than its words keeping their width.
    local function share(entries, room)
        local fixed = {}
        while true do
            local weights, rest = 0, room
            for i, entry in ipairs(entries) do
                if fixed[i] then
                    rest = rest - fixed[i]
                else
                    weights = weights + entry.weight
                end
            end
            local grew = false
            for i, entry in ipairs(entries) do
                if not fixed[i] and math.floor(rest * entry.weight / weights) < entry.natural then
                    fixed[i] = entry.natural
                    grew = true
                end
            end
            if not grew then
                local widths = {}
                for i, entry in ipairs(entries) do
                    widths[i] = fixed[i] or math.floor(rest * entry.weight / weights)
                end
                return widths
            end
        end
    end
    local out = {}
    for _, row in ipairs(laid) do
        local widths = share(row, width - gap * (#row - 1))
        local placed, x = {}, 0
        for i, item in ipairs(row) do
            local inner = {}
            for _, chip in ipairs(item.chips) do
                inner[#inner + 1] = { natural = natural(chip), weight = 1, chip = chip }
            end
            local chip_widths = share(inner, widths[i] - gap * (#inner - 1))
            for j, entry in ipairs(inner) do
                placed[#placed + 1] = { x = x, w = chip_widths[j], chip = entry.chip }
                x = x + chip_widths[j] + gap
            end
        end
        -- The last chip ends at the row's end, whatever the rounding left.
        local last = placed[#placed]
        last.w = width - last.x
        out[#out + 1] = placed
    end
    return out
end

--[[--
Menu:new{ anchor (the button's place), options, onChange(options), onClose }.
]]
function Menu:init()
    local sw, sh = Screen:getWidth(), Screen:getHeight()
    self.dimen = Geom:new{ x = 0, y = 0, w = sw, h = sh }
    self:place()
    if Device:isTouchDevice() then
        self.ges_events = {
            TapOrganize = { GestureRange:new{ ges = "tap", range = self.dimen } },
            HoldOrganize = { GestureRange:new{ ges = "hold", range = self.dimen } },
            SwipeOrganize = { GestureRange:new{ ges = "swipe", range = self.dimen } },
        }
    end
end

--- Where the window and its chips are, for the options now.
function Menu:place()
    local sw = Screen:getWidth()
    local box_w = math.min(S(480), sw - S(24))
    local x = sw - S(24) - box_w
    -- Under the header, as far from its line as the bottom bar's words are from theirs.
    local y = S(64) + S(12)
    local face = Theme.face(Theme.SANS, 14.5)
    local inner = box_w - 2 * S(PAD)
    local layout, cy = {}, y + S(PAD) - S(4)
    for _, group in ipairs(self:groups()) do
        local entry = { legend = group.legend, legend_y = cy, rows = {} }
        cy = cy + S(LEGEND)
        for i, row in ipairs(self:flow(group.items, inner, face)) do
            if i > 1 then
                cy = cy + S(GAP)
            end
            entry.rows[#entry.rows + 1] = { y = cy, chips = row }
            cy = cy + S(CHIP)
        end
        if group.toggle then
            cy = cy + S(GAP)
            entry.rows[#entry.rows + 1] = { y = cy, chips = { { x = 0, w = inner, chip = group.toggle } } }
            cy = cy + S(CHIP)
        end
        layout[#layout + 1] = entry
        cy = cy + S(GROUP)
    end
    cy = cy + S(PAD) - S(GROUP)
    self.reset_y = nil
    if not Organize.isDefault(self.options) then
        self.reset_y = cy
        cy = cy + S(RESET)
    end
    self.layout = layout
    self.box = Geom:new{ x = x, y = y, w = box_w, h = cy - y }
end

function Menu:paintTo(bb)
    local ok, err = xpcall(self.paint, debug.traceback, self, bb)
    if not ok then
        logger.err("Foliore: painting Organize failed:", err)
    end
end

local function chip(bb, p, x, y, w, h, label, on, face, bold)
    if on then
        Theme.roundRect(bb, x, y, w, h, p.on_bg, S(6))
        Theme.border(bb, x, y, w, h, math.max(1, S(1.5)), p.on_border, S(6))
    else
        Theme.roundRect(bb, x, y, w, h, p.bg, S(6))
        Theme.border(bb, x, y, w, h, math.max(1, S(1)), p.field, S(6))
    end
    local f = on and bold or face
    local tw = math.min(Theme.textWidth(label, f), w - S(8))
    Theme.text(bb, x + math.floor((w - tw) / 2), y + math.floor(h / 2) + S(5), label, f, on and p.on_ink or p.ink, w - S(8))
end

function Menu:paint(bb)
    local p = Theme.palette()
    local box = self.box
    Theme.roundRect(bb, box.x, box.y, box.w, box.h, p.bg, S(10))
    Theme.border(bb, box.x, box.y, box.w, box.h, math.max(1, S(1.5)), p.ink, S(10))
    local legend_face = Theme.face(Theme.SANS, 13.5)
    local face = Theme.face(Theme.SANS, 14.5)
    local bold = Theme.face(Theme.SANS_BOLD, 14.5)
    local left = box.x + S(PAD)
    self.targets = {}
    for _, group in ipairs(self.layout) do
        Theme.text(bb, left, group.legend_y + S(21), group.legend, legend_face, p.muted)
        for _, row in ipairs(group.rows) do
            for _, c in ipairs(row.chips) do
                chip(bb, p, left + c.x, row.y, c.w, S(CHIP), c.chip.label, c.chip.on, face, bold)
                self.targets[#self.targets + 1] = { x = left + c.x, y = row.y, w = c.w, h = S(CHIP), chip = c.chip }
            end
        end
    end
    if self.reset_y then
        local line = math.max(1, S(1))
        Theme.rect(bb, box.x + line, self.reset_y, box.w - 2 * line, line, p.line)
        Theme.text(bb, left, self.reset_y + S(29), I18n.t("organize.reset"), Theme.face(Theme.SANS_BOLD, 15), p.brass_ink)
    end
end

function Menu:onTapOrganize(_, ges)
    local pos = ges.pos
    if not pos:intersectWith(self.box) then
        self:close()
        return true
    end
    if self.reset_y and pos.y >= self.reset_y then
        local defaults = {}
        for k, v in pairs(Organize.DEFAULTS) do
            defaults[k] = v
        end
        self:change(defaults)
        return true
    end
    for _, t in ipairs(self.targets or {}) do
        if pos.x >= t.x and pos.x < t.x + t.w and pos.y >= t.y - S(GAP) / 2 and pos.y < t.y + t.h + S(GAP) / 2 then
            self:change(t.chip.set())
            break
        end
    end
    return true
end

function Menu:onHoldOrganize()
    return true
end

function Menu:onSwipeOrganize(_, ges)
    if not ges.pos:intersectWith(self.box) then
        self:close()
    end
    return true
end

--- Keeps the options, shows them in the library under it, and in the window (which may grow or shrink).
function Menu:change(options)
    local before = self.box
    self.options = options
    Organize.save(options)
    self:place()
    if self.onChange then
        self.onChange(options)
    end
    local box = self.box
    local region = Geom:new{ x = math.min(before.x, box.x), y = math.min(before.y, box.y), w = math.max(before.w, box.w),
        h = math.max(before.y + before.h, box.y + box.h) - math.min(before.y, box.y) }
    UIManager:setDirty(self, "ui", region)
end

function Menu:show()
    UIManager:show(self, "ui", self.box)
    return self
end

function Menu:close()
    if self.closed then
        return
    end
    self.closed = true
    UIManager:close(self, "ui", self.box)
    if self.onClose then
        self.onClose()
    end
end

return Organize
