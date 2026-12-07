--[[--
The light, in the reader: a small window under the bar on top (as the Tт
options), with the light's slider and, where the Kindle has it, its warmth's,
each beside its icon, the same sliders as in the account's window. A tap
outside closes it, and goes on to the bars.
]]
local Account = require("foliore/ui/account")
local Device = require("device")
local Geom = require("ui/geometry")
local GestureRange = require("ui/gesturerange")
local Theme = require("foliore/theme")
local Screen = Device.screen

local S = Theme.S

-- A slider's row, and the window's room above and under its rows, in the mockups' units.
local ROW = 58
local PAD = 10

local Light = Account:extend{
    name = "foliore_reader_light",
}

--- Light:new{ onOutside, onClose }.
function Light:init()
    local w, h = Screen:getWidth(), Screen:getHeight()
    self.dimen = Geom:new{ x = 0, y = 0, w = w, h = h }
    local items = { { kind = "slider", key = "light", icon = "light", height = S(ROW) } }
    if Device:hasNaturalLight() then
        items[2] = { kind = "slider", key = "warmth", icon = "warm-light", height = S(ROW) }
    end
    self.items = items
    local bw = math.min(S(440), w - S(16))
    -- Under the top bar, as far from its line as the Tт options.
    self.box = Geom:new{ x = w - S(8) - bw, y = S(60) + S(12), w = bw, h = S(PAD) + S(ROW) * #items }
    if Device:isTouchDevice() then
        self.ges_events = {
            TapAccount = { GestureRange:new{ ges = "tap", range = self.dimen } },
            PanAccount = { GestureRange:new{ ges = "pan", range = self.dimen } },
            PanReleaseAccount = { GestureRange:new{ ges = "pan_release", range = self.dimen } },
            -- A finger that rests on the knob before sliding holds, then pans.
            HoldAccount = { GestureRange:new{ ges = "hold", range = self.dimen } },
            HoldPanAccount = { GestureRange:new{ ges = "hold_pan", range = self.dimen } },
            HoldReleaseAccount = { GestureRange:new{ ges = "hold_release", range = self.dimen } },
            SwipeAccount = { GestureRange:new{ ges = "swipe", range = self.dimen } },
        }
    end
end

--- A slider's track, beside its icon, in the middle of its row.
function Light:track(y)
    local box = self.box
    return box.x + S(62), box.x + box.w - S(26), y + math.floor(S(ROW) / 2) - S(4)
end

--- A tap outside closes it, and goes on to the bars (another button, the page).
function Light:onTapAccount(arg, ges)
    if not ges.pos:intersectWith(self.box) then
        self:close()
        if self.onOutside then
            self.onOutside(ges)
        end
        return true
    end
    return Account.onTapAccount(self, arg, ges)
end

return Light
