-- luajit tests/organize.lua: the library's filters, orders and stacks (ui/organize.lua), as the web's.
package.path = "foliore.koplugin/?.lua;" .. package.path
package.loaded["device"] = { screen = {}, isTouchDevice = function() return false end }
package.loaded["ui/geometry"] = {}
package.loaded["ui/gesturerange"] = {}
package.loaded["ui/widget/container/inputcontainer"] = { extend = function(_, o) return o end }
package.loaded["ui/uimanager"] = {}
package.loaded["logger"] = { warn = print, err = print }
package.loaded["foliore/settings"] = { get = function() return nil end, set = function() end }
package.loaded["foliore/theme"] = { S = function(x) return x end }
package.loaded["foliore/i18n"] = { t = function(key) return key end }
local Organize = require("foliore/ui/organize")
local failed = 0

local function titles(entries)
    local out = {}
    for i, entry in ipairs(entries) do
        if entry.book then
            out[i] = entry.book.title
        else
            local names = {}
            for j, book in ipairs(entry.series.books) do
                names[j] = book.title
            end
            out[i] = "[" .. entry.series.name .. ": " .. table.concat(names, ", ") .. "]"
        end
    end
    return table.concat(out, " | ")
end

local function check(label, got, want)
    if got ~= want then
        failed = failed + 1
        print("FAIL " .. label .. "\n  got:  " .. got .. "\n  want: " .. want)
    else
        print("ok   " .. label)
    end
end

local H = 3600000
local books = {
    { id = "1", title = "Book 10", importedAt = "2026-01-05", publishedDate = "1899-01-01", rating = 4, sortAuthor = "Machado",
        reading = { lastReadAt = 5 * H, fraction = 0.3 } },
    { id = "2", title = "Book 2", importedAt = "2026-01-04", publishedDate = "1865", authors = { "Alencar" },
        reading = { lastReadAt = 3 * H, finishedAt = 2 * H, fraction = 1 } },
    { id = "3", title = "Ávila", importedAt = "2026-01-03", seriesName = "Saga", seriesIndex = 2, authors = { "Zola" } },
    { id = "4", title = "Zebra", importedAt = "2026-01-02", seriesName = " saga ", seriesIndex = 1, rating = 5,
        reading = { lastReadAt = 1 * H, abandonedAt = 2 * H, fraction = 0.1 } },
    { id = "5", title = "Mid", importedAt = "2026-01-01", publishedDate = "c. 1920",
        reading = { lastReadAt = 6 * H, finishedAt = 4 * H, fraction = 0.5 } },
}

local function options(changes)
    local o = {}
    for k, v in pairs(Organize.DEFAULTS) do
        o[k] = v
    end
    for k, v in pairs(changes or {}) do
        o[k] = v
    end
    return o
end

local function shown(changes, searching, series)
    return titles(Organize.entries(books, options(changes), searching, series))
end

check("newest first", shown(), "Book 10 | Book 2 | Ávila | Zebra | Mid")
check("titles, numbers by value, accents as plain letters", shown({ sort = "titleAsc" }), "Ávila | Book 2 | Book 10 | Mid | Zebra")
check("titles backwards", shown({ sort = "titleDesc" }), "Zebra | Mid | Book 10 | Book 2 | Ávila")
check("authors, those without last", shown({ sort = "authorAsc" }), "Book 2 | Book 10 | Ávila | Mid | Zebra")
check("authors backwards, those without still last", shown({ sort = "authorDesc" }), "Ávila | Book 10 | Book 2 | Mid | Zebra")
check("newest year, books without one last", shown({ sort = "yearDesc" }), "Mid | Book 10 | Book 2 | Ávila | Zebra")
check("oldest year", shown({ sort = "yearAsc" }), "Book 2 | Book 10 | Mid | Ávila | Zebra")
check("highest rating, unrated last", shown({ sort = "ratingDesc" }), "Zebra | Book 10 | Ávila | Book 2 | Mid")
check("lowest rating, unrated still last", shown({ sort = "ratingAsc" }), "Book 10 | Zebra | Ávila | Book 2 | Mid")
check("read lately, never opened last", shown({ sort = "recentlyRead" }), "Mid | Book 10 | Book 2 | Zebra | Ávila")
check("series, by number, then the rest by title", shown({ sort = "series" }), "Zebra | Ávila | Book 2 | Book 10 | Mid")
check("being read: opened and not at its end, or read again", shown({ reading = "reading" }), "Book 10 | Mid")
check("read: marked read, read again too", shown({ reading = "read" }), "Book 2 | Mid")
check("abandoned", shown({ reading = "abandoned" }), "Zebra")
check("not read", shown({ reading = "unread" }), "Ávila")
check("with a series", shown({ series = "with" }), "Ávila | Zebra")
check("without one", shown({ series = "without" }), "Book 10 | Book 2 | Mid")
check("a series in a stack where its first book is, its books by number", shown({ stacks = true }),
    "Book 10 | Book 2 | [saga: Zebra, Ávila] | Mid")
check("a stack among titles by its name", shown({ stacks = true, sort = "titleAsc" }),
    "Book 2 | Book 10 | Mid | [saga: Zebra, Ávila]")
check("no stacks while searching", shown({ stacks = true }, true), "Book 10 | Book 2 | Ávila | Zebra | Mid")
check("a series of one book is no stack", shown({ stacks = true, reading = "unread" }), "Ávila")
check("a series' screen: its books by number", shown({}, false, "SAGA"), "Zebra | Ávila")
check("a series' screen keeps the reading filter only", shown({ series = "without", reading = "unread" }, false, "Saga"), "Ávila")

-- The series' stack is named as its first book writes it, trimmed.
local stack = Organize.entries(books, options({ stacks = true }))[3]
check("the stack's name", stack.series and stack.series.name or "-", "saga")

local d = options()
check("the defaults are the defaults", tostring(Organize.isDefault(d)), "true")
d.size = "large"
check("a change is not", tostring(Organize.isDefault(d)), "false")

-- What a book's page offers (its bottom bar), as the web's book page.
local function action(reading)
    return Organize.readAction({ reading = reading })
end
check("not opened: start", action(nil), "start")
check("marked unread: start", action({ fraction = nil }), "start")
check("opened: continue", action({ fraction = 0.3, lastReadAt = H }), "continue")
check("read to its end: again", action({ fraction = 1, finishedAt = 2 * H, lastReadAt = 2 * H }), "again")
check("marked read, not opened since: again", action({ fraction = 0.4, finishedAt = 3 * H, lastReadAt = 2 * H }), "again")
check("read again since: continue", action({ fraction = 0.1, finishedAt = 2 * H, lastReadAt = 3 * H }), "continue")
check("read again to its end: again", action({ fraction = 1, finishedAt = 2 * H, lastReadAt = 3 * H }), "again")
check("abandoned after it was opened: continue", action({ fraction = 0.2, lastReadAt = H, abandonedAt = 2 * H }), "continue")
check("abandoned, never opened: start", action({ abandonedAt = 2 * H }), "start")
check("abandoned after it was read: continue", action({ fraction = 1, finishedAt = H, lastReadAt = H, abandonedAt = 2 * H }), "continue")

if failed > 0 then
    print(failed .. " failed")
    os.exit(1)
end
print("all passed")
