--[[--
The book's contents, as the web's reader lists them: the chapters, indented
by their level, the one being read marked. A tap goes to the chapter.
]]
local Event = require("ui/event")
local I18n = require("foliore/i18n")
local Panel = require("foliore/reader/panel")
local Theme = require("foliore/theme")

local S = Theme.S

local Contents = Panel:extend{
    name = "foliore_contents",
    anchor = "bottom-left",
    fit = true,
}

--- Contents:new{ ui (the ReaderUI), onGo, onClose }.
function Contents:prepare()
    local toc = self.ui.toc
    toc:fillToc()
    local page = self.ui.document:getCurrentPage()
    self.current = toc:getTocIndexByPage(page)
    self.empty = nil
    self:build()
    if self.current then
        self:reveal(self.current)
    end
end

function Contents:build()
    local face = Theme.face(Theme.SANS, 15)
    local bold = Theme.face(Theme.SANS_BOLD, 15)
    local line_h = S(21)
    local width = self.box.w - S(40)
    self.list = {}
    for i, entry in ipairs(self.ui.toc.toc or {}) do
        local indent = S(16) * math.max(0, math.min(4, (entry.depth or 1) - 1))
        local current = i == self.current
        local f = current and bold or face
        local title = (entry.title or ""):gsub("%s+", " "):gsub("^ ", "")
        if title == "" then
            title = "—"
        end
        local lines = Theme.wrap(title, f, width - indent, 2)
        local page = entry.page
        self.list[#self.list + 1] = {
            height = S(24) + #lines * line_h,
            paint = function(bb, p, x, y, w)
                if current then
                    Theme.rect(bb, x + S(8), y + S(10), math.max(2, S(3)), #lines * line_h + S(4), p.brass)
                end
                local ty = y + S(12) + S(16)
                for _, text in ipairs(lines) do
                    Theme.text(bb, x + S(20) + indent, ty, text, f, current and p.brass_ink or p.ink)
                    ty = ty + line_h
                end
            end,
            action = function()
                self:go(page)
            end,
        }
    end
    if #self.list == 0 then
        self.empty = I18n.t("reader.noContents")
    end
end

function Contents:header(bb, p, box)
    return self:title(bb, p, box, I18n.t("reader.contents"))
end

function Contents:rows()
    return self.list
end

function Contents:go(page)
    self:close()
    if page and page ~= self.ui.document:getCurrentPage() then
        self.ui.link:addCurrentLocationToStack()
        self.ui:handleEvent(Event:new("GotoPage", page))
    end
    if self.onGo then
        self.onGo()
    end
end

return Contents
