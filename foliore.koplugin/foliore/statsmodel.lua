--[[--
What the statistics count, from the library's list and the hours spent
reading (GET stats), as the web counts them (assets/js/stats-model.js):
authors, series, languages, genres, the years books came out, the books read
by year and month, the books abandoned, the days and hours read, the streaks
and the ratings. Times are in milliseconds, as the server gives them; days are
the Kindle's own (its clock and time zone).
]]
local StatsModel = {}

local HOUR_MS = 3600000
local DAY_MS = 86400000
-- From here on a book read this far is at its end (the server's Reading::FINISHED).
local FINISHED = 0.995

StatsModel.DAY_MS = DAY_MS

local function finished(book)
    return book.reading ~= nil and book.reading.finishedAt ~= nil
end

local function abandoned(book)
    return book.reading ~= nil and book.reading.abandonedAt ~= nil
end

local function reread(book)
    local r = book.reading
    return finished(book) and (r.lastReadAt or 0) > r.finishedAt and not ((r.fraction or 0) >= FINISHED)
end

local function beingRead(book)
    local r = book.reading
    return r ~= nil and r.lastReadAt ~= nil and not ((r.fraction or 0) >= FINISHED)
        and (not finished(book) or reread(book)) and not abandoned(book)
end

StatsModel.finished = finished
StatsModel.reread = reread

local function seconds(ms)
    return math.floor(ms / 1000)
end

--- The Kindle's day of a time, as "2026-12-04".
function StatsModel.dayKey(ms)
    return os.date("%Y-%m-%d", seconds(ms))
end
local dayKey = StatsModel.dayKey

--- Midnight of the day, n days later (n may be negative): the calendar's days, whatever the clock changes.
function StatsModel.shiftDay(ms, n)
    local t = os.date("*t", seconds(ms))
    t.hour, t.min, t.sec = 0, 0, 0
    t.day = t.day + n
    t.isdst = nil
    return os.time(t) * 1000
end
local shiftDay = StatsModel.shiftDay

--- The time of noon on a day "2026-12-04".
local function noonOf(key)
    local y, m, d = key:match("^(%d+)-(%d+)-(%d+)$")
    return os.time({ year = tonumber(y), month = tonumber(m), day = tonumber(d), hour = 12 }) * 1000
end

-- Letters with accents, as their plain letter, so names sort and meet as the web's do.
local PLAIN = {}
for plain, accented in pairs({
    a = "áàâãäåā", c = "çćč", e = "éèêëēė", i = "íìîïī", n = "ñń", o = "óòôõöøō", u = "úùûüū", y = "ýÿ",
}) do
    for char in accented:gmatch("[\192-\244][\128-\191]*") do
        PLAIN[char] = plain
    end
end

--- A name as it is compared: without accents or case, its spaces single.
function StatsModel.fold(text)
    text = tostring(text or ""):lower()
    text = text:gsub("\195([\128-\158])", function(second)
        return "\195" .. string.char(second:byte() + 32)
    end)
    text = text:gsub("[\195-\197][\128-\191]", function(char)
        return PLAIN[char] or char
    end)
    return (text:gsub("^%s+", ""):gsub("%s+$", ""):gsub("%s+", " "))
end
local fold = StatsModel.fold

local function trim(text)
    return (tostring(text or ""):gsub("^%s+", ""):gsub("%s+$", ""))
end

--- The year a book was published, or nil.
function StatsModel.publishedYear(book)
    local year = trim(book.publishedDate):match("^(%-?%d%d?%d?%d?)")
    return year and tonumber(year) or nil
end

--[[--
When the reading of a book read ended: the reader reached its end, or it was
marked read while being read here. A book marked read that was read
elsewhere or long ago has no such time (it counts as read, at no known date).
]]
function StatsModel.finishedOn(book)
    if not finished(book) or not ((book.reading.readOn or 0) > 0) then
        return nil
    end
    return book.reading.readOn
end
local finishedOn = StatsModel.finishedOn

--- When a book abandoned was left: the last time it was read (none for a book never opened).
function StatsModel.leftOn(book)
    if not abandoned(book) or not ((book.reading.lastReadAt or 0) > 0) then
        return nil
    end
    return book.reading.lastReadAt
end
local leftOn = StatsModel.leftOn

--- Groups by count, largest first, then by name.
local function ranked(groups)
    local list = {}
    for _, entry in pairs(groups) do
        list[#list + 1] = entry
    end
    table.sort(list, function(a, b)
        if a.count ~= b.count then
            return a.count > b.count
        end
        return (a.key or fold(a.label)) < (b.key or fold(b.label))
    end)
    return list
end

local function twelve()
    local months = {}
    for i = 1, 12 do
        months[i] = {}
    end
    return months
end

--[[--
Everything the page shows. time: GET stats' rows ({ epoch hour, book id,
seconds }); now: the current time in milliseconds.
]]
function StatsModel.compute(books, time, now)
    local list = books or {}
    time = time or {}
    now = now or os.time() * 1000
    local byId = {}
    for _, book in ipairs(list) do
        byId[book.id] = book
    end

    -- Authors, each book counting for each of its authors.
    local authors = {}
    for _, book in ipairs(list) do
        local seen = {}
        for _, name in ipairs(book.authors or {}) do
            local label = trim(name)
            local key = fold(label)
            if key ~= "" and not seen[key] then
                seen[key] = true
                local entry = authors[key] or { key = key, label = label, count = 0, read = 0, books = {} }
                entry.count = entry.count + 1
                if finished(book) then
                    entry.read = entry.read + 1
                end
                entry.books[#entry.books + 1] = book
                authors[key] = entry
            end
        end
    end

    -- Series, their books by volume.
    local series = {}
    for _, book in ipairs(list) do
        local label = trim(book.seriesName):gsub("%s+", " ")
        if label ~= "" then
            local key = fold(label)
            local entry = series[key] or { key = key, label = label, count = 0, read = 0, reading = 0, books = {} }
            entry.count = entry.count + 1
            if finished(book) and not reread(book) then
                entry.read = entry.read + 1
            elseif beingRead(book) then
                entry.reading = entry.reading + 1
            end
            entry.books[#entry.books + 1] = book
            series[key] = entry
        end
    end
    local function volume(book)
        return tonumber(book.seriesIndex) or math.huge
    end
    local seriesList = {}
    for _, entry in pairs(series) do
        table.sort(entry.books, function(a, b)
            if volume(a) ~= volume(b) then
                return volume(a) < volume(b)
            end
            return (a._order or 0) < (b._order or 0)
        end)
        seriesList[#seriesList + 1] = entry
    end
    -- Being read first, then finished, then not started; the most advanced first.
    local function order(entry)
        if entry.reading > 0 or (entry.read > 0 and entry.read < entry.count) then
            return 0
        end
        return entry.read == entry.count and 1 or 2
    end
    table.sort(seriesList, function(a, b)
        if order(a) ~= order(b) then
            return order(a) < order(b)
        end
        local ra, rb = a.read / a.count, b.read / b.count
        if ra ~= rb then
            return ra > rb
        end
        return a.key < b.key
    end)

    -- Languages and tags.
    local languages, tags = {}, {}
    for _, book in ipairs(list) do
        local code = trim(book.language)
        if code ~= "" then
            local key = code:lower()
            local entry = languages[key] or { key = key, label = code, count = 0 }
            entry.count = entry.count + 1
            languages[key] = entry
        end
        local seen = {}
        for _, tag in ipairs(book.tags or {}) do
            local label = trim(tag)
            local key = fold(label)
            if key ~= "" and not seen[key] then
                seen[key] = true
                local entry = tags[key] or { key = key, label = label, count = 0 }
                entry.count = entry.count + 1
                tags[key] = entry
            end
        end
    end

    -- Books read to their end, by year and month.
    local finishedCount, dated = 0, {}
    for _, book in ipairs(list) do
        if finished(book) then
            finishedCount = finishedCount + 1
            local at = finishedOn(book)
            if at then
                dated[#dated + 1] = { book = book, at = at }
            end
        end
    end
    table.sort(dated, function(a, b) return a.at < b.at end)
    local years = {}
    for _, entry in ipairs(dated) do
        local t = os.date("*t", seconds(entry.at))
        years[t.year] = years[t.year] or twelve()
        table.insert(years[t.year][t.month], entry)
    end

    -- Books abandoned, the last left first, and by the year and month they were left (when known).
    local abandonedBooks = {}
    for _, book in ipairs(list) do
        if abandoned(book) then
            abandonedBooks[#abandonedBooks + 1] = book
        end
    end
    table.sort(abandonedBooks, function(a, b)
        local la, lb = a.reading.lastReadAt or 0, b.reading.lastReadAt or 0
        if la ~= lb then
            return la > lb
        end
        return a.reading.abandonedAt > b.reading.abandonedAt
    end)
    local left = {}
    for _, book in ipairs(abandonedBooks) do
        local at = leftOn(book)
        if at then
            local t = os.date("*t", seconds(at))
            left[t.year] = left[t.year] or twelve()
            table.insert(left[t.year][t.month], { book = book, at = at })
        end
    end
    for _, months in pairs(left) do
        for _, month in ipairs(months) do
            table.sort(month, function(a, b) return a.at < b.at end)
        end
    end

    -- The hours read, by day, by hour of the day, by day of the week and by book.
    local days, hours, weekdays, perBook = {}, {}, {}, {}
    for i = 0, 23 do
        hours[i] = 0
    end
    for i = 0, 6 do
        weekdays[i] = 0
    end
    local total, lastWeek, yearSeconds = 0, 0, 0
    local lastWeekFrom = shiftDay(now, -6)
    local thisYear = os.date("*t", seconds(now)).year
    for _, row in ipairs(time) do
        local hour, bookId, secs = row[1], row[2], row[3]
        if type(hour) == "number" and type(secs) == "number" and secs > 0 then
            local at = hour * HOUR_MS
            local t = os.date("*t", seconds(at))
            local key = string.format("%04d-%02d-%02d", t.year, t.month, t.day)
            local day = days[key] or { seconds = 0, books = {} }
            day.seconds = day.seconds + secs
            day.books[bookId] = (day.books[bookId] or 0) + secs
            days[key] = day
            hours[t.hour] = hours[t.hour] + secs
            weekdays[t.wday - 1] = weekdays[t.wday - 1] + secs
            local counted = perBook[bookId] or { seconds = 0, first = at, last = at }
            counted.seconds = counted.seconds + secs
            counted.first = math.min(counted.first, at)
            counted.last = math.max(counted.last, at)
            perBook[bookId] = counted
            total = total + secs
            if at >= lastWeekFrom and at <= now then
                lastWeek = lastWeek + secs
            end
            if t.year == thisYear then
                yearSeconds = yearSeconds + secs
            end
        end
    end
    -- Days known to have had reading from before the time was counted: a book opened or read to its end.
    local readDays = {}
    for key in pairs(days) do
        readDays[key] = true
    end
    for _, book in ipairs(list) do
        if book.reading and (book.reading.lastReadAt or 0) > 0 then
            readDays[dayKey(book.reading.lastReadAt)] = true
        end
        local done = finishedOn(book)
        if done then
            readDays[dayKey(done)] = true
        end
    end
    local readCount = 0
    for _ in pairs(readDays) do
        readCount = readCount + 1
    end

    -- Streaks of days with reading: the current one may wait for today.
    local current = 0
    local cursor = readDays[dayKey(now)] and now or shiftDay(now, -1)
    while readDays[dayKey(cursor)] do
        current = current + 1
        cursor = shiftDay(cursor, -1)
    end
    local sorted = {}
    for key in pairs(readDays) do
        sorted[#sorted + 1] = key
    end
    table.sort(sorted)
    local longest, run, previous = 0, 0, nil
    for _, key in ipairs(sorted) do
        local at = noonOf(key)
        run = (previous and dayKey(shiftDay(previous, 1)) == key) and run + 1 or 1
        previous = at
        if run > longest then
            longest = run
        end
    end

    local rated, counts, sum = {}, { 0, 0, 0, 0, 0 }, 0
    for _, book in ipairs(list) do
        local r = book.rating
        if type(r) == "number" and r == math.floor(r) and r >= 1 and r <= 5 then
            rated[#rated + 1] = book
            counts[r] = counts[r] + 1
            sum = sum + r
        end
    end
    local best = {}
    for _, book in ipairs(rated) do
        if book.rating == 5 then
            best[#best + 1] = book
        end
    end

    local published = {}
    for _, book in ipairs(list) do
        local year = StatsModel.publishedYear(book)
        if year then
            published[#published + 1] = { book = book, year = year }
        end
    end
    table.sort(published, function(a, b)
        if a.year ~= b.year then
            return a.year < b.year
        end
        return (a.book._order or 0) < (b.book._order or 0)
    end)

    local reading = {}
    for _, book in ipairs(list) do
        if beingRead(book) then
            reading[#reading + 1] = book
        end
    end
    table.sort(reading, function(a, b) return a.reading.lastReadAt > b.reading.lastReadAt end)

    return {
        total = #list,
        finished = finishedCount,
        undated = finishedCount - #dated,
        reading = reading,
        abandoned = abandonedBooks,
        authors = ranked(authors),
        series = seriesList,
        languages = ranked(languages),
        tags = ranked(tags),
        published = published,
        years = years,
        left = left,
        time = {
            total = total,
            lastWeek = lastWeek,
            year = yearSeconds,
            days = days,
            readDays = readDays,
            readCount = readCount,
            hours = hours,
            weekdays = weekdays,
            perBook = perBook,
            current = current,
            longest = longest,
        },
        ratings = {
            count = #rated,
            average = #rated > 0 and sum / #rated or nil,
            counts = counts,
            best = best,
        },
        byId = byId,
        now = now,
    }
end

--[[--
The years of publication down the screen, as the web has them across a
computer's: a row for each year with books (year), with its books, oldest
first, in their decades (decade, named on its middle row: label); sep marks
the first row of a decade that follows the one before it, and a row with gap
set stands where decades without books were left out.
]]
function StatsModel.decadeRows(entries)
    local decades = {}
    for _, entry in ipairs(entries) do
        local start = math.floor(entry.year / 10) * 10
        local decade = decades[#decades]
        if not decade or decade.start ~= start then
            decade = { start = start, years = {} }
            decades[#decades + 1] = decade
        end
        local year = decade.years[#decade.years]
        if not year or year.year ~= entry.year then
            year = { year = entry.year, entries = {} }
            decade.years[#decade.years + 1] = year
        end
        year.entries[#year.entries + 1] = entry
    end
    local rows = {}
    for i, decade in ipairs(decades) do
        local gap = i > 1 and decade.start - decades[i - 1].start > 10
        if gap then
            rows[#rows + 1] = { gap = true, entries = {} }
        end
        local middle = math.floor((#decade.years - 1) / 2) + 1
        for k, year in ipairs(decade.years) do
            rows[#rows + 1] = {
                year = year.year,
                decade = decade.start,
                label = k == middle,
                sep = k == 1 and i > 1 and not gap,
                entries = year.entries,
            }
        end
    end
    return rows
end

return StatsModel
