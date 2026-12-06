--[[--
Searching the library: the header's pill becomes a field with the Kindle's
keyboard under the screen, and the grid follows each letter typed. The
keyboard's Enter, or a tap anywhere else, puts the keyboard away and keeps
what was found.
]]
local Device = require("device")
local Geom = require("ui/geometry")
local GestureRange = require("ui/gesturerange")
local I18n = require("foliore/i18n")
local InputContainer = require("ui/widget/container/inputcontainer")
local InputText = require("ui/widget/inputtext")
local Theme = require("foliore/theme")
local UIManager = require("ui/uimanager")
local Refresh = require("foliore/ui/refresh")
local Screen = Device.screen

local S = Theme.S
local WAIT = 0.35

local Overlay = InputContainer:extend{
    name = "foliore_search",
    -- Under the keyboard, it still hears the taps the keyboard doesn't take.
    is_always_active = true,
}

function Overlay:init()
    local w = Screen:getWidth()
    local Chrome = require("foliore/ui/chrome")
    self.dimen = Geom:new{ x = 0, y = 0, w = w, h = Screen:getHeight() }
    local x, y, pw, ph = Chrome.searchBox(w)
    self.pill = Geom:new{ x = x, y = y, w = pw, h = ph }
    self.header_bottom = S(Chrome.HEADER) + 1
    self.apply_later = function()
        if self.closed or not self.input then
            return
        end
        local kb = self.input.keyboard
        local kb_h = kb and kb:isVisible() and kb.dimen and kb.dimen.h or 0
        local region
        if kb_h > 0 then
            local h = self.dimen.h - kb_h - self.header_bottom
            if h > 0 then
                region = Geom:new{ x = 0, y = self.header_bottom, w = self.dimen.w, h = h }
            end
        end
        self.onChange(self.input:getText(), region)
    end
    self.input = InputText:new{
        text = self.text or "",
        hint = I18n.t("search.placeholder"),
        face = Theme.face(Theme.SANS, 15),
        width = self.pill.w - S(64),
        bordersize = 0,
        padding = 0,
        margin = 0,
        focused = true,
        parent = self,
        scroll = false,
        strike_callback = function()
            if self.input then
                UIManager:unschedule(self.apply_later)
                UIManager:scheduleIn(WAIT, self.apply_later)
            end
        end,
        enter_callback = function()
            self:done()
        end,
    }
    self[1] = self.input
    if Device:isTouchDevice() then
        self.ges_events = {
            TapAway = { GestureRange:new{ ges = "tap", range = self.dimen } },
        }
    end
end

function Overlay:paintTo(bb, x, y)
    local p = Theme.palette()
    local pill = self.pill
    Theme.rect(bb, pill.x, pill.y, pill.w, pill.h, p.bg)
    Theme.border(bb, pill.x, pill.y, pill.w, pill.h, math.max(1, S(1.5)), p.ink, math.floor(pill.h / 2))
    Theme.paintIcon(bb, "search", pill.x + S(16), pill.y + S(11), S(22), p.hex.ink)
    local size = self.input:getSize()
    self.input:paintTo(bb, pill.x + S(48), pill.y + math.floor((pill.h - size.h) / 2))
end

function Overlay:onTapAway(_, ges)
    if ges.pos:intersectWith(self.pill) then
        return true
    end
    self:done()
    return true
end

function Overlay:done()
    if self.closed then
        return
    end
    self.closed = true
    UIManager:unschedule(self.apply_later)
    local kb = self.input.keyboard
    local kb_region = kb and kb:isVisible() and kb.dimen
    self.onChange(self.input:getText())
    self.input:onCloseKeyboard()
    UIManager:close(self, "ui", self.pill)
    if kb_region then
        UIManager:setDirty("all", Refresh.WINDOW, kb_region)
    end
end

local Search = {}

--- Opens the search over the library's header; onChange gets the text as it is typed.
function Search.open(_, query, onChange)
    local overlay = Overlay:new{ text = query, onChange = onChange }
    UIManager:show(overlay, "ui", overlay.pill)
    overlay.input:onShowKeyboard()
    return overlay
end

return Search
