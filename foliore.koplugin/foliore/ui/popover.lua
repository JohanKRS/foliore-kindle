--[[--
A small window that opens under the button that opens it (or above it, near
the foot of the screen), as on the upright tablet: a list of choices, each
with its icon. A tap on a choice does it; a tap anywhere else closes it.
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

local Popover = InputContainer:extend{
    name = "foliore_popover",
}

--[[--
Popover:new{ anchor = Geom (the button), items = { { icon, label, color (a
palette name), action } }, width (in pixels), align = "right" or "left" }.
]]
function Popover:init()
    local sw, sh = Screen:getWidth(), Screen:getHeight()
    self.dimen = Geom:new{ x = 0, y = 0, w = sw, h = sh }
    local width = self.width or S(300)
    local row = S(56)
    local height = #self.items * row + S(12)
    local anchor = self.anchor
    local x
    if self.align == "left" then
        x = anchor.x
    elseif self.align == "center" then
        x = anchor.x + math.floor((anchor.w - width) / 2)
    else
        x = anchor.x + anchor.w - width
    end
    x = math.max(S(12), math.min(sw - S(12) - width, x))
    local y = anchor.y + anchor.h + S(6)
    if y + height > sh - S(12) then
        y = anchor.y - S(6) - height
    end
    self.box = Geom:new{ x = x, y = y, w = width, h = height }
    self.row = row
    if Device:isTouchDevice() then
        self.ges_events = {
            TapPopover = { GestureRange:new{ ges = "tap", range = self.dimen } },
        }
    end
end

function Popover:paintTo(bb)
    local p = Theme.palette()
    local box = self.box
    Theme.rect(bb, box.x, box.y, box.w, box.h, p.bg)
    Theme.border(bb, box.x, box.y, box.w, box.h, math.max(1, S(1.5)), p.ink, S(10))
    local face = Theme.face(Theme.SANS, 17)
    local y = box.y + S(6)
    for _, item in ipairs(self.items) do
        local color = item.color and p[item.color] or p.ink
        local hex = item.color and p.hex[item.color] or p.hex.ink
        local x = box.x + S(18)
        if item.icon then
            Theme.paintIcon(bb, item.icon, x, y + math.floor((self.row - S(24)) / 2), S(24), hex)
            x = x + S(24) + S(16)
        end
        Theme.text(bb, x, y + math.floor(self.row / 2) + S(6), item.label, face, color, box.x + box.w - x - S(14))
        y = y + self.row
    end
end

function Popover:onTapPopover(_, ges)
    local box = self.box
    local pos = ges.pos
    self:close()
    if pos.x >= box.x and pos.x < box.x + box.w and pos.y >= box.y + S(6) and pos.y < box.y + box.h - S(6) then
        local item = self.items[math.floor((pos.y - box.y - S(6)) / self.row) + 1]
        if item and item.action then
            item.action()
        end
    end
    return true
end

function Popover:close()
    UIManager:close(self, Refresh.WINDOW, self.box)
end

function Popover:show()
    UIManager:show(self, "ui", self.box)
    return self
end

return Popover
