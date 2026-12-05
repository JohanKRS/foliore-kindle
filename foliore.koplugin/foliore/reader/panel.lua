--[[--
A window over the page, between the reader's bars, for the contents, the
bookmarks and the search: a row on top (its title, or the search's field)
and a list that scrolls by the finger. A tap outside closes it.

A tap outside goes on to onOutside(ges), when given, once the panel is closed.

A panel defines header(bb, p, box), painting its top row and giving back its
height, and rows(), the list: { height, paint(bb, p, x, y, w), action, side
(an action for the row's right end, its icon painted by paint) }.
]]
local Base = require("foliore/ui/base")
local Device = require("device")
local Geom = require("ui/geometry")
local Theme = require("foliore/theme")
local UIManager = require("ui/uimanager")
local Screen = Device.screen

local S = Theme.S

local Panel = Base:extend{
    name = "foliore_reader_panel",
    covers_fullscreen = false,
}

function Panel:setup()
    local w, h = Screen:getWidth(), Screen:getHeight()
    local top, bottom = S(68), h - S(97)
    self.box = Geom:new{ x = S(8), y = top, w = w - S(16), h = bottom - top }
    if self.prepare then
        self:prepare()
    end
end

function Panel:paint(bb)
    local p = Theme.palette()
    local box = self.box
    Theme.roundRect(bb, box.x, box.y, box.w, box.h, p.bg, S(10))
    local head = self:header(bb, p, box)
    local line = math.max(1, S(1))
    Theme.rect(bb, box.x + S(1), box.y + head, box.w - S(2), line, p.line)
    local top = box.y + head + line
    local height = box.y + box.h - S(6) - top
    local rows = self:rows()
    local content = 0
    for _, row in ipairs(rows) do
        content = content + row.height
    end
    self.scroll = { top = top, height = height, content = content }
    self.offset = math.max(0, math.min(math.max(0, content - height), self.offset or 0))

    local view = bb:viewport(box.x, top, box.w, height)
    local y = -self.offset
    for _, row in ipairs(rows) do
        if y + row.height > 0 and y < height then
            row.paint(view, p, 0, y, box.w)
            local ty = math.max(top, top + y)
            local th = math.min(top + height, top + y + row.height) - ty
            if row.action then
                self:tap(box.x, ty, box.w, th, row.action)
            end
            if row.side then
                self:tap(box.x + box.w - S(60), ty, S(60), th, row.side)
            end
        end
        y = y + row.height
    end
    if #rows == 0 and self.empty then
        local face = Theme.face(Theme.SANS, 15)
        local text = self.empty
        Theme.text(bb, box.x + math.floor((box.w - Theme.textWidth(text, face)) / 2), top + S(48), text, face, p.muted, box.w - S(40))
    end
    Theme.border(bb, box.x, box.y, box.w, box.h, math.max(1, S(1.5)), p.ink, S(10))
end

--- The title of a panel, in its top row; gives back the row's height.
function Panel:title(bb, p, box, text)
    Theme.text(bb, box.x + S(20), box.y + S(34), text, Theme.face(Theme.SANS_BOLD, 17), p.ink, box.w - S(40))
    return S(52)
end

function Panel:onFolioreTap(arg, ges)
    if not ges.pos:intersectWith(self.box) then
        self:close()
        if self.onOutside then
            self.onOutside(ges)
        end
        return true
    end
    return Base.onFolioreTap(self, arg, ges)
end

--- Scrolls so that the row at index shows, a third down the list.
function Panel:reveal(index)
    local rows = self:rows()
    local y = 0
    for i = 1, index - 1 do
        y = y + (rows[i] and rows[i].height or 0)
    end
    local height = self.box.h - S(60)
    self.offset = math.max(0, y - math.floor(height / 3))
end

function Panel:refresh()
    UIManager:setDirty(self, "ui", self.box)
end

function Panel:show()
    UIManager:show(self, "ui", self.box)
    return self
end

function Panel:close()
    if self.closed then
        return
    end
    self.closed = true
    if self.onClosing then
        self:onClosing()
    end
    UIManager:close(self, "ui", self.box)
    if self.onClose then
        self.onClose()
    end
end

return Panel
