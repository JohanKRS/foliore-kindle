--[[--
The sleep screen, as Johan chose it: the cover of the book being read, the
whole of it at the screen's height (never cut), the sides in the colour of
the cover's edge. With "Cover and progress" in Settings, how much was read
lies over the cover's foot: a shade darkening down to it, the % in the
titles' type (Cormorant) and a thin bar. With no book read yet, Foliore's
name.

KOReader shows it on a Kindle without special offers (those show Amazon's),
whether a book is open or the library is.
]]
local Blitbuffer = require("ffi/blitbuffer")
local Device = require("device")
local Geom = require("ui/geometry")
local Paths = require("foliore/paths")
local Settings = require("foliore/settings")
local Store = require("foliore/store")
local Theme = require("foliore/theme")
local UIManager = require("ui/uimanager")
local Widget = require("ui/widget/widget")
local logger = require("logger")
local Screen = Device.screen

local S = Theme.S

local Sleep = {}

--- The book to show, and how much of it was read (0 to 1).
function Sleep.book()
    local ui = require("apps/reader/readerui").instance
    local plugin = ui and ui.foliore
    if plugin and plugin.reading and plugin.reading.id then
        local book = Store.book(plugin.reading.id)
        if book then
            local fraction = book.reading and book.reading.fraction or 0
            local ok, where = pcall(require("foliore/reader/footer").where, ui, plugin.reading.locator)
            if ok and where then
                fraction = where.percent / 100
            end
            return book, fraction
        end
    end
    local book = require("foliore/ui/library").current()
    return book, book and book.reading and book.reading.fraction or 0
end

--- The average colour of an image's edge, as a Blitbuffer colour.
local function edge(image)
    local w, h = image:getWidth(), image:getHeight()
    local r, g, b, n = 0, 0, 0, 0
    local function add(x, y)
        local c = image:getPixel(x, y):getColorRGB32()
        r, g, b, n = r + c.r, g + c.g, b + c.b, n + 1
    end
    local step = math.max(1, math.floor(math.min(w, h) / 60))
    for x = 0, w - 1, step do
        add(x, 0)
        add(x, h - 1)
    end
    for y = 0, h - 1, step do
        add(0, y)
        add(w - 1, y)
    end
    r, g, b = math.floor(r / n + 0.5), math.floor(g / n + 0.5), math.floor(b / n + 0.5)
    if Theme.color() then
        return Blitbuffer.ColorRGB32(r, g, b, 0xFF)
    end
    return Blitbuffer.Color8(math.floor(0.299 * r + 0.587 * g + 0.114 * b + 0.5))
end

local SleepScreen = Widget:extend{}

function SleepScreen:init()
    self.dimen = Geom:new{ x = 0, y = 0, w = Screen:getWidth(), h = Screen:getHeight() }
end

function SleepScreen:getSize()
    return self.dimen
end

function SleepScreen:paintTo(bb, x, y)
    x, y = x or 0, y or 0
    local ok, err = xpcall(self.paint, debug.traceback, self, bb, x, y)
    if not ok then
        logger.err("Foliore: painting the sleep screen failed:", err)
    end
    -- A dark reading inverts the whole screen: inverted beforehand, the cover shows as it is.
    if Screen.night_mode then
        bb:invertRect(x, y, self.dimen.w, self.dimen.h)
    end
end

--- How much was read, over the foot of the cover (x, w: its sides; bottom: its foot).
local function progress(bb, x, w, bottom, fraction)
    -- The shade: nothing at its top, three quarters dark at the foot.
    local height = math.min(S(320), bottom)
    local band = math.max(2, S(4))
    for i = 0, height - 1, band do
        local t = (i + band / 2) / height
        local alpha = t < 0.45 and 0.45 * (t / 0.45) or 0.45 + 0.33 * ((t - 0.45) / 0.55)
        bb:darkenRect(x, bottom - height + i, w, math.min(band, height - i), alpha)
    end
    local white = Blitbuffer.COLOR_WHITE
    local cx = x + math.floor(w / 2)
    local bar_w, bar_h = S(230), math.max(2, S(3))
    local bar_y = bottom - S(66) - bar_h
    local percent = math.floor(math.max(0, math.min(1, fraction)) * 100) .. "%"
    local face = Theme.face(Theme.SERIF_REGULAR, 96, true)
    Theme.text(bb, cx - math.floor(Theme.textWidth(percent, face) / 2), bar_y - S(36), percent, face, white)
    local x0 = cx - math.floor(bar_w / 2)
    bb:lightenRect(x0, bar_y, bar_w, bar_h, 0.35)
    local done = math.floor(bar_w * math.max(0, math.min(1, fraction)) + 0.5)
    local fill = Theme.color() and Blitbuffer.ColorRGB32(0xD6, 0xA5, 0x65, 0xFF) or white
    Theme.rect(bb, x0, bar_y, done, bar_h, fill)
end

function SleepScreen:paint(bb, ox, oy)
    local w, h = self.dimen.w, self.dimen.h
    local book, fraction = Sleep.book()
    local image
    if book then
        local path = Paths.cover(book.id, true)
        if not Paths.exists(path) then
            path = Paths.cover(book.id, false)
        end
        local Covers = require("foliore/ui/covers")
        local iw, ih = Covers.size(path)
        if iw and ih and iw > 0 and ih > 0 then
            -- The whole cover, as tall as the screen (or as wide, for a wide one).
            local scale = math.min(w / iw, h / ih)
            local cw, ch = math.floor(iw * scale + 0.5), math.floor(ih * scale + 0.5)
            local ok, rendered = pcall(function()
                local RenderImage = require("ui/renderimage")
                local full = RenderImage:renderImageFile(path, false)
                return full and RenderImage:scaleBlitBuffer(full, cw, ch, true)
            end)
            image = ok and rendered or nil
        end
    end
    if not image then
        -- Nothing read yet, or no cover here: Foliore's name, as the app opens.
        local p = Theme.palette()
        Theme.rect(bb, ox, oy, w, h, p.bg)
        local face = Theme.face(Theme.SERIF, 64)
        local name = "Foliore"
        Theme.text(bb, ox + math.floor((w - Theme.textWidth(name, face)) / 2), oy + math.floor(h / 2) + S(20), name, face, p.ink)
        return
    end
    local cw, ch = image:getWidth(), image:getHeight()
    Theme.rect(bb, ox, oy, w, h, edge(image))
    local x, y = ox + math.floor((w - cw) / 2), oy + math.floor((h - ch) / 2)
    bb:blitFrom(image, x, y, 0, 0, cw, ch)
    image:free()
    if Settings.get("sleep_progress") == true then
        progress(bb, x, cw, y + ch, fraction)
    end
end

--[[--
KOReader's sleep screen made Foliore's: on a plain sleep (not a power off or
a restart, which keep KOReader's message), Foliore's screen shows, with or
without a book open.
]]
function Sleep.setup()
    local Screensaver = require("ui/screensaver")
    local setup, show = Screensaver.setup, Screensaver.show
    function Screensaver:setup(event, event_message)
        self.foliore = nil
        if not event and Settings.signedIn() then
            self.foliore = true
            return
        end
        return setup(self, event, event_message)
    end
    function Screensaver:show()
        if not self.foliore then
            return show(self)
        end
        self.foliore = nil
        Device.screen_saver_mode = true
        UIManager:setIgnoreTouchInput(false)
        local ScreenSaverWidget = require("ui/widget/screensaverwidget")
        self.screensaver_widget = ScreenSaverWidget:new{
            widget = SleepScreen:new{},
            covers_fullscreen = true,
        }
        self.screensaver_widget.modal = true
        self.screensaver_widget.dithered = true
        UIManager:show(self.screensaver_widget, "full")
    end
end

return Sleep
