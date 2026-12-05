--[[--
The reading line at the foot of the page, as the mockup draws it: the
chapter on the left; on the right the chapter's page ("Page 9 of 53") and how
far through the book (the web's percent); over them a thin bar of the book
read. Each shows as the reading options say (all off: no line). In the
margins the reading has. And where the reader is, as the bars say it.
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
in the chapter and its pages (the web's "Page 1 of 3"), the part of the
chapter read, and how far through the book (0 to 100, as the web rounds it).
]]
function Footer.where(ui, locator)
    local document = ui.document
    local page = document:getCurrentPage()
    local where = { page = page, title = "", chapter_page = 1, chapter_pages = 1, progression = 0, percent = 0 }
    if ui.toc then
        where.title = (ui.toc:getTocTitleByPage(page) or ""):gsub("%s+", " ")
    end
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
    return { chapter = prefs.line_chapter, pages = prefs.line_pages, percent = prefs.line_percent, bar = prefs.line_bar }
end

function Footer:paint(bb)
    local shows = Footer.shows()
    if not (shows.chapter or shows.pages or shows.percent or shows.bar) then
        return
    end
    local where = Footer.where(self.ui, self.locator)
    local p = Theme.palette()
    local w, h = Screen:getWidth(), Screen:getHeight()
    local face = Theme.face(Theme.SANS, 12.5)
    local side = Footer.side()
    local baseline = h - S(15)
    local parts = {}
    if shows.pages then
        parts[#parts + 1] = I18n.t("reader.page", { page = where.chapter_page, pages = where.chapter_pages })
    end
    if shows.percent then
        parts[#parts + 1] = I18n.t("reader.percent", { percent = where.percent })
    end
    local right = table.concat(parts, " · ")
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
        Theme.rect(bb, side, by, math.floor(bw * where.percent / 100), bh, p.brass)
    end
end

return Footer
