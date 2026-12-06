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
local Refresh = require("foliore/ui/refresh")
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

--[[--
What a book's page offers, as the web's: "continue" for a book opened and
not at its end (read again since it was read, or abandoned after it was
opened), "again" for one read to its end and not opened since (it opens at
its start), "start" for one not opened yet.
]]
function Organize.readAction(book)
    local r = book.reading
    local resumable = r and r.fraction ~= nil
        and (abandoned(book) and (r.lastReadAt or 0) > 0 or not abandoned(book) and (not finished(book) or reread(book)))
    if resumable then
        return "continue"
    end
    return finished(book) and not abandoned(book) and "again" or "start"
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
    local sorted = {}
    local place = {}
    for i, book in ipairs(books) do
        sorted[i] = book
        place[book] = i
    end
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
        local ta, tb = title(a), title(b)
        if ta ~= tb then
            return ta < tb
        end
        return place[a] < place[b]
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
        for _, book in ipairs(sorted) do
            local author = authorOf(book)
            authors[book] = author and sortKey(author) or nil
        end
        local asc = sort == "authorAsc"
        compare = function(a, b)
            local ka, kb = authors[a], authors[b]
            if (ka == nil) ~= (kb == nil) then
                return ka ~= nil
            end
            if ka and ka ~= kb then
                return asc == (ka < kb)
            end
            return byTitle(a, b)
        end
    elseif sort == "yearDesc" or sort == "yearAsc" then
        local years = {}
        for _, book in ipairs(sorted) do
            years[book] = yearOf(book)
        end
        local asc = sort == "yearAsc"
        compare = function(a, b)
            local ya, yb = years[a], years[b]
            if (ya == nil) ~= (yb == nil) then
                return ya ~= nil
            end
            if ya and ya ~= yb then
                return asc == (ya < yb)
            end
            return byTitle(a, b)
        end
    elseif sort == "ratingDesc" or sort == "ratingAsc" then
        local ratings = {}
        for _, book in ipairs(sorted) do
            ratings[book] = tonumber(book.rating)
        end
        local asc = sort == "ratingAsc"
        compare = function(a, b)
            local ra, rb = ratings[a], ratings[b]
            if (ra == nil) ~= (rb == nil) then
                return ra ~= nil
            end
            if ra and ra ~= rb then
                return asc == (ra < rb)
            end
            return byTitle(a, b)
        end
    elseif sort == "recentlyRead" then
        -- Books never opened keep the newest-first order below the ones read.
        local reads = {}
        for _, book in ipairs(sorted) do
            reads[book] = book.reading and tonumber(book.reading.lastReadAt) or nil
        end
        compare = function(a, b)
            local la, lb = reads[a], reads[b]
            if (la == nil) ~= (lb == nil) then
                return la ~= nil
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
            local ta, tb = title(a), title(b)
            if ta ~= tb then
                return ta > tb
            end
            return place[a] < place[b]
        end
    elseif sort == "series" then
        local names, indices = {}, {}
        for _, book in ipairs(sorted) do
            names[book] = Organize.hasSeries(book) and sortKey(book.seriesName) or nil
            indices[book] = index(book) or math.huge
        end
        compare = function(a, b)
            local na, nb = names[a], names[b]
            if (na == nil) ~= (nb == nil) then
                return na ~= nil
            end
            if na and na ~= nb then
                return na < nb
            end
            local ia, ib = indices[a], indices[b]
            if ia ~= ib then
                return ia < ib
            end
            return byTitle(a, b)
        end
    else
        compare = newest
    end
    table.sort(sorted, compare)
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

local PAD, ROW, HEAD, PICK, RESET = 18, 50, 52, 41, 50

