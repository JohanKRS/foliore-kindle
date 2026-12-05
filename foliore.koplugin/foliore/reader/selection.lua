--[[--
The menu for a passage selected in the reader, as the web's: a pill in the
ink's colour under the passage (above it when there is no room), pointing at
it, with Ask the AI (with the AI's key for the reader) and Search the book.
A tap anywhere else closes it and lets the passage go. It takes the place of
KOReader's own menu for a selection (main.lua).
]]
local Device = require("device")
local Geom = require("ui/geometry")
local GestureRange = require("ui/gesturerange")
local InputContainer = require("ui/widget/container/inputcontainer")
local Theme = require("foliore/theme")
local UIManager = require("ui/uimanager")
local Refresh = require("foliore/ui/refresh")
local Screen = Device.screen

local S = Theme.S

local HEIGHT, GAP, ARROW, ICON = 46, 12, 7, 22

local Selection = InputContainer:extend{
    name = "foliore_selection",
}

--[[--
Selection:new{ boxes (the passage's boxes on the screen), items = { { icon,
label, action } }, onDismiss (a tap elsewhere: the passage goes) }.
]]
function Selection:init()
    local sw, sh = Screen:getWidth(), Screen:getHeight()
    self.dimen = Geom:new{ x = 0, y = 0, w = sw, h = sh }
    self.face = Theme.face(Theme.SANS_BOLD, 16)
    local width = 0
    self.parts = {}
    for _, item in ipairs(self.items) do
        local w = S(16) + S(ICON) + S(9) + Theme.textWidth(item.label, self.face) + S(20)
        self.parts[#self.parts + 1] = { item = item, w = w }
        width = width + w
    end
    local passage = Geom.boundingBox(self.boxes) or Geom:new{ x = 0, y = math.floor(sh / 2), w = sw, h = 0 }
    local h = S(HEIGHT)
    local middle = passage.x + math.floor(passage.w / 2)
    local x = math.max(S(12), math.min(sw - S(12) - width, middle - math.floor(width / 2)))
    local y = passage.y + passage.h + S(GAP)
    self.below = true
    if y + h > sh - S(12) then
        y = passage.y - S(GAP) - h
        self.below = false
        if y < S(12) then
            y = math.floor((sh - h) / 2)
        end
    end
    self.box = Geom:new{ x = x, y = y, w = width, h = h }
    self.arrow = math.max(x + h / 2, math.min(x + width - h / 2, middle))
    -- What is redrawn: the pill and its point.
    self.area = Geom:new{ x = x, y = y - S(ARROW), w = width, h = h + 2 * S(ARROW) }
    if Device:isTouchDevice() then
        local everywhere = { GestureRange:new{ ges = "tap", range = self.dimen } }
        self.ges_events = {
            TapSelection = everywhere,
            SwipeSelection = { GestureRange:new{ ges = "swipe", range = self.dimen } },
            HoldSelection = { GestureRange:new{ ges = "hold", range = self.dimen } },
        }
    end
end

function Selection:paintTo(bb)
    local p = Theme.palette()
    local box = self.box
    Theme.roundRect(bb, box.x, box.y, box.w, box.h, p.ink, math.floor(box.h / 2))
    -- The point, toward the passage.
    local a = S(ARROW)
    local ax = math.floor(self.arrow)
    for i = 0, a do
        local y = self.below and (box.y - a + i) or (box.y + box.h + a - i - 1)
        Theme.rect(bb, ax - i, y, 2 * i + 1, 1, p.ink)
    end
    local x = box.x
    for index, part in ipairs(self.parts) do
        if index > 1 then
            Theme.rect(bb, x, box.y + S(10), math.max(1, S(1)), box.h - S(20), p.muted)
        end
        local item = part.item
        local icon_y = box.y + math.floor((box.h - S(ICON)) / 2)
        Theme.paintIcon(bb, item.icon, x + S(16), icon_y, S(ICON), item.icon == "auto-awesome" and p.hex.spark or p.hex.bg)
        Theme.text(bb, x + S(16) + S(ICON) + S(9), box.y + math.floor(box.h / 2) + S(6), item.label, self.face, p.bg)
        part.x = x
        x = x + part.w
    end
end

function Selection:onTapSelection(_, ges)
    local box, pos = self.box, ges.pos
    if pos.y >= box.y - S(6) and pos.y < box.y + box.h + S(6) then
        for _, part in ipairs(self.parts) do
            if part.x and pos.x >= part.x and pos.x < part.x + part.w then
                self:close()
                part.item.action()
                return true
            end
        end
    end
    self:dismiss()
    return true
end

function Selection:onSwipeSelection()
    self:dismiss()
    return true
end

function Selection:onHoldSelection()
    self:dismiss()
    return true
end

--- Closes the menu and lets the passage go.
function Selection:dismiss()
    self:close()
    if self.onDismiss then
        self.onDismiss()
    end
end

function Selection:close()
    if self.closed then
        return
    end
    self.closed = true
    UIManager:close(self, Refresh.WINDOW, self.area)
end

function Selection:show()
    UIManager:show(self, "ui", self.area)
    return self
end

return Selection
