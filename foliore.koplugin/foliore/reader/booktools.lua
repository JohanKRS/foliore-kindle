--[[--
What the AI can look at in the book during a conversation in the reader (the
web's BookTools, ai/book-chat): a search, a section or the table of contents,
answered here from the book open, never past the reading limit when there is
one. The book itself never goes to the server.

Sections are the web's (the spine, in reading order), their text the web's
(Locator.chapterText), and places in them are counted as the web counts them
(UTF-16 units), so a conversation goes on from one to the other.
]]
local Json = require("foliore/json")
local Locator = require("foliore/reader/locator")
local Utf8Proc = require("ffi/utf8proc")
local logger = require("logger")

local BookTools = {}
BookTools.__index = BookTools

local READ_CHARS = 8000
local SEARCH_SHOWN = 20
local AROUND = 110
-- What the reader can see past the top of the page: roughly a page of text.
local PAGE_CHARS = 1500
-- Under the server's 20,000 bytes for a tool's answer.
local MAX_OUTPUT_BYTES = 18000

local CHAR = "[%z\1-\127\194-\244][\128-\191]*"

-- ---- Text as the web counts and folds it ----

local function codeOf(char)
    local c, n = char:byte(1), #char
    if n == 1 then
        return c
    elseif n == 2 then
        return (c % 32) * 64 + (char:byte(2) % 64)
    elseif n == 3 then
        return (c % 16) * 4096 + (char:byte(2) % 64) * 64 + (char:byte(3) % 64)
    end
    return (c % 8) * 262144 + (char:byte(2) % 64) * 4096 + (char:byte(3) % 64) * 64 + (char:byte(4) % 64)
end

-- Letters with a mark, as their letter without it (what NFD and dropping the marks leave), in lower case.
local BASE = {}
local function letters(from, list)
    local i = from
    for letter in list:gmatch("%S+") do
        if letter ~= "_" then
            BASE[i] = letter
        end
        i = i + 1
    end
end
letters(0xC0, "a a a a a a _ c e e e e i i i i _ n o o o o o _ _ u u u u y _ _")
letters(0xE0, "a a a a a a _ c e e e e i i i i _ n o o o o o _ _ u u u u y _ y")
letters(0x100, "a a a a a a c c c c c c c c d d _ _ e e e e e e e e e e g g g g g g g g h h _ _ i i i i i i i i i _ _ _ j j k k _ l l l l l l _ _ _ _ n n n n n n _ _ _ o o o o o o _ _ r r r r r r s s s s s s s s t t t t _ _ u u u u u u u u u u u u w w y y y z z z z z z _")

local SPACES = {
    [0xA0] = true, [0x1680] = true, [0x2028] = true, [0x2029] = true, [0x202F] = true, [0x205F] = true, [0x3000] = true, [0xFEFF] = true,
}
for code = 0x2000, 0x200A do
    SPACES[code] = true
end

local lowered = {}

--- A character folded for searching: lower case, without its marks; "" for a mark alone.
local function folded(char, code)
    if BASE[code] then
        return BASE[code]
    end
    if code >= 0x300 and code <= 0x36F then
        return ""
    end
    local low = lowered[code]
    if not low then
        low = Utf8Proc.lowercase_dumb(char)
        lowered[code] = low
    end
    return low
end

--[[--
The text folded for searching (lower case, without accents, each run of
spaces one space) and, for each of its bytes, the byte of the text it comes from.
]]
local function fold(text)
    local out, at = {}, {}
    local n = 0
    local space = false
    local pos = 1
    for char in text:gmatch(CHAR) do
        local code = #char == 1 and char:byte() or codeOf(char)
        local piece
        if code == 32 or (code >= 9 and code <= 13) or SPACES[code] then
            if not space then
                piece = " "
            end
            space = true
        else
            space = false
            if code < 128 then
                piece = (code >= 65 and code <= 90) and string.char(code + 32) or char
            else
                piece = folded(char, code)
            end
        end
        if piece and piece ~= "" then
            out[#out + 1] = piece
            for _ = 1, #piece do
                n = n + 1
                at[n] = pos
            end
        end
        pos = pos + #char
    end
    return { folded = table.concat(out), at = at }
end

BookTools.fold = fold

--- A query folded the same way, without spaces at its ends.
local function foldQuery(query)
    return (fold(tostring(query or ""):gsub("^%s+", ""):gsub("%s+$", "")).folded:gsub("^ ", ""):gsub(" $", ""))
end

local function utf8Length(c)
    if c < 0xC0 then
        return 1
    elseif c < 0xE0 then
        return 2
    elseif c < 0xF0 then
        return 3
    end
    return 4
end

--- The UTF-16 units of the text before byte i.
local function unitsBefore(text, i)
    local units, j = 0, 1
    while j < i and j <= #text do
        local len = utf8Length(text:byte(j))
        units = units + (len == 4 and 2 or 1)
        j = j + len
    end
    return units
end

--- The byte where a count of UTF-16 units ends (never inside a character).
local function byteAt(text, units)
    local j, count = 1, 0
    while j <= #text do
        local len = utf8Length(text:byte(j))
        local add = len == 4 and 2 or 1
        if count + add > units then
            break
        end
        count = count + add
        j = j + len
    end
    return j
end

--- The end of a match: past its last character and any marks that follow it.
local function completeEnd(text, last)
    local j = last + utf8Length(text:byte(last) or 0)
    while j <= #text do
        local b1, b2 = text:byte(j, j + 1)
        if b1 == 0xCC or (b1 == 0xCD and b2 and b2 <= 0xAF) then
            j = j + 2
        else
            break
        end
    end
    return j
end

--- A text's length as the web counts it (UTF-16 units).
function BookTools.units(text)
    return unitsBefore(text, #text + 1)
end

local function oneLine(text)
    return (text:gsub("%s+", " "):gsub("^ ", ""):gsub(" $", ""))
end

local function collapse(text)
    text = text:gsub("[ \t\r]+", " "):gsub(" ?\n%s*", "\n")
    return (text:gsub("^%s+", ""):gsub("%s+$", ""))
end

-- ---- The book ----

--- BookTools.new(ui, locator): for the book open in the reader.
function BookTools.new(ui, locator)
    return setmetatable({ ui = ui, locator = locator, texts = {}, folds = {} }, BookTools)
end

function BookTools:count()
    return #self.locator.sections
end

--[[--
A section's title (index from 0, as the web): the first entry of the contents
that leads into its file, as the web names it, or its number.
]]
function BookTools:title(index)
    if not self.titles then
        local titles = {}
        local ok, err = pcall(function()
            local toc = self.ui.toc
            if toc.fillToc then
                toc:fillToc()
            end
            for _, entry in ipairs(toc.toc or {}) do
                local n = tonumber(tostring(entry.xpointer or ""):match("^/body/DocFragment%[(%d+)%]"))
                local href = n and self.locator:source(n)
                local at = href and self.locator.index[href]
                local title = tostring(entry.title or ""):gsub("%s+", " "):gsub("^ ", ""):gsub(" $", "")
                if at and title ~= "" and not titles[at - 1] then
                    titles[at - 1] = title
                end
            end
        end)
        if not ok then
            logger.warn("Foliore: the contents could not be read", err)
        end
        self.titles = titles
    end
    return self.titles[index] or tostring(index + 1)
end

function BookTools:text(index)
    if not self.texts[index] then
        local path = self.locator.sections[index + 1]
        local source = path and self.ui.document:getDocumentFileContent(path)
        local ok, text = pcall(function()
            return source and Locator.chapterText(source) or ""
        end)
        self.texts[index] = { text = ok and text or "" }
        self.texts[index].units = unitsBefore(self.texts[index].text, #self.texts[index].text + 1)
    end
    return self.texts[index].text, self.texts[index].units
end

function BookTools:folded(index)
    if not self.folds[index] then
        self.folds[index] = fold((self:text(index)))
    end
    return self.folds[index]
end

--[[--
How much of a section the AI may see, in UTF-16 units: all of it without a
limit, none past the section being read, and in that section up to about the
end of the page (or of the passage asked about).
]]
function BookTools:visible(index, limit)
    local _, length = self:text(index)
    if not limit or index < limit.section then
        return length
    end
    if index > limit.section then
        return 0
    end
    return math.min(length, math.max(limit.offset + PAGE_CHARS, math.floor((limit.fraction or 0) * length + 0.5), limit.through or 0))
end

--- Where a passage is: the quote found in its section, as far as the limit lets it be seen; nil when it is not there.
function BookTools:find(index, quote, limit)
    if not (index and index >= 0 and index < self:count()) then
        return nil
    end
    local needle = foldQuery(quote)
    if #needle < 3 then
        return nil
    end
    local f = self:folded(index)
    local found = f.folded:find(needle, 1, true)
    if not found then
        return nil
    end
    local text = self:text(index)
    local start = f.at[found]
    local stop = completeEnd(text, f.at[found + #needle - 1])
    local offset = unitsBefore(text, start)
    if offset + unitsBefore(text:sub(start, stop - 1), stop - start + 1) > self:visible(index, limit) then
        return nil
    end
    return { section = index, offset = offset, quote = text:sub(start, stop - 1) }
end

local function encode(value)
    return Json.encode(value)
end

--[[--
Runs one call of the model's: its answer (JSON, for the model) and the step
the conversation shows for it ({ kind, query, title, scope, count }).
]]
function BookTools:run(name, args, limit)
    args = type(args) == "table" and args or {}
    local scope = limit and "read" or "all"
    if name == "search_book" then
        local query = oneLine(tostring(args.query or "")):sub(1, 200)
        local step = { kind = "search", query = query, scope = scope, count = 0 }
        local needle = foldQuery(query)
        if #needle < 2 then
            return encode({ error = "The query is too short." }), step
        end
        local only = nil
        if type(args.section) == "number" then
            only = math.floor(args.section) - 1
            if only < 0 or only >= self:count() then
                return encode({ error = "There is no section " .. tostring(args.section) .. "." }), step
            end
        end
        local matches, total = {}, 0
        for index = only or 0, only or (self:count() - 1) do
            local visible = self:visible(index, limit)
            if visible == 0 then
                if limit and index > limit.section then
                    break
                end
            else
                local f = self:folded(index)
                local text = self:text(index)
                local visible_byte = byteAt(text, visible)
                local init = 1
                while true do
                    local found = f.folded:find(needle, init, true)
                    if not found then
                        break
                    end
                    init = found + #needle
                    local start = f.at[found]
                    local stop = completeEnd(text, f.at[found + #needle - 1])
                    if stop > visible_byte then
                        break
                    end
                    total = total + 1
                    if #matches < SEARCH_SHOWN then
                        local at = unitsBefore(text, start)
                        local from = byteAt(text, math.max(0, at - AROUND))
                        local to_units = math.min(visible, unitsBefore(text, stop) + AROUND)
                        local to = byteAt(text, to_units)
                        matches[#matches + 1] = {
                            section = index + 1, chapter = self:title(index), at = at,
                            text = (from > 1 and "…" or "") .. oneLine(text:sub(from, to - 1)) .. (to_units < visible and "…" or ""),
                        }
                    end
                end
            end
        end
        step.count = total
        local function build()
            local out = { query = query, matches = total, shown = matches }
            if limit then
                out.limit = "Only up to where the reader is, in section " .. (limit.section + 1) .. "."
            end
            if #matches == 0 then
                out.shown = Json.array()
            end
            return encode(out)
        end
        local output = build()
        while #matches > 1 and #output > MAX_OUTPUT_BYTES do
            table.remove(matches)
            output = build()
        end
        return output, step
    end
    if name == "read_section" then
        local index = type(args.section) == "number" and math.floor(args.section) - 1 or -1
        if index < 0 or index >= self:count() then
            return encode({ error = "There is no section " .. tostring(args.section) .. "; the book has " .. self:count() .. "." }),
                { kind = "read", title = tostring(args.section), scope = scope }
        end
        local step = { kind = "read", title = self:title(index), scope = scope }
        local visible = self:visible(index, limit)
        if visible == 0 then
            return encode({ error = "The reader has not got to section " .. (index + 1) .. " yet: it is past the reading limit." }), step
        end
        local text, length = self:text(index)
        local start = math.max(0, math.min(visible, math.floor(tonumber(args.start) or 0)))
        local stop = math.min(visible, start + READ_CHARS)
        local function build(to)
            local out = {
                section = index + 1, chapter = self:title(index), start = start, ["end"] = to, length = visible,
                text = collapse(text:sub(byteAt(text, start), byteAt(text, to) - 1)),
            }
            if to < visible then
                out.more = "Read on with start " .. to .. "."
            end
            if visible < length then
                out.limit = "The reader is here: the rest of the section is past the reading limit."
            end
            return encode(out)
        end
        local output = build(stop)
        while stop > start + 256 and #output > MAX_OUTPUT_BYTES do
            stop = start + math.max(256, math.floor((stop - start) * 0.7))
            output = build(stop)
        end
        return output, step
    end
    if name == "table_of_contents" then
        local last = limit and limit.section or (self:count() - 1)
        local sections = {}
        for index = 0, last do
            sections[#sections + 1] = { section = index + 1, title = self:title(index) }
        end
        local function build(count, truncated)
            local out = { sections = { unpack(sections, 1, count) }, total = self:count() }
            if truncated then
                out.truncated = true
            end
            if limit then
                out.limit = "The reader is in section " .. (limit.section + 1) .. "; later sections are past the reading limit."
            end
            return encode(out)
        end
        local count = #sections
        local output = build(count)
        while count > 1 and #output > MAX_OUTPUT_BYTES do
            count = math.max(1, math.floor(count * 0.7))
            output = build(count, true)
        end
        return output, { kind = "contents", scope = scope }
    end
    return encode({ error = "No tool called " .. tostring(name) .. "." }), nil
end

return BookTools
