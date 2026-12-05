--[[--
A small window over the page, by the button that opens it (as the Tт
options), for the contents, the bookmarks and the search: a row on top (its
title, or the search's field) and a list that scrolls by the finger. A tap
outside closes it.

A panel says where it opens (anchor: "top-right", "bottom-left" or
"bottom-right"), the most it is tall (max_h, in the mockups' pixels), and
whether it fits what it lists (fit, at least min_h), its top row head_h tall.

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
local Refresh = require("foliore/ui/refresh")
local Screen = Device.screen

local S = Theme.S

local Panel = Base:extend{
    name = "foliore_reader_panel",
    covers_fullscreen = false,
}

Panel.anchor = "bottom-right"
Panel.max_h = 600
Panel.min_h = 150
Panel.head_h = 52

-- The reader's bars (reader/controls.lua): the window opens between them, as far
-- from their lines as the bottom bar's words are from its own (never a thicker line).
local TOP_BAR, BOTTOM_BAR, GAP = 60, 89, 12

--- Where the window is: by its button, as tall as it may be (or as its list, when it fits it).
function Panel:place()
    local w, h = Screen:getWidth(), Screen:getHeight()
    local cw = math.min(S(440), w - S(16))
    local top, bottom = S(TOP_BAR) + S(GAP), h - S(BOTTOM_BAR) - S(GAP)
    local most = math.min(S(self.max_h), bottom - top)
    local ch = most
    if self.fit and self.list then
        local content = 0
        for _, row in ipairs(self:rows() or {}) do
            content = content + row.height
        end
        if content == 0 then
            content = S(96)
        end
        ch = math.max(math.min(S(self.min_h), most), math.min(most, S(self.head_h) + content + S(12)))
    end
    local x = self.anchor:match("left$") and S(8) or w - S(8) - cw
    local y = self.anchor:match("^top") and top or bottom - ch
    self.box = Geom:new{ x = x, y = y, w = cw, h = ch }
end

function Panel:setup()
    self:place()
    if self.prepare then
        self:prepare()
    end
    if self.fit then
        local offset = self.offset
        self:place()
        self.offset = offset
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
    Theme.text(bb, box.x + S(22), box.y + S(38), text, Theme.face(Theme.SERIF_BOLD, 26), p.ink, box.w - S(44))
    return S(56)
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
    local before = self.box
    if self.fit then
        self:place()
    end
    if before.h ~= self.box.h or before.y ~= self.box.y then
        -- Smaller or taller: the page under it shows again where it was.
        UIManager:setDirty("all", "ui", before:combine(self.box))
    else
        UIManager:setDirty(self, "ui", self.box)
    end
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
    UIManager:close(self, Refresh.WINDOW, self.box)
    if self.onClose then
        self.onClose()
    end
end

return Panel
