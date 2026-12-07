-- luajit tests/typography.lua: the CSS the reader sets over the book's (reader/typography.lua), with the
-- book's own formatting and links as plain text; and Restore defaults, which sets each change once.
package.path = "foliore.koplugin/?.lua;" .. package.path
package.loaded["logger"] = { warn = print }
package.loaded["device"] = { screen = {} }
package.loaded["ui/event"] = { new = function(_, name) return { name = name } end }
local stored = {}
package.loaded["foliore/settings"] = {
    get = function(key) return stored[key] end,
    set = function(key, value) stored[key] = value end,
}

local Typography = require("foliore/reader/typography")
local failed = 0

local function check(label, got, want)
    if got ~= want then
        failed = failed + 1
        print("FAIL " .. label .. "\n  got:  " .. tostring(got) .. "\n  want: " .. tostring(want))
    else
        print("ok   " .. label)
    end
end

local function has(css, text)
    return css:find(text, 1, true) ~= nil
end

local prefs = Typography.prefs()
local css = Typography.css(prefs)
check("Foliore's type everywhere", has(css, "* { font-family: inherit !important; }"), true)
check("Foliore's line height", has(css, "line-height: 1.55 !important"), true)
check("justified by default", has(css, "text-align: justify !important"), true)
check("the margins are Foliore's", has(css, "body { margin: 0 !important; padding: 0 !important; }"), true)
check("links as the book has them", has(css, "a[href]"), false)

local book = {}
for k, v in pairs(prefs) do book[k] = v end
book.publisher = true
book.plain_links = true
css = Typography.css(book)
check("the book's formatting: its type", has(css, "font-family"), false)
check("the book's formatting: its line height", has(css, "line-height"), false)
check("the book's formatting: its alignment", has(css, "text-align"), false)
check("the book's formatting: Foliore's margins", has(css, "body { margin: 0 !important; padding: 0 !important; }"), true)
check("the book's formatting: no widows", has(css, "widows: 2"), true)
check("the book's formatting: links as plain text", has(css, "a[href], a[href] * { color: inherit !important;"), true)

-- Restore defaults: every choice back, the changed keys returned and set once each.
check("nothing to restore", #Typography.reset(), 0)
Typography.set("spacing", "wide")
Typography.set("justify", false)
Typography.set("publisher", true)
Typography.set("size", 24)
Typography.set("line_pages", true)
Typography.set("line_scope", "chapter")
local version = Typography.version
local changed = Typography.reset()
check("the keys that changed", table.concat(changed, ","), "justify,line_pages,line_scope,publisher,size,spacing")
check("the defaults kept", Typography.prefs().spacing .. "/" .. tostring(Typography.prefs().publisher) .. "/"
    .. Typography.prefs().size, "normal/false/18")
check("the layout counted as changed", Typography.version > version, true)

local applied = {}
local real = Typography.apply
Typography.apply = function(_, key) applied[#applied + 1] = key end
Typography.applyAll({}, changed)
Typography.apply = real
check("the CSS and the line set once each", table.concat(applied, ","), "justify,line_pages,size")

if failed > 0 then
    print(failed .. " failed")
    os.exit(1)
end
print("all passed")
