-- The dictionary window's order: the definitions in the book's own language first.
package.path = "foliore.koplugin/?.lua;" .. package.path
local function noop() end
local known = {
    ["en-en"] = { id = "en-en", words = "en", definitions = "en", name = "English-English" },
    ["en-pt"] = { id = "en-pt", words = "en", definitions = "pt", name = "English-Portuguese" },
    ["pt-pt"] = { id = "pt-pt", words = "pt", definitions = "pt", name = "Portuguese-Portuguese" },
    ["pt-en"] = { id = "pt-en", words = "pt", definitions = "en", name = "Portuguese-English" },
}
local order = { "pt", "en" } -- the reader's own language (Portuguese) first
local language = "en-US"
package.loaded["foliore/dictionaries"] = {
    known = function() return known end,
    order = function() return order end,
    wordsFor = function(code) return { tostring(code):match("^(%a+)"):lower() } end,
}
package.loaded.device = { screen = {}, isTouchDevice = function() return false end, hasKeys = function() return false end }
package.loaded["ui/geometry"] = {}
package.loaded["ui/gesturerange"] = {}
package.loaded["ui/widget/htmlboxwidget"] = {}
package.loaded["foliore/i18n"] = { language = function() return "en" end, t = function(key) return key end }
package.loaded["ui/widget/container/inputcontainer"] = { extend = function(_, t) return t end }
package.loaded["foliore/languages"] = { name = function(code) return code end }
package.loaded["foliore/store"] = { book = function() return { language = language } end }
package.loaded["foliore/theme"] = { S = function(n) return n end }
package.loaded["ui/uimanager"] = {}
package.loaded["foliore/ui/refresh"] = {}
package.loaded.logger = { warn = noop, err = noop }
package.loaded.util = {}

local Lookup = require("foliore/reader/dictionary")

local function result(dict, word)
    return { dict = dict, word = word, definition = "<p>" .. word .. "</p>", is_html = true }
end
local function labels(groups)
    local out = {}
    for _, group in ipairs(groups) do out[#out + 1] = group.label end
    return table.concat(out, " ")
end

-- KOReader may give the translation first: an English book still opens on English.
local groups = Lookup.group({ result("English-Portuguese", "inform"), result("English-English", "inform") }, { "en" })
assert(labels(groups) == "en pt", labels(groups))
assert(groups[1].entries[1].dict == "English-English")
-- A Portuguese book opens on Portuguese.
groups = Lookup.group({ result("Portuguese-English", "correr"), result("Portuguese-Portuguese", "correr") }, { "pt" })
assert(labels(groups) == "pt en", labels(groups))
-- Only the dictionaries of the book's language when they have the word.
groups = Lookup.group({ result("English-Portuguese", "casa"), result("Portuguese-English", "casa") }, { "pt" })
assert(labels(groups) == "en", labels(groups))
-- A linked word (no book's language): the order it came in.
groups = Lookup.group({ result("English-Portuguese", "run"), result("English-English", "run") }, nil)
assert(labels(groups) == "pt en", labels(groups))
-- A dictionary added to KOReader by hand keeps its place after Foliore's of the book's language.
groups = Lookup.group({ result("Webster", "inform"), result("English-Portuguese", "inform"), result("English-English", "inform") }, { "en" })
assert(labels(groups) == "en Webster pt", labels(groups))

-- KOReader's own lookup asks the book's dictionaries in the same order.
local asked
local ui = {
    foliore = { reading = { id = "book" } },
    dictionary = { updateSdcvDictNamesOptions = function(self) asked = table.concat(self.preferred_dictionaries, ", ") end },
}
Lookup.prefer(ui)
assert(asked == "English-English, English-Portuguese", asked)
language = "pt-BR"
Lookup.prefer(ui)
assert(asked == "Portuguese-Portuguese, Portuguese-English", asked)
-- With English first in Settings, a Portuguese book still starts in Portuguese.
order = { "en", "pt" }
Lookup.prefer(ui)
assert(asked == "Portuguese-Portuguese, Portuguese-English", asked)

print("dictionary: ok")
