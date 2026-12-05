--[[--
The reading line at the foot of the page, as the mockup draws it: the
chapter on the left, how far through the book on the right (the web's
percent), in the margins the reading has. And where the reader is, as the
bars say it.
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

function Footer:paint(bb)
    local where = Footer.where(self.ui, self.locator)
    local p = Theme.palette()
    local w, h = Screen:getWidth(), Screen:getHeight()
    local face = Theme.face(Theme.SANS, 12.5)
    local side = Footer.side()
    local baseline = h - S(15)
    local percent = I18n.t("reader.percent", { percent = where.percent })
    local percent_w = Theme.textWidth(percent, face)
    Theme.text(bb, w - side - percent_w, baseline, percent, face, p.muted)
    Theme.text(bb, side, baseline, where.title, face, p.muted, w - 2 * side - percent_w - S(24))
end

return Footer