--[[--
The window's sections, as the web's window has them, one line each: its name
and what is chosen. A tap opens the section's choices in the window, and
choosing one comes back to the lines (what shows under the covers, being
several at once, stays open). The stacks are a switch on their own line.
A section: { label, value (the choice, in words), choices = { { label, on, set } }, many },
or { label, toggle = { on, set } }; set gives the options it makes.
]]
function Menu:sections()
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
    local sections = {}
    local function one(label, name, values, key)
        local choices, value = {}, nil
        for _, v in ipairs(values) do
            local text = I18n.t(key .. v)
            choices[#choices + 1] = { label = text, on = o[name] == v, set = choose(name, v) }
            if o[name] == v then
                value = text
            end
        end
        sections[#sections + 1] = { label = I18n.t(label), value = value, choices = choices }
    end
    one("organize.reading", "reading", Organize.READING, "readingFilter.")
    one("organize.series", "series", Organize.SERIES, "seriesFilter.")
    sections[#sections + 1] = { label = I18n.t("organize.stacks"), toggle = { on = o.stacks, set = choose("stacks", not o.stacks) } }
    one("organize.sort", "sort", Organize.SORTS, "sort.")
    one("organize.coverSize", "size", Organize.SIZES, "organize.size.")
    local shows, names = {}, {}
    for _, name in ipairs(Organize.SHOW) do
        local text = I18n.t("organize." .. name)
        shows[#shows + 1] = { label = text, on = o[name], set = choose(name, not o[name]) }
        if o[name] then
            names[#names + 1] = text
        end
    end
    sections[#sections + 1] = { label = I18n.t("organize.display"), value = #names > 0 and table.concat(names, ", ") or "–",
        choices = shows, many = true }
    return sections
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

--- Where the window is, for the options now and the section open (self.open), if one is.
function Menu:place()
    local sw = Screen:getWidth()
    local box_w = math.min(S(460), sw - S(24))
    local x = sw - S(24) - box_w
    -- Under the header, as far from its line as the bottom bar's words are from theirs.
    local y = S(64) + S(12)
    self.list = self:sections()
    local h
    if self.open then
        h = S(HEAD) + #self.list[self.open].choices * S(PICK) + S(4)
    else
        h = #self.list * S(ROW) + S(2)
        self.reset = not Organize.isDefault(self.options)
        if self.reset then
            h = h + S(RESET)
        end
    end
    self.box = Geom:new{ x = x, y = y, w = box_w, h = h }
end

function Menu:paintTo(bb)
    local ok, err = xpcall(self.paint, debug.traceback, self, bb)
    if not ok then
        logger.err("Foliore: painting Organize failed:", err)
    end
end

function Menu:paint(bb)
    local p = Theme.palette()
    local box = self.box
    Theme.roundRect(bb, box.x, box.y, box.w, box.h, p.bg, S(10))
    Theme.border(bb, box.x, box.y, box.w, box.h, math.max(1, S(1.5)), p.ink, S(10))
    local left, right = box.x + S(PAD), box.x + box.w - S(PAD)
    local width = right - left
    local line = math.max(1, S(1))
    local name_face = Theme.face(Theme.SERIF_BOLD, 20)
    self.targets = {}
    if self.open then
        -- The section's choices, under its name and the way back.
        local section = self.list[self.open]
        local y = box.y
        local back = S(26)
        Theme.paintIcon(bb, "chevron-left", left - S(6), y + math.floor((S(HEAD) - back) / 2), back, p.hex.ink)
        Theme.text(bb, left + S(22), y + S(34), section.label, Theme.face(Theme.SERIF_BOLD, 22), p.ink, width - S(22))
        Theme.rect(bb, left, y + S(HEAD) - line, width, line, p.line)
        self.targets[#self.targets + 1] = { y = y, h = S(HEAD), back = true }
        local face, bold = Theme.face(Theme.SANS, 15), Theme.face(Theme.SANS_BOLD, 15)
        local check = S(20)
        local cy = y + S(HEAD)
        for i, choice in ipairs(section.choices) do
            if i > 1 then
                Theme.rect(bb, left, cy, width, line, p.line)
            end
            Theme.text(bb, left, cy + S(26), choice.label, choice.on and bold or face, choice.on and p.brass_ink or p.ink,
                width - check - S(10))
            if choice.on then
                Theme.paintIcon(bb, "check", right - check, cy + math.floor((S(PICK) - check) / 2), check, p.hex.brass)
            end
            self.targets[#self.targets + 1] = { y = cy, h = S(PICK), choice = choice, many = section.many }
            cy = cy + S(PICK)
        end
        return
    end
    -- One line a section: its name, and what is chosen beside it (or the stacks' switch).
    local value_face = Theme.face(Theme.SANS_BOLD, 15)
    local chevron = S(22)
    local cy = box.y
    for i, section in ipairs(self.list) do
        if i > 1 then
            Theme.rect(bb, left, cy, width, line, p.line)
        end
        local name_w = math.min(Theme.textWidth(section.label, name_face), width - S(60))
        Theme.text(bb, left, cy + S(32), section.label, name_face, p.ink, width - S(60))
        if section.toggle then
            Theme.switch(bb, right, cy + math.floor(S(ROW) / 2), section.toggle.on)
            self.targets[#self.targets + 1] = { y = cy, h = S(ROW), toggle = section.toggle }
        else
            Theme.paintIcon(bb, "chevron-right", right - chevron + S(5), cy + math.floor((S(ROW) - chevron) / 2), chevron, p.hex.muted)
            local room = width - name_w - S(16) - chevron
            local value = Theme.fit(section.value or "", value_face, room)
            local vw = Theme.textWidth(value, value_face)
            Theme.text(bb, right - chevron - vw, cy + S(31), value, value_face, p.brass_ink)
            self.targets[#self.targets + 1] = { y = cy, h = S(ROW), open = i }
        end
        cy = cy + S(ROW)
    end
    self.reset_y = nil
    if self.reset then
        cy = cy + S(2)
        self.reset_y = cy
        Theme.rect(bb, box.x + line, cy, box.w - 2 * line, line, p.line)
        Theme.text(bb, left, cy + S(33), I18n.t("organize.reset"), name_face, p.brass_ink)
    end
end

function Menu:onTapOrganize(_, ges)
    local pos = ges.pos
    if not pos:intersectWith(self.box) then
        self:close()
        return true
    end
    if self.reset_y and not self.open and pos.y >= self.reset_y then
        local defaults = {}
        for k, v in pairs(Organize.DEFAULTS) do
            defaults[k] = v
        end
        self:change(defaults)
        return true
    end
    for _, t in ipairs(self.targets or {}) do
        if pos.y >= t.y and pos.y < t.y + t.h then
            if t.back then
                self:turn(nil)
            elseif t.open then
                self:turn(t.open)
            elseif t.toggle then
                self:change(t.toggle.set())
            elseif t.choice then
                -- One choice comes back to the lines; of several, the section stays open.
                self:change(t.choice.set(), t.many and self.open or nil)
            end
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

--- Repaints where the window was and is now (it grows and shrinks).
function Menu:repaint(before)
    local box = self.box
    local region = Geom:new{ x = math.min(before.x, box.x), y = math.min(before.y, box.y), w = math.max(before.w, box.w),
        h = math.max(before.y + before.h, box.y + box.h) - math.min(before.y, box.y) }
    UIManager:setDirty(box.h < before.h and "all" or self, "ui", region)
end

--- Opens a section's choices (i), or comes back to the lines (nil).
function Menu:turn(i)
    local before = self.box
    self.open = i
    self:place()
    self:repaint(before)
end

--- Keeps the options and shows them in the library under it, and in the window, open on the section given.
function Menu:change(options, open)
    local before = self.box
    self.options = options
    self.open = open
    Organize.save(options)
    self:place()
    if self.onChange then
        self.onChange(options)
    end
    self:repaint(before)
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
    UIManager:close(self, Refresh.WINDOW, self.box)
    if self.onClose then
        self.onClose()
    end
end

return Organize
