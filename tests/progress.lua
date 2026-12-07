-- luajit tests/progress.lua: how far through the book a place is (reader/locator.lua), each section
-- weighing as much as its file, as the web's progress-model.js counts it; and the progress the reading
-- line and the reader's bar say (reader/footer.lua), of the book or of the chapter, as the options choose.
package.path = "foliore.koplugin/?.lua;" .. package.path
package.loaded["logger"] = { warn = print }
package.loaded["device"] = { screen = {} }
package.loaded["foliore/theme"] = { S = function(v) return v end }
package.loaded["foliore/reader/typography"] = { prefs = function() return {} end }
-- The words, in English, filled in as the app's I18n.t fills them.
local WORDS = { ["reader.page"] = "Page %{page} of %{pages}", ["reader.percent"] = "%{percent}%",
    ["reader.ofChapter"] = "%{text} of the chapter" }
package.loaded["foliore/i18n"] = {
    t = function(key, vars)
        return (WORDS[key]:gsub("%%{(%w+)}", function(name) return tostring(vars[name]) end))
    end,
}

local Locator = require("foliore/reader/locator")
local Footer = require("foliore/reader/footer")
local failed = 0

local function check(label, got, want)
    if got ~= want then
        failed = failed + 1
        print("FAIL " .. label .. "\n  got:  " .. tostring(got) .. "\n  want: " .. tostring(want))
    else
        print("ok   " .. label)
    end
end

-- A book whose sections are files of these sizes, in the reading order (a cover-only page is linear="no").
local function book(sizes, extra)
    local files = {
        ["META-INF/container.xml"] = '<container><rootfiles><rootfile full-path="OEBPS/content.opf" media-type="application/oebps-package+xml"/></rootfiles></container>',
    }
    local manifest, spine = {}, {}
    for i, size in ipairs(sizes) do
        local name = "s" .. i .. ".xhtml"
        manifest[#manifest + 1] = '<item id="s' .. i .. '" href="' .. name .. '" media-type="application/xhtml+xml"/>'
        spine[#spine + 1] = '<itemref idref="s' .. i .. '"/>'
        files["OEBPS/" .. name] = size > 0 and string.rep("x", size) or nil
    end
    manifest[#manifest + 1] = '<item id="note" href="note.xhtml" media-type="application/xhtml+xml"/>'
    spine[#spine + 1] = '<itemref idref="note" linear="no"/>'
    files["OEBPS/note.xhtml"] = string.rep("x", 100000)
    files["OEBPS/content.opf"] = "<package><manifest>" .. table.concat(manifest) .. "</manifest><spine>"
        .. table.concat(spine) .. "</spine></package>"
    for k, v in pairs(extra or {}) do files[k] = v end
    local reads = 0
    local document = {
        getDocumentFileContent = function(_, path)
            reads = reads + 1
            return files[path]
        end,
    }
    return Locator:new(document), function() return reads end
end

local function percent(fraction)
    return math.floor(fraction * 100)
end

-- The reading order of a real Calibre EPUB (Consider Phlebas, 38 sections), by the bytes of each file:
-- cover, praise, also by, copyright, epigraph, dedication, contents, prologue, the chapters, extras at the end.
local PHLEBAS = { 820, 2596, 2135, 2078, 1127, 562, 6503, 6621, 18265, 46939, 37826, 77322, 28526, 106109, 98147,
    13767, 113351, 107677, 24228, 71250, 54116, 18711, 73581, 81536, 105120, 5344, 1159, 4793, 3712, 10717, 7696,
    2649, 708, 1515, 817, 17196, 557, 4736 }

local phlebas, reads = book(PHLEBAS)
check("the reading order leaves out what is not linear", #phlebas.sections, 38)
-- The second chapter (section 10, from 1) a third of the way in: 24% when sections counted, 4% now.
check("a few pages into the second chapter", percent(phlebas:fraction(10, 0.3)), 4)
check("the prologue starts after the front matter's few bytes", percent(phlebas:fraction(8, 0)), 1)
check("the story ends before the appendices and extras", percent(phlebas:fraction(26, 1)), 95)
check("the end of the book", phlebas:fraction(38, 1), 1)
check("the start of the book", phlebas:fraction(1, 0), 0)
local before = reads()
phlebas:fraction(20, 0.5)
check("the sizes are read once", reads(), before)
-- The same number as the web's bookFraction(sectionWeights(PHLEBAS), 9, 0.3), to the last bit.
check("the same as the web", string.format("%.17g", phlebas:fraction(10, 0.3)), "0.047210800060662875")

local small = book({ 100, 300, 600 })
check("a section's start", small:fraction(2, 0), 0.1)
check("halfway through a section", small:fraction(2, 0.5), 0.25)
check("a progression out of range stays in its section", small:fraction(2, 3), 0.4)
check("no section, no place", small:fraction(4, 0), nil)
check("no section, no place (0)", small:fraction(0, 0), nil)

-- No file could be read: each section weighs the same, as before.
local none = book({ 0, 0, 0, 0 })
check("without sizes, sections count", none:fraction(2, 0.5), 0.375)
-- A missing file weighs nothing.
local missing = book({ 100, 0, 100 })
check("a missing file weighs nothing", missing:fraction(2, 0.5), 0.5)

-- What the line and the bar say: the book's progress (the page in the whole book, the book's percent)
-- or the chapter of the contents', as the options choose.
local where = { chapter_page = 9, chapter_pages = 26, percent = 4, toc_page = 3, toc_pages = 20, book_page = 31, book_pages = 612 }
check("the book's progress: its page among all the book's", (Footer.progressText(where, "book", true, true)), "Page 31 of 612 · 4%")
check("the chapter's progress", (Footer.progressText(where, "chapter", true, true)), "Page 3 of 20 · 15% of the chapter")
check("the chapter's percent alone", (Footer.progressText(where, "chapter", false, true)), "15% of the chapter")
check("nothing to say", (Footer.progressText(where, "chapter", false, false)), "")
local _, fraction = Footer.progressText(where, "chapter", false, false)
check("the chapter's bar", fraction, 0.15)
-- A book with no contents for the page: the book's progress, whatever the choice.
check("no chapter in the contents", (Footer.progressText({ chapter_page = 2, chapter_pages = 5, percent = 61 }, "chapter", true, true)),
    "Page 2 of 5 · 61%")

if failed > 0 then
    print(failed .. " failed")
    os.exit(1)
end
print("Progress passed.")
