--[[--
What every Foliore screen is: the whole screen, painted by the screen itself,
with the places that answer a tap noted while it paints, and a part that
scrolls by the finger (a swipe turns a page of it, a slow drag moves it with
the finger).

A tap is a tap only where the finger came down: one that slid off its place
(a short flick, which the Kindle's panel can report as a tap) scrolls, and a
tap on what scrolls just after it scrolled, before the e-ink shows the new
page, does nothing.

A screen sets, in setup(), what it needs, and paints in paint(bb). While it
paints it calls self:tap(x, y, w, h, action) for each place that does
something, and sets self.scroll = { top, height, content } when part of it
scrolls (content: the height of what scrolls, top and height: where it shows).
]]
local Device = require("device")
local Geom = require("ui/geometry")
local GestureRange = require("ui/gesturerange")
local InputContainer = require("ui/widget/container/inputcontainer")
local UIManager = require("ui/uimanager")
local Refresh = require("foliore/ui/refresh")
local Theme = require("foliore/theme")
local logger = require("logger")
local Screen = Device.screen
local time = require("ui/time")

local S = Theme.S

-- How far a finger may slide and still tap (about 2 mm on the Kindle's screen).
local SLOP = 12
-- How long after a scroll a tap on what scrolls is taken as part of it.
local SETTLE_MS = 500

local Base = InputContainer:extend{
    name = "foliore",
    covers_fullscreen = true,
}

function Base:init()
    self.dimen = Geom:new{ x = 0, y = 0, w = Screen:getWidth(), h = Screen:getHeight() }
    self.taps = {}
    self.offset = self.offset or 0
    if Device:isTouchDevice() then
        local range = Geom:new{ x = 0, y = 0, w = Screen:getWidth(), h = Screen:getHeight() }
        self.ges_events = {
            FolioreTap = { GestureRange:new{ ges = "tap", range = range } },
            FolioreHold = { GestureRange:new{ ges = "hold", range = range } },
            FolioreSwipe = { GestureRange:new{ ges = "swipe", range = range } },
            FolioreTouch = { GestureRange:new{ ges = "touch", range = range } },
            FoliorePan = { GestureRange:new{ ges = "pan", range = range } },
            FoliorePanRelease = { GestureRange:new{ ges = "pan_release", range = range } },
            FolioreHoldPan = { GestureRange:new{ ges = "hold_pan", range = range } },
            FolioreHoldRelease = { GestureRange:new{ ges = "hold_release", range = range } },
        }
    end
    if Device:hasKeys() then
        local Input = Device.input
        self.key_events = {
            FolioreScrollDown = { { Input.group.PgFwd } },
            FolioreScrollUp = { { Input.group.PgBack } },
        }
    end
    if self.setup then
        self:setup()
    end
end

function Base:paintTo(bb, x, y)
    self.taps = {}
    self.bb = bb
    -- A screen that fails to paint says so in the log; it doesn't take KOReader down with it.
    local ok, err = xpcall(self.paint, debug.traceback, self, bb)
    if not ok then
        logger.err("Foliore: painting", self.name, "failed:", err)
    end
end

--- Notes a place that answers a tap (the last noted wins where they overlap).
function Base:tap(x, y, w, h, action, hold)
    self.taps[#self.taps + 1] = { x = x, y = y, w = w, h = h, action = action, hold = hold }
end

local function inScroll(self, y)
    local s = self.scroll
    return s and y >= s.top and y < s.top + s.height
end

local function find(taps, pos, key)
    for i = #taps, 1, -1 do
        local t = taps[i]
        if t[key] and pos.x >= t.x and pos.x < t.x + t.w and pos.y >= t.y and pos.y < t.y + t.h then
            return t
        end
    end
end

--- Whether a tap is really one: not a flick (which scrolls instead), not on a page still turning.
function Base:isTap(ges)
    local down = self.touch
    self.touch = nil
    local pos = ges.pos
    if down and inScroll(self, down.y) then
        local dx, dy = pos.x - down.x, pos.y - down.y
        if math.abs(dy) >= S(SLOP) and math.abs(dy) >= math.abs(dx) then
            -- As a swipe moves it (but no pull at the top: a slid tap shouldn't sync).
            if self:scrollBy(self:fingerStep(-dy, true)) then
                self.scrolled_at = ges.time
            end
            return false
        elseif math.abs(dx) >= S(SLOP) then
            return false
        end
    end
    if self.scrolled_at and ges.time and inScroll(self, pos.y)
            and time.to_ms(ges.time - self.scrolled_at) < SETTLE_MS then
        return false
    end
    return true
end

function Base:onFolioreTap(_, ges)
    if not self:isTap(ges) then
        return true
    end
    local t = find(self.taps, ges.pos, "action")
    if t then
        t.action(ges)
    end
    return true
end

function Base:onFolioreHold(_, ges)
    local t = find(self.taps, ges.pos, "hold")
    if t then
        t.hold(ges)
        return true
    end
    self.pan_from = inScroll(self, ges.pos.y) and ges.pos.y or nil
    return true
end

--- Repaints the screen: mode is KOReader's refresh ("ui" by default).
function Base:refresh(mode, region)
    -- Asleep (a sync of its own while the sleep screen shows): nothing to show; the wake repaints everything.
    if require("device").screen_saver_mode then
        return
    end
    UIManager:setDirty(self, mode or "ui", region)
end

--- Moves what scrolls by dy pixels (down the content when positive). Returns whether it moved.
function Base:scrollBy(dy)
    local s = self.scroll
    if not s then
        return false
    end
    local max = math.max(0, s.content - s.height)
    local offset = math.max(0, math.min(max, self.offset + dy))
    if offset ~= self.offset then
        local dir = offset > self.offset and 1 or -1
        self.offset = offset
        self:onScrolled(dir)
        self.scrolls = (self.scrolls or 0) + 1
        -- UIManager already promotes every FULL_REFRESH_COUNT "partial" refresh to a flash;
        -- only flash manually here when Refresh.SCROLL is not auto-promoted, avoiding back-to-back flashes.
        local mode = Refresh.SCROLL
        local rate = UIManager.FULL_REFRESH_COUNT or 0
        local auto_flash = mode == "partial" and rate > 0 and rate <= Refresh.FLASH_EVERY
        if not auto_flash and self.scrolls % Refresh.FLASH_EVERY == 0 then
            mode = Refresh.FLASH
            UIManager.refresh_count = 0
        end
        self:scrollRefresh(mode, Geom:new{ x = 0, y = s.top, w = self.dimen.w, h = s.height })
        return true
    end
    return false
end

function Base:onScrolled() end

--- The refresh of what scrolls after it moved (a screen may refresh it otherwise).
function Base:scrollRefresh(mode, region)
    self:refresh(mode, region)
end

--[[--
How far a swipe moves what scrolls: a page, as the Kindle's own library turns
them (dir 1 down the content, -1 up). A slow drag moves it with the finger.
]]
function Base:pageStep(dir)
    return dir * math.floor(self.scroll.height * 0.85)
end

--[[--
How far a finger's travel moves what scrolls (dy > 0 down the content):
a swipe turns a page, a slow drag moves it with the finger. A screen may
choose otherwise (the library turns a page for both).
]]
function Base:fingerStep(dy, swiped)
    if swiped then
        return self:pageStep(dy > 0 and 1 or -1)
    end
    return dy
end

function Base:onFolioreSwipe(_, ges)
    self.touch = nil
    if not inScroll(self, ges.pos.y) then
        return true
    end
    self.pan_from = nil
    local travel = ges.end_pos and (ges.pos.y - ges.end_pos.y) or ges.distance or 0
    local direction = ges.direction
    local moved = false
    if direction == "north" or direction == "northeast" or direction == "northwest" then
        moved = self:scrollBy(self:fingerStep(math.abs(travel), true))
    elseif direction == "south" or direction == "southeast" or direction == "southwest" then
        if self.offset == 0 and self.onPullDown then
            -- Pulled down at the top: the screen's refresh (the library syncs).
            self:onPullDown()
        else
            moved = self:scrollBy(self:fingerStep(-math.abs(travel), true))
        end
    elseif self.onSideSwipe then
        self:onSideSwipe(direction)
    end
    if moved then
        self.scrolled_at = ges.time
    end
    return true
end

function Base:onFolioreTouch(_, ges)
    self.touch = { x = ges.pos.x, y = ges.pos.y }
    self.pan_from = inScroll(self, ges.pos.y) and ges.pos.y or nil
    return false
end

function Base:onFoliorePan(_, ges)
    if self.pan_from then
        self.pan_to = ges.pos.y
    end
    return true
end

function Base:onFoliorePanRelease(_, ges)
    if ges.from_mousewheel and ges.relative and ges.relative.y then
        self:scrollBy(-ges.relative.y * 2)
        return true
    end
    self.touch = nil
    if self.pan_from then
        if self:scrollBy(self:fingerStep(self.pan_from - ges.pos.y, false)) then
            self.scrolled_at = ges.time
        end
        self.pan_from = nil
    end
    return true
end

function Base:onFolioreHoldPan()
    return true
end

function Base:onFolioreHoldRelease(_, ges)
    self.touch = nil
    if self.pan_from then
        if self:scrollBy(self:fingerStep(self.pan_from - ges.pos.y, false)) then
            self.scrolled_at = ges.time
        end
        self.pan_from = nil
    end
    return true
end

function Base:onFolioreScrollDown()
    if self.scroll then
        self:scrollBy(self:pageStep(1))
    end
    return true
end

function Base:onFolioreScrollUp()
    if self.scroll then
        self:scrollBy(self:pageStep(-1))
    end
    return true
end

function Base:show(mode)
    mode = mode or Refresh.SCREEN
    if mode == Refresh.SCREEN or mode == "full" or mode == "flashui" then
        UIManager.refresh_count = 0
    end
    UIManager:show(self, mode)
end

function Base:close()
    UIManager.refresh_count = 0
    UIManager:close(self, Refresh.SCREEN)
end

return Base
