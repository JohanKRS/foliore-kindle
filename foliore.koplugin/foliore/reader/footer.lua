--[[--
The reading line at the foot of the page, as the mockup draws it: the
chapter on the left; on the right the page in the whole book ("Page 31 of
612") and how far through it (the web's percent); over them a thin bar of
the book read. Each shows as the reading options say (all off: no line). Or,
as the options say or a tap on the line swaps, the page, the percent and the
bar of the chapter of the contents ("… of the chapter"). In the margins the
reading has. And where the reader is, as the bars say it.
]]
local Device = require("device")
local I18n = require("foliore/i18n")
local Theme = require("foliore/theme")
local Typography = require("foliore/reader/typography")
local logger = require("logger")
local Screen = Device.screen

local S = Theme.S

local Footer = {}
Footer.__index = Footer

local NAME = "foliore_footer"

--[[--
Where the reader (its ReaderUI) is: the page, the chapter's title, the page
in the whole book and its pages, the page in the chapter and its pages (the
web's "Page 1 of 3"), the part of the chapter read, and how far through the
book (0 to 100, as the web rounds it).
]]
function Footer.where(ui, locator, opts)
    local document = ui.document
    local page = document:getCurrentPage()
    -- The page in the whole book, as the engine lays it out now (its count changes with the type's size).
    local where = { page = page, title = "", chapter_page = 1, chapter_pages = 1, progression = 0, percent = 0,
        book_page = page, book_pages = math.max(page, document:getPageCount() or 1) }
    local need_title = not opts or opts.chapter
    local need_toc = not opts or (opts.scope == "chapter" and (opts.pages or opts.percent or opts.bar))
    if ui.toc and (need_title or need_toc) then
        if need_title then
            where.title = (ui.toc:getTocTitleByPage(page) or ""):gsub("%s+", " ")
        end
        if need_toc then
            -- The chapter of the contents the page is in, as KOReader counts it: its page and its pages.
            local done, count = ui.toc:getChapterPagesDone(page), ui.toc:getChapterPageCount(page)
            if done and count and count > 0 then
                where.toc_page, where.toc_pages = math.min(done + 1, count), count
            end
        end
    end
    local need_progress = not opts or opts.pages or opts.percent or opts.bar
    local need_section = need_progress and (not opts or opts.scope ~= "chapter" or not where.toc_pages)
    if need_section then
        local section = locator and locator:at(page)
        if section then
            where.first, where.last = section.first, section.last
            where.chapter_page = page - section.first + 1
            where.chapter_pages = section.last - section.first + 1
            where.progression = section.progression
            if section.fraction then
                where.percent = math.max(0, math.min(100, math.floor(section.fraction * 100)))
            end
        else
            local pages = document:getPageCount()
            where.first, where.last = 1, pages
            where.chapter_page, where.chapter_pages = page, pages
            where.progression = pages > 1 and (page - 1) / (pages - 1) or 1
            where.percent = math.floor(where.progression * 100)
        end
    end
    return where
end

--- The side margin of the text now, in pixels.
function Footer.side()
    local margins = Typography.margins(Typography.prefs())
    return Screen:scaleBySize(margins[1])
end

--- Starts the line under the book open in the reader (its ReaderUI).
function Footer.attach(ui, locator)
    local o = setmetatable({ ui = ui, locator = locator }, Footer)
    ui.view:registerViewModule(NAME, o)
    return o
end

function Footer:detach()
    self.ui.view.view_modules[NAME] = nil
end

function Footer:paintTo(bb)
    local ok, err = pcall(self.paint, self, bb)
    if not ok then
        logger.warn("Foliore: the reading line could not be painted", err)
    end
end

--- What the line shows, as the reading options set it.
function Footer.shows()
    local prefs = Typography.prefs()
    return { chapter = prefs.line_chapter, pages = prefs.line_pages, percent = prefs.line_percent, bar = prefs.line_bar,
        scope = prefs.line_scope }
end

--[[--
The progress, as the options count it: the page, its pages and how far (0 to
1), of the whole book (its page among all the book's pages, and the book's
percent, as the web's) or, with scope "chapter", of the chapter of the
contents; and whether it is the chapter's.
]]
function Footer.progress(where, scope)
    if scope == "chapter" and where.toc_pages then
        return where.toc_page, where.toc_pages, where.toc_page / where.toc_pages, true
    end
    return where.book_page or where.chapter_page, where.book_pages or where.chapter_pages, where.percent / 100, false
end

--[[--
The progress in words, with the page, the percent or both: "Page 31 of 612 ·
4%", or the chapter's "Page 3 of 20 · 15% of the chapter". The reading line
and the reader's bar say it the same way. Also how far (0 to 1), for a bar.
]]
function Footer.progressText(where, scope, pages, percent)
    local page, count, fraction, chapter = Footer.progress(where, scope)
    local parts = {}
    if pages then
        parts[#parts + 1] = I18n.t("reader.page", { page = page, pages = count })
    end
    if percent then
        parts[#parts + 1] = I18n.t("reader.percent", { percent = math.floor(fraction * 100) })
    end
    local text = table.concat(parts, " · ")
    if chapter and text ~= "" then
        text = I18n.t("reader.ofChapter", { text = text })
    end
    return text, fraction
end

--- Whether the line shows anything (a tap on it swaps the book's progress and the chapter's).
function Footer.showing()
    local shows = Footer.shows()
    return shows.chapter or shows.pages or shows.percent or shows.bar
end

--- The foot of the screen the line stands in, for a tap on it (its height, from the bottom).
function Footer.height()
    return S(54)
end

function Footer:paint(bb)
    local shows = Footer.shows()
    if not (shows.chapter or shows.pages or shows.percent or shows.bar) then
        return
    end
    local where = Footer.where(self.ui, self.locator, shows)
    local p = Theme.palette()
    local w, h = Screen:getWidth(), Screen:getHeight()
    local face = Theme.face(Theme.SANS, 12.5)
    local side = Footer.side()
    local baseline = h - S(15)
    -- The book's progress, as the web's; or the chapter's (the page shown counted through).
    local right, fraction = Footer.progressText(where, shows.scope, shows.pages, shows.percent)
    local right_w = right ~= "" and Theme.textWidth(right, face) or 0
    if right ~= "" then
        Theme.text(bb, w - side - right_w, baseline, right, face, p.muted)
    end
    if shows.chapter then
        Theme.text(bb, side, baseline, where.title, face, p.muted, w - 2 * side - right_w - S(24))
    end
    if shows.bar then
        local text = shows.chapter or right ~= ""
        local by = text and baseline - S(24) or h - S(20)
        local bh = math.max(2, S(2))
        local bw = w - 2 * side
        Theme.rect(bb, side, by, bw, bh, p.track)
        Theme.rect(bb, side, by, math.floor(bw * fraction), bh, p.brass)
    end
end

return Footer
