--[[--
The place read, as the web's reader names it, and back.

The web names a place in a book by its chapter (href, the chapter's path in
the EPUB), how far into the chapter (progression, 0 to 1), the place in the
chapter's text (textOffset, in UTF-16 units, counting every text node of the
chapter's body but script, style, nav and the like) and the text there
(quote, the next 100 units). KOReader's engine names it by an XPointer into
its own copy of the chapter, whose text it lays out with other spaces and
line breaks.

So the two are matched on the text without its spaces: the chapter's file is
read as the browser reads it (this file's chapterText), the engine's text is
taken up to the place, and a few words from the place are looked for nearest
to where the count says, which keeps the place even where the two texts part
(a table of contents the web leaves out, an entity one of them doesn't know).
]]
local logger = require("logger")

local Locator = {}

-- Characters a layout drops or adds: spaces of every width, soft hyphens, zero widths, marks of direction.
local SPACE = {}
for _, ch in ipairs({ "\194\160", "\194\173", "\225\154\128", "\225\160\142", "\227\128\128", "\239\187\191" }) do
    SPACE[ch] = true
end
for b = 0x80, 0x8F do
    SPACE["\226\128" .. string.char(b)] = true -- U+2000 to U+200F
end
for b = 0xA8, 0xAF do
    SPACE["\226\128" .. string.char(b)] = true -- U+2028 to U+202F
end
SPACE["\226\129\159"], SPACE["\226\129\160"] = true, true -- U+205F, U+2060

local function dropSpace(ch)
    if SPACE[ch] then
        return ""
    end
end

--- The text without what a layout changes: what is compared.
local function bare(text)
    text = text:gsub("%s+", "")
    return (text:gsub("[\194\225\226\227\239][\128-\191]+", dropSpace))
end
Locator.bare = bare

local CHAR = "[%z\1-\127\194-\244][\128-\191]*"

--- The first n characters of a text.
local function head(text, n)
    local out, count = {}, 0
    for ch in text:gmatch(CHAR) do
        count = count + 1
        if count > n then
            break
        end
        out[count] = ch
    end
    return table.concat(out)
end

local function charLength(c)
    if c < 0xC0 then
        return 1
    elseif c < 0xE0 then
        return 2
    elseif c < 0xF0 then
        return 3
    end
    return 4
end

local function isSpace(text, i, c, len)
    if len == 1 then
        return c == 32 or (c >= 9 and c <= 13)
    elseif len == 2 then
        if c ~= 0xC2 then return false end
        local b2 = text:byte(i + 1)
        return b2 == 0xA0 or b2 == 0xAD
    elseif len == 3 then
        if c == 0xE2 then
            local b2, b3 = text:byte(i + 1, i + 2)
            if b2 == 0x80 then
                return b3 ~= nil and ((b3 >= 0x80 and b3 <= 0x8F) or (b3 >= 0xA8 and b3 <= 0xAF))
            elseif b2 == 0x81 then
                return b3 == 0x9F or b3 == 0xA0
            end
        elseif c == 0xE1 then
            local b2, b3 = text:byte(i + 1, i + 2)
            return (b2 == 0x9A and b3 == 0x80) or (b2 == 0xA0 and b3 == 0x8E)
        elseif c == 0xE3 then
            local b2, b3 = text:byte(i + 1, i + 2)
            return b2 == 0x80 and b3 == 0x80
        elseif c == 0xEF then
            local b2, b3 = text:byte(i + 1, i + 2)
            return b2 == 0xBB and b3 == 0xBF
        end
    end
    return false
end

--- Counts the bytes of bare(text:sub(1, stop)) without allocating a stripped string.
local function bareLength(text, stop)
    local i, n, count = 1, stop or #text, 0
    while i <= n do
        local c = text:byte(i)
        if c < 0x80 then
            if c ~= 32 and (c < 9 or c > 13) then
                count = count + 1
            end
            i = i + 1
        else
            local len = charLength(c)
            local step = len <= n - i + 1 and len or (n - i + 1)
            if not (step == len and isSpace(text, i, c, len)) then
                count = count + step
            end
            i = i + step
        end
    end
    return count
end
Locator.bareLength = bareLength

--[[--
Walks a text to a place given in bare bytes (the bytes of the text without
spaces before it) or in UTF-16 units. Answers the place's byte index (of the
first character that is not a space, when going by bare bytes), its UTF-16
offset and the bare bytes before it.
]]
local function walk(text, bare_target, units_target)
    local i, n, units, bare_bytes = 1, #text, 0, 0
    while i <= n do
        if units_target and units >= units_target then
            return i, units, bare_bytes
        end
        local c = text:byte(i)
        local len = charLength(c)
        if not isSpace(text, i, c, len) then
            if bare_target and bare_bytes >= bare_target then
                return i, units, bare_bytes
            end
            bare_bytes = bare_bytes + len
        end
        units = units + (len == 4 and 2 or 1)
        i = i + len
    end
    return n + 1, units, bare_bytes
end

--- The text from byte i, up to count UTF-16 units (never half a character).
local function slice(text, i, count)
    local j, n, units = i, #text, 0
    while j <= n do
        local len = charLength(text:byte(j))
        local add = len == 4 and 2 or 1
        if units + add > count then
            break
        end
        units = units + add
        j = j + len
    end
    return text:sub(i, j - 1)
end

--- Where needle is in haystack nearest to byte around (0-based), or nil.
local function nearest(haystack, needle, around)
    if needle == "" then
        return nil
    end
    local best, distance
    local init = 1
    while true do
        local s = haystack:find(needle, init, true)
        if not s then
            break
        end
        local d = math.abs((s - 1) - around)
        if not best or d < distance then
            best, distance = s - 1, d
        end
        if s - 1 >= around then
            break
        end
        init = s + 1
    end
    return best
end

-- The entities a browser knows that books use (besides numbers): Latin-1 from 160 on, and typography.
local function utf8(code)
    if code < 0x80 then
        return string.char(code)
    elseif code < 0x800 then
        return string.char(0xC0 + math.floor(code / 0x40), 0x80 + code % 0x40)
    elseif code < 0x10000 then
        return string.char(0xE0 + math.floor(code / 0x1000), 0x80 + math.floor(code / 0x40) % 0x40, 0x80 + code % 0x40)
    elseif code < 0x110000 then
        return string.char(0xF0 + math.floor(code / 0x40000), 0x80 + math.floor(code / 0x1000) % 0x40,
            0x80 + math.floor(code / 0x40) % 0x40, 0x80 + code % 0x40)
    end
    return "\239\191\189"
end

local WINDOWS = { [128]=8364, [130]=8218, [131]=402, [132]=8222, [133]=8230, [134]=8224, [135]=8225,
    [136]=710, [137]=8240, [138]=352, [139]=8249, [140]=338, [142]=381, [145]=8216, [146]=8217, [147]=8220,
    [148]=8221, [149]=8226, [150]=8211, [151]=8212, [152]=732, [153]=8482, [154]=353, [155]=8250, [156]=339,
    [158]=382, [159]=376 }

local function decode(text)
    if not text:find("&", 1, true) then return text end
    local names = require("foliore/reader/entities")
    return (text:gsub("&(#?[%w]+)(;?)", function(word, semi)
        if word:sub(1, 1) == "#" then
            local digits, rest = word:match("^#[xX](%x+)(.*)$")
            local base = digits and 16 or 10
            if not digits then digits, rest = word:match("^#(%d+)(.*)$") end
            if digits then
                local n = tonumber(digits, base)
                if not n or n == 0 or n > 0x10ffff or n >= 0xd800 and n <= 0xdfff then n = 0xfffd end
                return utf8(WINDOWS[n] or n) .. rest .. (rest ~= "" and semi or "")
            end
        else
            if names[word .. semi] then return names[word .. semi] end
            -- In text, a legacy reference may be a prefix with no semicolon.
            for n = math.min(#word, 32), 1, -1 do
                local value = names[word:sub(1, n)]
                if value then return value .. word:sub(n + 1) .. semi end
            end
        end
        return "&" .. word .. semi
    end))
end
Locator.decode = decode

-- What the web's reader leaves out of a chapter's text, with all that is in it.
local SKIP = {
    script = true, style = true, nav = true, noscript = true, iframe = true, object = true, embed = true,
    form = true, button = true, textarea = true, audio = true, video = true, frame = true, frameset = true,
    template = true,
}

--- Where a tag that starts at lt ends (its ">"), past quoted values.
local function tagEnd(s, lt)
    local i = lt + 1
    while true do
        local j = s:find("[>\"']", i)
        if not j then
            return #s
        end
        local c = s:sub(j, j)
        if c == ">" then
            return j
        end
        local close = s:find(c, j + 1, true)
        if not close then
            return #s
        end
        i = close + 1
    end
end

-- Match an attribute name, skipping quoted values that may contain its spelling.
local function hiddenMark(tag)
    local pos = tag:find("[%s/>]") or #tag
    while pos <= #tag do
        local name, stop = tag:match("^%s*([^%s=/><]+)()", pos)
        if not name then break end
        if name:lower() == "data-foliore-hidden" then return true end
        pos = tag:match("^%s*()", stop)
        if tag:sub(pos, pos) == "=" then
            pos = tag:match("^=%s*()", pos)
            local q = tag:sub(pos, pos)
            if q == '"' or q == "'" then pos = (tag:find(q, pos + 1, true) or #tag) + 1
            else pos = tag:match("^[^%s>]*()", pos) end
        end
    end
    return false
end

--[[--
A chapter's text as the web's reader counts it: its body's text nodes, as a
browser parses the file (as HTML), without script, style, nav and the like.
]]
function Locator.chapterText(source)
    local s = source:gsub("\r\n?", "\n")
    local body = s:find("<body[%s>/]")
    if body then
        -- What follows the body's end is the body's too, to a browser: its spaces end the text.
        s = s:sub(tagEnd(s, body) + 1)
    end
    local out = {}
    local pos, n = 1, #s
    local skipping, depth = nil, 0
    local after_pre = false
    while pos <= n do
        local lt = s:find("<", pos, true)
        local stop = lt and lt - 1 or n
        if stop >= pos and not skipping then
            local text = s:sub(pos, stop)
            if after_pre and text:sub(1, 1) == "\n" then
                text = text:sub(2)
            end
            out[#out + 1] = decode(text)
        end
        after_pre = false
        if not lt then
            break
        end
        if s:sub(lt, lt + 3) == "<!--" then
            local e = s:find("-->", lt + 4, true)
            pos = e and e + 3 or n + 1
        elseif s:sub(lt, lt + 8) == "<![CDATA[" then
            -- A browser reads it as a comment, in a page.
            local e = s:find("]]>", lt + 9, true)
            pos = e and e + 3 or n + 1
        else
            local closing, name = s:match("^<(/?)([%a][%w:_.-]*)", lt)
            if not name then
                local mark = s:sub(lt + 1, lt + 1)
                if mark == "!" or mark == "?" or (mark == "/" and s:sub(lt + 2, lt + 2) ~= "") then
                    pos = tagEnd(s, lt) + 1
                else
                    if not skipping then
                        out[#out + 1] = "<"
                    end
                    pos = lt + 1
                end
            else
                local gt = tagEnd(s, lt)
                local empty = s:sub(gt - 1, gt - 1) == "/"
                name = name:lower():gsub("^.*:", "")
                if skipping then
                    if name == skipping then
                        if closing == "/" then
                            depth = depth - 1
                        elseif not empty then
                            depth = depth + 1
                        end
                        if depth == 0 then
                            skipping = nil
                        end
                    end
                elseif closing == "" and not empty then
                    if SKIP[name] or name == "mark" and hiddenMark(s:sub(lt + 1, gt)) then
                        skipping, depth = name, 1
                    elseif name == "pre" or name == "listing" then
                        after_pre = true
                    end
                end
                pos = gt + 1
            end
        end
    end
    return table.concat(out)
end

local function unescape(path)
    return (path:gsub("%%(%x%x)", function(hex) return string.char(tonumber(hex, 16)) end))
end

--- A path in the book from a reference in a file (base is that file's path).
local function resolve(base, href)
    href = unescape(decode(href or ""):gsub("#.*$", ""))
    if href == "" or href:match("^%a[%w+.-]*:") then
        return nil
    end
    local parts = {}
    if href:sub(1, 1) ~= "/" then
        for part in base:gmatch("[^/]+") do
            parts[#parts + 1] = part
        end
        parts[#parts] = nil
    end
    for part in href:gmatch("[^/]+") do
        if part == ".." then
            parts[#parts] = nil
        elseif part ~= "." then
            parts[#parts + 1] = part
        end
    end
    return table.concat(parts, "/")
end

local function attributes(tag)
    local out = {}
    for name, _, value in tag:gmatch("([%w:_.-]+)%s*=%s*([\"'])(.-)%2") do
        out[name] = value
    end
    return out
end

--- The book's sections as the web's reader has them: the spine, without what is not linear or not a page.
local function sections(document)
    local container = document:getDocumentFileContent("META-INF/container.xml")
    local opf = container and container:match("<[%w:]*rootfile%s[^>]-full%-path%s*=%s*[\"']([^\"']+)[\"']")
    local package = opf and document:getDocumentFileContent(opf)
    if not package then
        return nil
    end
    local items = {}
    for tag in package:gmatch("<[%w:]*item%s[^>]*>") do
        local a = attributes(tag)
        if a.id and a.href then
            items[a.id] = { path = resolve(opf, a.href), type = a["media-type"] }
        end
    end
    local list = {}
    for tag in package:gmatch("<[%w:]*itemref%s[^>]*>") do
        local a = attributes(tag)
        local item = items[a.idref or ""]
        local page = item and item.path and (item.type == "application/xhtml+xml" or item.type == "text/html" or item.type == "image/svg+xml")
        if a.linear ~= "no" and page then
            list[#list + 1] = item.path
        end
    end
    return list
end

--[[--
How much of the book each section is: as much as its file (its bytes in the
EPUB, unpacked), as Readium counts its positions and as the web's reader
counts (assets/js/reader/progress-model.js in foliore-web), so that both show
the same percent. Counting sections made a cover, a copyright page or a
dedication weigh as much as a chapter: a book of 38 sections with seven before
its prologue showed 24% a few pages into its second chapter. Read once, when
first asked.
]]
function Locator:weights()
    if not self.starts then
        local starts, sizes, total = {}, {}, 0
        for i, path in ipairs(self.sections) do
            local ok, content = pcall(self.document.getDocumentFileContent, self.document, path)
            local size = ok and type(content) == "string" and #content or 0
            starts[i], sizes[i] = total, size
            total = total + size
        end
        self.starts, self.sizes, self.total = starts, sizes, total
    end
    return self.starts, self.sizes, self.total
end

--[[--
How far through the book (0 to 1) a place progression (0 to 1) into a section
(its index, from 1) is. Without sizes (none could be read), each section
weighs the same.
]]
function Locator:fraction(index, progression)
    local count = #self.sections
    if not index or index < 1 or index > count then
        return nil
    end
    local part = math.max(0, math.min(1, tonumber(progression) or 0))
    local starts, sizes, total = self:weights()
    local fraction
    if total > 0 then
        fraction = (starts[index] + sizes[index] * part) / total
    else
        fraction = (index - 1 + part) / count
    end
    return math.max(0, math.min(1, fraction))
end

--- A Locator for the book open in the reader (its CreDocument).
function Locator:new(document)
    local o = { document = document, sources = {}, chapter = nil }
    setmetatable(o, self)
    self.__index = self
    local ok, list = pcall(sections, document)
    o.sections = ok and list or {}
    o.index = {}
    for i, path in ipairs(o.sections) do
        o.index[path] = i
    end
    if not ok then
        logger.warn("Foliore: the book's spine could not be read", list)
    end
    return o
end

local function fragmentStart(n)
    return "/body/DocFragment[" .. n .. "]"
end

local function fragmentOf(xp)
    return tonumber((xp or ""):match("^/body/DocFragment%[(%d+)%]"))
end

--- The file a fragment of the engine's document was made from.
function Locator:source(n)
    if self.sources[n] == nil then
        local start = fragmentStart(n)
        local html = self.document:isXPointerInDocument(start) and self.document._document:getHTMLFromXPointers(start, start, 0, true)
        local source = html and html:match("<DocFragment[^>]-%sSource=\"([^\"]*)\"")
        self.sources[n] = source and unescape(decode(source)) or false
    end
    return self.sources[n] or nil
end

--- The fragment made from a file.
function Locator:fragment(href)
    href = unescape(href)
    for n = 1, 10000 do
        if not self.document:isXPointerInDocument(fragmentStart(n)) then
            return nil
        end
        if self:source(n) == href then
            return n
        end
    end
end

--- The pages a fragment takes: its first and its last.
function Locator:pages(n)
    local document = self.document
    local total = document:getPageCount()
    local topo = package.loaded["foliore/reader/typography"]
    local version = topo and topo.version or 0
    if self.pages_total ~= total or self.pages_version ~= version then
        self.pages_cache = {}
        self.pages_total = total
        self.pages_version = version
    end
    local cached = self.pages_cache[n]
    if cached then
        return cached[1], cached[2]
    end
    local first = document:getPageFromXPointer(fragmentStart(n))
    local next_start = fragmentStart(n + 1)
    local last = total
    if document:isXPointerInDocument(next_start) then
        last = document:getPageFromXPointer(next_start)
        if fragmentOf(document:getPageXPointer(last)) ~= n then
            last = last - 1
        end
    end
    last = math.max(first, last)
    self.pages_cache[n] = { first, last }
    return first, last
end

--[[--
A page's section, as the web's reader counts it: its fragment, its first and
last pages, how far through it the page is, and how far through the book (the
web's percent: the sections done and the part of this one, each weighing as
much as its file; see weights). nil when the page is in no section.
]]
function Locator:at(page)
    local n = fragmentOf(self.document:getPageXPointer(page))
    if not n then
        return nil
    end
    local first, last = self:pages(n)
    local pages = last - first + 1
    local progression = pages > 1 and math.max(0, math.min(1, (page - first) / (pages - 1))) or 1
    local href = self:source(n)
    local index = href and self.index[href]
    local fraction = index and self:fraction(index, progression)
    return { fragment = n, first = first, last = last, progression = progression, fraction = fraction }
end

--- The engine's text of a fragment, from its start to xp (to its end without xp).
function Locator:text(n, xp)
    local document = self.document
    local start = fragmentStart(n)
    if xp then
        return document:getTextFromXPointers(start, xp) or ""
    end
    local next_start = fragmentStart(n + 1)
    if document:isXPointerInDocument(next_start) then
        return document:getTextFromXPointers(start, next_start) or ""
    end
    return document:getTextFromXPointer(start) or ""
end

--- The chapter's text as the web counts it, and without its spaces (kept for the chapter last asked).
function Locator:raw(href)
    if self.chapter and self.chapter.href == href then
        return self.chapter
    end
    local source = self.document:getDocumentFileContent(href)
    if not source then
        return nil
    end
    local text = Locator.chapterText(source)
    self.chapter = { href = href, text = text, bare = bare(text) }
    return self.chapter
end

--[[--
Where the reader is, as the web names it: { href, progression, textOffset,
quote }, and how far through the book (the web's measure, as at gives it).
nil when the page is in no section the web knows.
]]
function Locator:here()
    local document = self.document
    local xp = document:getXPointer()
    local n = fragmentOf(xp)
    local href = n and self:source(n)
    local index = href and self.index[href]
    if not index then
        return nil
    end
    local first, last = self:pages(n)
    local page = document:getCurrentPage()
    local pages = last - first + 1
    local progression = pages > 1 and math.max(0, math.min(1, (page - first) / (pages - 1))) or 1
    local locator = { href = href, progression = progression, textOffset = 0, quote = "" }

    local raw = self:raw(href)
    if raw then
        local before = bareLength(self:text(n, xp))
        local ahead
        if page < document:getPageCount() then
            ahead = document:getTextFromXPointers(xp, document:getPageXPointer(page + 1)) or ""
        else
            ahead = document:getTextFromXPointer(xp) or ""
        end
        local target = nearest(raw.bare, head(bare(ahead), 24), before) or math.min(before, #raw.bare)
        local i, units = walk(raw.text, target)
        locator.textOffset = units
        locator.quote = slice(raw.text, i, 100)
    end
    return locator, self:fraction(index, progression)
end

--[[--
Where a place in the engine's text is in the web's: its section (from 0, as
the web counts them) and the UTF-16 units before it, found with the words
that follow it (ahead: a selection's own text). nil out of the sections.
]]
function Locator:point(xp, ahead)
    local n = fragmentOf(xp)
    local href = n and self:source(n)
    local index = href and self.index[href]
    if not index then
        return nil
    end
    local offset = 0
    local raw = self:raw(href)
    if raw then
        local before = bareLength(self:text(n, xp))
        local target = nearest(raw.bare, head(bare(ahead or ""), 24), before) or math.min(before, #raw.bare)
        local _, units = walk(raw.text, target)
        offset = units
    end
    return { section = index - 1, href = href, offset = offset }
end

--- The first count UTF-16 units of a text (never half a character).
function Locator.cut(text, count)
    return slice(text or "", 1, count)
end

--[[--
The page of a place the web named, or nil when the book has no such chapter.
The quote is looked for at its offset, then nearest to it, as the web does;
then a few of its words in the engine's text, nearest to the same count.
]]
function Locator:page(locator)
    if type(locator) ~= "table" or type(locator.href) ~= "string" then
        return nil
    end
    local n = self:fragment(locator.href)
    if not n then
        return nil
    end
    local first, last = self:pages(n)
    local quote = type(locator.quote) == "string" and locator.quote or ""
    local offset = tonumber(locator.textOffset) or 0
    local raw = (quote ~= "" or offset > 0) and self:raw(self:source(n))
    if not raw then
        local progression = math.max(0, math.min(1, tonumber(locator.progression) or 0))
        return first + math.floor(progression * (last - first) + 0.5)
    end

    -- In the web's text: the quote at its offset, or nearest to it.
    local i, _, target = walk(raw.text, nil, offset)
    if quote ~= "" and raw.text:sub(i, i + #quote - 1) ~= quote then
        local from = walk(raw.text, nil, math.max(0, offset - 500))
        local found = raw.text:find(quote, from, true) or raw.text:find(quote, 1, true)
        if found then
            target = bareLength(raw.text, found - 1)
        end
    end

    -- In the engine's text: the quote's first words nearest to there.
    local chapter = bare(self:text(n))
    local wanted = nearest(chapter, head(bare(quote), 24), target) or math.min(target, #chapter)

    -- The last page that starts before it.
    local lo, hi = first, last
    while lo < hi do
        local mid = math.floor((lo + hi + 1) / 2)
        local before = bareLength(self:text(n, self.document:getPageXPointer(mid)))
        if before <= wanted then
            lo = mid
        else
            hi = mid - 1
        end
    end
    return lo
end

return Locator
