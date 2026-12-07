--[[--
The reader's bars, over the book, as the web's reader has them: on top, back
to the library, the book's title, the conversation about the book (✦, with
the AI's key), search, the light (where the Kindle has one), the reading
options (Tт) and the battery; at
the foot, the chapter and "Page 31 of 612 · 4%" (or the chapter's progress, as the
reading options count it), then the contents, the page
before, the chapter's progress (a slider), the page after and the bookmarks.
A tap in the middle of the page opens them; a tap on the page closes them.
]]
local Chrome = require("foliore/ui/chrome")
local Device = require("device")
local Event = require("ui/event")
local Footer = require("foliore/reader/footer")
local Geom = require("ui/geometry")
local GestureRange = require("ui/gesturerange")
local InputContainer = require("ui/widget/container/inputcontainer")
local Theme = require("foliore/theme")
local UIManager = require("ui/uimanager")
local Refresh = require("foliore/ui/refresh")
local logger = require("logger")
local Screen = Device.screen

local S = Theme.S

local TOP = 60
local BOTTOM = 89
local ICON = 26

local Controls = InputContainer:extend{
    name = "foliore_controls",
}

--[[--
Controls:new{ ui (the ReaderUI), locator, title (the book's), onBack,
onSearch, onOptions, onLight, onContents, onBookmarks, onChat (the ✦: only
with the AI's key for the reader) }.
]]
function Controls:init()
    local w, h = Screen:getWidth(), Screen:getHeight()
    self.dimen = Geom:new{ x = 0, y = 0, w = w, h = h }
    self.top = Geom:new{ x = 0, y = 0, w = w, h = S(TOP) }
    self.bottom = Geom:new{ x = 0, y = h - S(BOTTOM), w = w, h = S(BOTTOM) }
    -- The slider's ends (the knob's centre at either end) and its row.
    self.track = { x0 = S(122), x1 = w - S(116), y = h - S(34) }
    self.slider_region = Geom:new{
        x = self.track.x0 - S(14),
        y = self.track.y - S(14),
        w = self.track.x1 - self.track.x0 + S(28),
        h = S(28),
    }
    if Device:isTouchDevice() then
        self.ges_events = {
            TapControls = { GestureRange:new{ ges = "tap", range = self.dimen } },
            PanControls = { GestureRange:new{ ges = "pan", range = self.dimen } },
            PanReleaseControls = { GestureRange:new{ ges = "pan_release", range = self.dimen } },
            -- A finger that rests on the knob before sliding holds, then pans.
            HoldControls = { GestureRange:new{ ges = "hold", range = self.dimen } },
            HoldPanControls = { GestureRange:new{ ges = "hold_pan", range = self.dimen } },
            HoldReleaseControls = { GestureRange:new{ ges = "hold_release", range = self.dimen } },
            SwipeControls = { GestureRange:new{ ges = "swipe", range = self.dimen } },
        }
    end
end

--- The title in its room: when it does not fit, cut after its last whole word (never in one), then "…".
local function fitWords(text, face, width)
    local fitted = Theme.fit(text, face, width)
    if fitted == text then
        return text
    end
    local cut = fitted:sub(1, -4)
    local words = cut:match("^(.*%S)%s+%S*$")
    if words and #words >= #cut / 2 then
        cut = words:gsub("[%s,;:%-–—]+$", "")
    end
    return cut .. "…"
end

function Controls:paintTo(bb)
    local ok, err = xpcall(self.paint, debug.traceback, self, bb)
    if not ok then
        logger.err("Foliore: painting the reader's bars failed:", err)
    end
end

function Controls:paint(bb)
    local p = Theme.palette()
    local w, h = self.dimen.w, self.dimen.h
    local where = (self.dragging and self.where) or Footer.where(self.ui, self.locator)
    self.where = where
    local line = math.max(1, S(1.5))

    -- The top bar.
    local top_h = S(TOP)
    Theme.rect(bb, 0, 0, w, top_h, p.bg)
    Theme.rect(bb, 0, top_h - line, w, line, p.ink)
    local icon = S(ICON)
    local icon_y = math.floor((top_h - icon) / 2)
    Theme.paintIcon(bb, "back", S(21), icon_y, icon, p.hex.ink)
    self.buttons = {}
    -- The battery, at the right of the buttons.
    local right = Chrome.battery(bb, w - S(20), math.floor(top_h / 2)) - S(4)
    -- The button of the window open takes the brass, with no background, as on the web.
    local function button(name, hex, action, pressed)
        local bw = S(48)
        local x = right - bw
        Theme.paintIcon(bb, name, x + math.floor((bw - icon) / 2), icon_y, icon, pressed and p.hex.brass or hex)
        self.buttons[#self.buttons + 1] = { x = x, w = bw, action = action }
        right = x
    end
    button("text", p.hex.ink, self.onOptions, self.open == "options")
    if self.onLight and Device:hasFrontlight() then
        button("light", p.hex.ink, self.onLight, self.open == "light")
    end
    button("search", p.hex.ink, self.onSearch, self.open == "foliore/reader/find")
    if self.onChat and require("foliore/ai").reader() then
        button("auto-awesome", p.hex.brass, self.onChat, false)
    end
    local title_face = Theme.face(Theme.SANS_BOLD, 18)
    Theme.text(bb, S(65), S(36), fitWords(self.title or "", title_face, right - S(12) - S(65)), title_face, p.ink)

    -- The bottom bar.
    local y0 = h - S(BOTTOM)
    Theme.rect(bb, 0, y0, w, S(BOTTOM), p.bg)
    Theme.rect(bb, 0, y0, w, line, p.ink)
    local face = Theme.face(Theme.SANS, 13.5)
    -- The book's progress or the chapter's, as the reading options (Tт) count it, the same as the line under the page.
    local info = Footer.progressText(where, Footer.shows().scope, true, true)
    local info_w = Theme.textWidth(info, face)
    local info_y = y0 + S(23)
    Theme.text(bb, w - S(22) - info_w, info_y, info, face, p.ink)
    Theme.text(bb, S(22), info_y, where.title, face, p.ink, w - S(44) - info_w - S(20))

    local row = self.track.y
    local iy = row - math.floor(icon / 2)
    local function hex(kind)
        return self.open == kind and p.hex.brass or p.hex.ink
    end
    Theme.paintIcon(bb, "contents", S(34) - math.floor(icon / 2), iy, icon, hex("foliore/reader/contents"))
    Theme.paintIcon(bb, "chevron-left", S(82) - math.floor(icon / 2), iy, icon, p.hex.ink)
    Theme.paintIcon(bb, "chevron-right", w - S(82) - math.floor(icon / 2), iy, icon, p.hex.ink)
    Theme.paintIcon(bb, "bookmark-filled", w - S(34) - math.floor(icon / 2), iy, icon, hex("foliore/reader/marks"))

    -- The chapter's progress: the track, the part read and the knob.
    local t = self.track
    local progression = self.dragging or where.progression
    local knob_x = t.x0 + math.floor((t.x1 - t.x0) * progression + 0.5)
    local th = math.max(2, S(5))
    Theme.roundRect(bb, t.x0 - S(10), row - math.floor(th / 2), t.x1 - t.x0 + S(20), th, p.track, math.floor(th / 2))
    Theme.roundRect(bb, t.x0 - S(10), row - math.floor(th / 2), knob_x - t.x0 + S(10), th, p.brass, math.floor(th / 2))
    Theme.circle(bb, knob_x, row, S(10.5), p.brass)
end

--- The part of the chapter at x on the slider (0 to 1).
function Controls:progressionAt(x)
    local t = self.track
    return math.max(0, math.min(1, (x - t.x0) / (t.x1 - t.x0)))
end

function Controls:onSlider(pos)
    local t = self.track
    return pos.y >= t.y - S(26) and pos.y <= t.y + S(26) and pos.x >= t.x0 - S(20) and pos.x <= t.x1 + S(20)
end

--- Moves the knob along the slider while dragging, refreshing only the track.
function Controls:drag(x)
    local progression = self:progressionAt(x)
    local t = self.track
    local knob = t.x0 + math.floor((t.x1 - t.x0) * progression + 0.5)
    self.dragging = progression
    if not self.drag_knob or math.abs(knob - self.drag_knob) >= S(4) then
        self.drag_knob = knob
        UIManager:setDirty(self, "ui", self.slider_region)
    end
end

--- Goes to the part of the chapter given (0 to 1).
function Controls:seek(progression)
    local where = self.where or Footer.where(self.ui, self.locator)
    local first, last = where.first or 1, where.last or 1
    local page = first + math.floor((last - first) * progression + 0.5)
    self.dragging, self.drag_knob = nil, nil
    if page ~= where.page then
        self.ui.link:addCurrentLocationToStack()
        self.ui:handleEvent(Event:new("GotoPage", page))
    else
        UIManager:setDirty(self, "ui", self.slider_region)
    end
end

--- The height of the bar at the foot, which a change of what it says has to refresh.
function Controls.bottomHeight()
    return S(BOTTOM)
end

function Controls:refreshBottom()
    UIManager:setDirty(self, "ui", self.bottom)
end

function Controls:refreshTop()
    UIManager:setDirty(self, "ui", self.top)
end

--- Whether a point is on one of the bars.
function Controls:onBars(pos)
    return pos.y < self.top.h or pos.y >= self.bottom.y
end

function Controls:onTapControls(_, ges)
    local pos = ges.pos
    local w = self.dimen.w
    if pos.y < self.top.h then
        if pos.x < S(60) then
            self.onBack()
            return true
        end
        for _, b in ipairs(self.buttons or {}) do
            if pos.x >= b.x and pos.x < b.x + b.w then
                b.action()
                return true
            end
        end
        return true
    end
    if pos.y >= self.bottom.y then
        if self:onSlider(pos) then
            self:seek(self:progressionAt(pos.x))
        elseif pos.y >= self.track.y - S(26) then
            if pos.x < S(58) then
                self.onContents()
            elseif pos.x < S(106) then
                self.ui:handleEvent(Event:new("GotoViewRel", -1))
            elseif pos.x > w - S(58) then
                self.onBookmarks()
            elseif pos.x > w - S(106) then
                self.ui:handleEvent(Event:new("GotoViewRel", 1))
            end
        end
        return true
    end
    self:close()
    return true
end

function Controls:onPanControls(_, ges)
    if self.dragging or self:onSlider(ges.start_pos or ges.pos) then
        self:drag(ges.pos.x)
    end
    return true
end

function Controls:onPanReleaseControls(_, ges)
    if self.dragging then
        self:seek(self:progressionAt(ges.pos.x))
    end
    return true
end

function Controls:onSwipeControls(_, ges)
    if self.dragging or self:onSlider(ges.pos) then
        local x = ges.pos.x
        if ges.end_pos then
            x = ges.end_pos.x
        end
        self:seek(self:progressionAt(x))
        return true
    end
    -- A swipe on the page turns it, as when the bars are closed.
    if ges.pos.y > self.top.h and ges.pos.y < self.bottom.y then
        if ges.direction == "west" then
            self.ui:handleEvent(Event:new("GotoViewRel", 1))
        elseif ges.direction == "east" then
            self.ui:handleEvent(Event:new("GotoViewRel", -1))
        end
    end
    return true
end

function Controls:onHoldControls(_, ges)
    if ges and ges.pos and self:onSlider(ges.pos) then
        self:drag(ges.pos.x)
    end
    return true
end

function Controls:onHoldPanControls(_, ges)
    return self:onPanControls(_, ges)
end

function Controls:onHoldReleaseControls(_, ges)
    return self:onPanReleaseControls(_, ges)
end

--- The book moved (a page, the type): the bars say where it is now.
function Controls:update()
    UIManager:setDirty(self, "ui", self.bottom)
end

function Controls:show()
    UIManager:show(self, "ui", self.top)
    UIManager:setDirty(self, "ui", self.bottom)
    return self
end

function Controls:close()
    if self.closed then
        return
    end
    self.closed = true
    UIManager:close(self, Refresh.WINDOW, self.top)
    UIManager:setDirty(self.ui.dialog, "ui", self.bottom)
    if self.onClose then
        self.onClose()
    end
end

return Controls
