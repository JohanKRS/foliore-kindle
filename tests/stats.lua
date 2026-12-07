-- luajit tests/stats.lua: the years of publication down the screen (statsmodel.lua), as the web's decadeRows.
package.path = "foliore.koplugin/?.lua;" .. package.path
local StatsModel = require("foliore/statsmodel")
local failed = 0

local function check(label, got, want)
    if got ~= want then
        failed = failed + 1
        print("FAIL " .. label .. "\n  got:  " .. got .. "\n  want: " .. want)
    else
        print("ok   " .. label)
    end
end

local function entries(years)
    local list = {}
    for i, year in ipairs(years) do
        list[i] = { year = year, book = { id = tostring(i) } }
    end
    return list
end

-- The rows as text: pick(row) for each (nil leaves it out), "gap" for a break unless gaps is false.
local function show(rows, pick, gaps)
    local out = {}
    for _, row in ipairs(rows) do
        local text
        if row.gap then
            text = gaps ~= false and "gap" or nil
        else
            text = pick(row)
        end
        if text then
            out[#out + 1] = tostring(text)
        end
    end
    return table.concat(out, " ")
end

local rows = StatsModel.decadeRows(entries({ 1864, 1935, 1939, 1953, 1953, 1958, 1961, 1962, 1967, 2026 }))
check("a row for each year with books, a break for the decades without", show(rows, function(row)
    return row.year
end), "1864 gap 1935 1939 gap 1953 1958 1961 1962 1967 gap 2026")
check("each decade named on its middle row", show(rows, function(row)
    return row.label and (row.decade .. ":" .. row.year) or nil
end, false), "1860:1864 1930:1935 1950:1953 1960:1962 2020:2026")
check("a notch between two decades in a row", show(rows, function(row)
    return row.sep and row.year or nil
end, false), "1961")
check("the books of a year in its row", show(rows, function(row)
    return #row.entries
end), "1 gap 1 1 gap 2 1 1 1 1 gap 1")
check("from antiquity", show(StatsModel.decadeRows(entries({ -750, 1605, 2020 })), function(row)
    return row.decade
end), "-750 gap 1600 gap 2020")

-- Series: the largest share read first, then the most books read, then one being read.
local read = { fraction = 1, lastReadAt = 1000, finishedAt = 1000 }
local open = { fraction = 0.3, lastReadAt = 2000 }
local shelf = {}
local function add(series, states)
    for i = 1, #states do
        local reading = states[i]
        shelf[#shelf + 1] = { id = series .. i, title = series .. i, authors = {}, seriesName = series, seriesIndex = i,
            reading = reading ~= false and reading or nil }
    end
end
add("Half of four", { read, read, false, false })
add("All of two", { read, read })
add("All of three", { read, read, read })
add("Half of two", { read, false })
add("Two of three", { read, read, open })
add("Begun", { open, false })
add("Untouched", { false, false })
add("Also untouched", { false })
local order = {}
for i, entry in ipairs(StatsModel.compute(shelf, {}, 3000).series) do
    order[i] = entry.label
end
check("the most complete series first", table.concat(order, ", "),
    "All of three, All of two, Two of three, Half of four, Half of two, Begun, Also untouched, Untouched")

if failed > 0 then
    os.exit(1)
end
