--[[--
The account's window, over its tab in the bottom bar (mockup 10): the
account, Sync now, the Wi-Fi, the light and its warmth (where the Kindle has
them), the statistics and the settings. A tap anywhere else closes it.
]]
local Device = require("device")
local Chrome = require("foliore/ui/chrome")
local Geom = require("ui/geometry")
local GestureRange = require("ui/gesturerange")
local I18n = require("foliore/i18n")
local InputContainer = require("ui/widget/container/inputcontainer")
local Store = require("foliore/store")
local Theme = require("foliore/theme")
local UIManager = require("ui/uimanager")
local logger = require("logger")
local Screen = Device.screen

local S = Theme.S

local ROW = 52
local LABEL = 40
local SLIDER = 38

local Account = InputContainer:extend{
    name = "foliore_account",
}

local function powerd()
    return Device:getPowerDevice()
end

local function hasLight()
    return Device:hasFrontlight()
end

local function hasWarmth()
    return Device:hasNaturalLight()
end

local function hasWifi()
    return Device:hasWifiToggle()
end

local function network()
    local ok, NetworkMgr = pcall(require, "ui/network/manager")
    return ok and NetworkMgr or nil
end

--- Account:new{ onSync, onStats, onSettings, onClose }.
function Account:init()
    local w, h = Screen:getWidth(), Screen:getHeight()
    self.dimen = Geom:new{ x = 0, y = 0, w = w, h = h }
    -- What it holds, from the top: each { kind, height, ... }.
    local items = {
        { kind = "who", height = S(60) },
        { kind = "line", height = S(9) },
        { kind = "row", icon = "sync", label = I18n.t("account.sync"), action = self.onSync },
    }
    if hasWifi() then
        items[#items + 1] = { kind = "row", icon = "wifi", label = I18n.t("account.wifi"), toggle = "wifi" }
    end
    if hasLight() then
        items[#items + 1] = { kind = "label", icon = "light", label = I18n.t("account.light") }
        items[#items + 1] = { kind = "slider", key = "light" }
    end
    if hasWarmth() then
        items[#items + 1] = { kind = "label", icon = "warm-light", label = I18n.t("account.warmth") }
        items[#items + 1] = { kind = "slider", key = "warmth" }
    end
    items[#items + 1] = { kind = "line", height = S(9) }
    items[#items + 1] = { kind = "row", icon = "insights", label = I18n.t("account.stats"), action = self.onStats }
    items[#items + 1] = { kind = "row", icon = "settings", label = I18n.t("account.settings"), action = self.onSettings }
    local height = S(6)
    for _, item in ipairs(items) do
        item.height = item.height or (item.kind == "row" and S(ROW) or item.kind == "label" and S(LABEL) or S(SLIDER))
        height = height + item.height
    end
    self.items = items
    local bw = math.min(S(330), w - S(24))
    self.box = Geom:new{ x = w - S(26) - bw, y = h - S(Chrome.BAR) - S(12) - height, w = bw, h = height }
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

--- A slider's value now, from 0 to 1.
function Account:value(key)
    local pd = powerd()
    if key == "light" then
        local span = pd.fl_max - pd.fl_min
        local now = pd:isFrontlightOn() and pd:frontlightIntensity() or pd.fl_min
        return span > 0 and (now - pd.fl_min) / span or 0
    end
    return (pd:frontlightWarmth() or 0) / 100
end

--- Sets a slider to a value from 0 to 1.
function Account:set(key, fraction)
    fraction = math.max(0, math.min(1, fraction))
    local pd = powerd()
    local ok, err = pcall(function()
        if key == "light" then
            local level = pd.fl_min + math.floor((pd.fl_max - pd.fl_min) * fraction + 0.5)
            if level <= pd.fl_min then
                pd:turnOffFrontlight()
            else
                if not pd:isFrontlightOn() then
                    pd:turnOnFrontlight()
                end
                pd:setIntensity(level)
            end
        else
            pd:setWarmth(math.floor(100 * fraction + 0.5))
        end
    end)
    if not ok then
        logger.warn("Foliore: the light could not be set", key, err)
    end
end

function Account:wifiOn()
    local NetworkMgr = network()
    return NetworkMgr and NetworkMgr:isWifiOn() or false
end

function Account:toggleWifi()
    local NetworkMgr = network()
    if not NetworkMgr then
        return
    end
    local function done()
        UIManager:setDirty(self, "ui", self.box)
    end
    if self:wifiOn() then
        NetworkMgr:toggleWifiOff(done, true)
    else
        NetworkMgr:toggleWifiOn(done, nil, true)
    end
end

--- The slider's track, in a slider's row at y.
function Account:track(y)
    local box = self.box
    return box.x + S(58), box.x + box.w - S(26), y + math.floor(S(SLIDER) / 2) - S(6)
end

--- The battery, ending at right on the line at cy: "78%" and its outline,
--- with a bolt while it charges. Returns where it starts.
function Account:paintBattery(bb, right, cy)
    if not Device:hasBattery() then
        return right
    end
    local pd = powerd()
    local ok, level = pcall(pd.getCapacity, pd)
    if not ok or type(level) ~= "number" then
        return right
    end
    level = math.max(0, math.min(100, math.floor(level + 0.5)))
    local charging = select(2, pcall(pd.isCharging, pd)) == true
    local p = Theme.palette()
    local w, h, nub, line = S(25), S(13), S(2), math.max(1, S(1.5))
    local x, y = right - nub - w, cy - math.floor(h / 2)
    Theme.border(bb, x, y, w, h, line, p.ink, S(3))
    Theme.rect(bb, x + w, cy - S(3), nub, S(6), p.ink)
    local pad = line + math.max(1, S(1.5))
    Theme.rect(bb, x + pad, y + pad, math.floor((w - 2 * pad) * level / 100 + 0.5), h - 2 * pad, p.ink)
    local face = Theme.face(Theme.SANS, 15)
    local text = I18n.t("reader.percent", { percent = level })
    local tx = x - S(8) - Theme.textWidth(text, face)
    Theme.text(bb, tx, cy + S(5), text, face, p.muted)
    if charging then
        local icon = S(18)
        tx = tx - S(2) - icon
        Theme.paintIcon(bb, "charging", tx, cy - math.floor(icon / 2), icon, p.hex.muted)
    end
    return tx
end

function Account:paintTo(bb)
    local ok, err = xpcall(self.paint, debug.traceback, self, bb)
    if not ok then
        logger.err("Foliore: painting the account's window failed:", err)
    end
end

function Account:paint(bb)
    local p = Theme.palette()
    local box = self.box
    Theme.roundRect(bb, box.x, box.y, box.w, box.h, p.bg, S(10))
    Theme.border(bb, box.x, box.y, box.w, box.h, math.max(1, S(1.5)), p.ink, S(10))
    local face = Theme.face(Theme.SANS, 16)
    local bold = Theme.face(Theme.SANS_BOLD, 16)
    local icon = S(24)
    local left = box.x + S(18)
    local text_x = left + icon + S(16)
    local y = box.y + S(3)
    self.places = {}
    for _, item in ipairs(self.items) do
        local hgt = item.height
        if item.kind == "who" then
            local size = S(34)
            Chrome.avatar(bb, left - S(4), y + math.floor((hgt - size) / 2), size)
            local right = self:paintBattery(bb, box.x + box.w - S(18), y + math.floor(hgt / 2))
            local account = Store.get("account")
            Theme.text(bb, text_x, y + math.floor(hgt / 2) + S(6), account and account.username or "", bold, p.ink,
                right - text_x - S(16))
        elseif item.kind == "line" then
            Theme.rect(bb, box.x + S(1), y + math.floor(hgt / 2), box.w - S(2), math.max(1, S(1)), p.line)
        elseif item.kind == "row" or item.kind == "label" then
            Theme.paintIcon(bb, item.icon, left, y + math.floor((hgt - icon) / 2), icon, p.hex.ink)
            Theme.text(bb, text_x, y + math.floor(hgt / 2) + S(6), item.label, face, p.ink, box.x + box.w - text_x - S(80))
            if item.toggle == "wifi" then
                local tw, th = S(44), S(24)
                local tx, ty = box.x + box.w - S(18) - tw, y + math.floor((hgt - th) / 2)
                if self:wifiOn() then
                    Theme.roundRect(bb, tx, ty, tw, th, p.brass, math.floor(th / 2))
                    Theme.circle(bb, tx + tw - math.floor(th / 2), ty + math.floor(th / 2), S(9), p.bg)
                else
                    Theme.roundRect(bb, tx, ty, tw, th, p.track, math.floor(th / 2))
                    Theme.circle(bb, tx + math.floor(th / 2), ty + math.floor(th / 2), S(9), p.bg)
                end
            end
            if item.kind == "row" then
                self.places[#self.places + 1] = { y = y, h = hgt, item = item }
            end
        elseif item.kind == "slider" then
            local x0, x1, ty = self:track(y)
            local value = self.dragging and self.dragging.key == item.key and self.dragging.value or self:value(item.key)
            local knob = x0 + math.floor((x1 - x0) * value + 0.5)
            Theme.roundRect(bb, x0, ty + S(4), x1 - x0, S(5), p.track, S(2))
            Theme.roundRect(bb, x0, ty + S(4), knob - x0, S(5), p.brass, S(2))
            Theme.circle(bb, knob, ty + S(6), S(10.5), p.brass)
            self.places[#self.places + 1] = { y = y, h = hgt, item = item, x0 = x0, x1 = x1 }
        end
        y = y + hgt
    end
end

function Account:placeAt(pos)
    for _, place in ipairs(self.places or {}) do
        if pos.y >= place.y and pos.y < place.y + place.h then
            return place
        end
    end
end

local function fractionAt(place, x)
    return (x - place.x0) / math.max(1, place.x1 - place.x0)
end

--- Repaints a slider's row. The light's colour does not survive the fast
--- black-and-white refresh, so a slider always refreshes as ui.
function Account:refreshRow(place)
    UIManager:setDirty(self, "ui", Geom:new{ x = self.box.x, y = place.y, w = self.box.w, h = place.h })
end

--- Moves a slider to x: the knob follows the finger and the light changes
--- with it, once per step of the light.
function Account:slide(place, x)
    local key = place.item.key
    local value = math.max(0, math.min(1, fractionAt(place, x)))
    self.dragging = { key = key, value = value, place = place }
    local step = math.floor(value * 24 + 0.5)
    if self.applied ~= key .. step then
        self.applied = key .. step
        self:set(key, value)
    end
    self:refreshRow(place)
end

--- Ends a slide where the finger left it; the knob then shows the light's own value.
function Account:endSlide(x)
    local dragging = self.dragging
    if not dragging then
        return
    end
    if x then
        self:slide(dragging.place, x)
    end
    self:set(dragging.key, self.dragging.value)
    self.dragging, self.applied = nil, nil
    self:refreshRow(dragging.place)
end

function Account:onTapAccount(_, ges)
    local pos = ges.pos
    if not pos:intersectWith(self.box) then
        self:close()
        return true
    end
    local place = self:placeAt(pos)
    if not place then
        return true
    end
    local item = place.item
    if item.kind == "slider" then
        self:slide(place, pos.x)
        self:endSlide()
    elseif item.toggle == "wifi" then
        self:toggleWifi()
    elseif item.action then
        self:close()
        item.action()
    end
    return true
end

function Account:onPanAccount(_, ges)
    local place = self.dragging and self.dragging.place or self:placeAt(ges.start_pos or ges.pos)
    if place and place.item.kind == "slider" then
        self:slide(place, ges.pos.x)
    end
    return true
end

function Account:onPanReleaseAccount(_, ges)
    self:endSlide(ges and ges.pos and ges.pos.x)
    return true
end

function Account:onHoldAccount(_, ges)
    local place = self:placeAt(ges.pos)
    if place and place.item.kind == "slider" then
        self:slide(place, ges.pos.x)
    end
    return true
end

function Account:onHoldPanAccount(_, ges)
    return self:onPanAccount(_, ges)
end

function Account:onHoldReleaseAccount(_, ges)
    return self:onPanReleaseAccount(_, ges)
end

function Account:onSwipeAccount(_, ges)
    if not ges.pos:intersectWith(self.box) then
        self:close()
        return true
    end
    -- A quick slide along a slider sets it where the finger left it.
    local place = self.dragging and self.dragging.place or self:placeAt(ges.pos)
    if place and place.item.kind == "slider" and ges.end_pos then
        self.dragging = self.dragging or { key = place.item.key, value = 0, place = place }
        self:endSlide(ges.end_pos.x)
    else
        self.dragging, self.applied = nil, nil
    end
    return true
end

function Account:show()
    UIManager:show(self, "ui", self.box)
    return self
end

function Account:close()
    if self.closed then
        return
    end
    self.closed = true
    UIManager:close(self, "ui", self.box)
    if self.onClose then
        self.onClose()
    end
end

return Account
