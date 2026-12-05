-- luajit tests/booktools.lua: what the AI sees of a book in the reader's conversation (BookTools),
-- counted and folded as the web's book-tools.js does it.
package.path = "foliore.koplugin/?.lua;" .. package.path
package.loaded["logger"] = { warn = print }
-- The test's own lower case: ASCII and the few letters it uses (KOReader's utf8proc on the Kindle).
package.loaded["ffi/utf8proc"] = { lowercase_dumb = function(s) return (s:lower():gsub("Σ", "σ")) end }

-- A small JSON encoder (KOReader's is rapidjson), keys in order.
local function encode(value)
    local kind = type(value)
    if kind == "table" then
        if getmetatable(value) == "array" or #value > 0 or next(value) == nil and getmetatable(value) then
            local out = {}
            for i, item in ipairs(value) do
                out[i] = encode(item)
            end
            return "[" .. table.concat(out, ",") .. "]"
        end
        local keys = {}
        for key in pairs(value) do
            keys[#keys + 1] = key
        end
        table.sort(keys)
        local out = {}
        for i, key in ipairs(keys) do
            out[i] = encode(tostring(key)) .. ":" .. encode(value[key])
        end
        return "{" .. table.concat(out, ",") .. "}"
    elseif kind == "string" then
        return '"' .. value:gsub('[%c"\\]', function(c) return string.format("\\u%04x", c:byte()) end) .. '"'
    end
    return tostring(value)
end
package.loaded["foliore/json"] = {
    encode = encode,
    array = function(list) return setmetatable(list or {}, { __metatable = "array" }) end,
}

local BookTools = require("foliore/reader/booktools")

local files = {
    ["a.xhtml"] = "<html><body><h1>Um</h1><p>Capitú e eu brincávamos de missa.</p></body></html>",
    -- An emoji before the name: two UTF-16 units, as the web counts them.
    ["b.xhtml"] = "<html><body><p>😀 CAPITU voltou. Ação!</p><p>Depois, capitu partiu.</p></body></html>",
    ["c.xhtml"] = "<html><body><p>Capitu no fim do livro.</p></body></html>",
}
local ui = {
    document = { getDocumentFileContent = function(_, path) return files[path] end },
    toc = { toc = {} },
}
local locator = { sections = { "a.xhtml", "b.xhtml", "c.xhtml" }, index = {} }
function locator:source() return nil end
local tools = BookTools.new(ui, locator)

local failed = 0
local function check(label, got, want)
    if got ~= want then
        failed = failed + 1
        print("FAIL " .. label .. "\n  got:  " .. tostring(got) .. "\n  want: " .. tostring(want))
    else
        print("ok   " .. label)
    end
end

check("a fold without accents or case", BookTools.fold("Capitú  e EU").folded, "capitu e eu")
check("units of an emoji", BookTools.units("😀a"), 3)
check("units of accents", BookTools.units("Ação"), 4)
check("a section without a title is its number", tools:title(1), "2")

local found = tools:find(1, "capitu voltou", nil)
check("a passage found, folded", found and found.quote, "CAPITU voltou")
check("its offset in UTF-16 units", found and found.offset, 3)
check("a passage in a section not there", tools:find(5, "capitu", nil), nil)

-- Reading the first section, at its start: the second is past the limit.
local limit = { section = 0, offset = 0, fraction = 0 }
local _, step = tools:run("search_book", { query = "capitu" }, limit)
check("a search up to where the reader is", step.count, 1)
check("its scope", step.scope, "read")
_, step = tools:run("search_book", { query = "capitu" }, nil)
check("a search of the whole book", step.count, 4)
local output = tools:run("read_section", { section = 2 }, limit)
check("a section past the limit is not read", output:find("past the reading limit", 1, true) ~= nil, true)
output, step = tools:run("read_section", { section = 2 }, nil)
check("a section read whole", output:find("Depois, capitu partiu.", 1, true) ~= nil, true)
check("its step", step.kind .. " " .. step.title, "read 2")
check("a passage past the limit is not offered", tools:find(1, "capitu partiu", limit), nil)
check("a search too short", tools:run("search_book", { query = "a" }, nil):find("too short", 1, true) ~= nil, true)
local contents = tools:run("table_of_contents", {}, limit)
check("the contents up to the limit", contents:find('"total":3', 1, true) ~= nil and contents:find('"section":2', 1, true) == nil, true)

if failed > 0 then
    print(failed .. " failed")
    os.exit(1)
end
print("all passed")
