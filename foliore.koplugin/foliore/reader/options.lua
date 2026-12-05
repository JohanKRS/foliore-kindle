--[[--
The reading options (Tт), in a small window under the button, as the mockup
draws it: the text's size, the type, the space between lines, the margins,
light or dark, what the reading line shows and whose progress it counts, and
justified. Each choice is set in the book at once and kept for every book
(reader/typography.lua). A tap outside closes it.
]]
local Device = require("device")
local Geom = require("ui/geometry")
local GestureRange = require("ui/gesturerange")
local I18n = require("foliore/i18n")
local InputContainer = require("ui/widget/container/inputcontainer")
local Theme = require("foliore/theme")
local Typography = require("foliore/reader/typography")
local UIManager = require("ui/uimanager")
local logger = require("logger")
local Screen = Device.screen

local S = Theme.S

local Options = InputContainer:extend{
    name = "foliore_reader_options",
}

local ROWS = {
    { key = "font", label = "reader.font", choices = {
        { "serif", "reader.fontSerif" }, { "sans", "reader.fontSans" }, { "mono", "reader.fontMono" } } },
    { key = "spacing", label = "reader.lineHeight", choices = {
        { "tight", "reader.spacingTight" }, { "normal", "reader.spacingNormal" }, { "wide", "reader.spacingWide" } } },
    { key = "margins", label = "reader.margins", choices = {
        { "narrow", "reader.marginsNarrow" }, { "medium", "reader.marginsMedium" }, { "wide", "reader.marginsWide" } } },
    { key = "dark", label = "reader.theme", choices = {
        { false, "reader.themeLight" }, { true, "reader.themeDark" } } },
}

-- What the reading line shows (reader/footer.lua): each on or off; all off, no line.
ROWS[#ROWS + 1] = { label = "reader.line", many = true, choices = {
    { "line_chapter", "reader.lineChapter" }, { "line_pages", "reader.linePages" }, { "line_percent", "reader.linePercent" },
    { "line_bar", "reader.lineBar" } } }
-- Whose progress the line counts: the book's or the chapter's (a tap on the line swaps them too).
ROWS[#ROWS + 1] = { key = "line_scope", label = "reader.lineScope", choices = {
    { "book", "reader.scopeBook" }, { "chapter", "reader.scopeChapter" } } }

--- Options:new{ ui (the ReaderUI), onClose }.
function Options:init()
    local w, h = Screen:getWidth(), Screen:getHeight()
    self.dimen = Geom:new{ x = 0, y = 0, w = w, h = h }
    local box_w = math.min(S(440), w - S(16))
    -- Under the top bar, as far from its line as the bottom bar's words are from theirs.
    self.box = Geom:new{ x = w - S(8) - box_w, y = S(60) + S(12), w = box_w, h = S(75) * #ROWS + S(146) }
    if Device:isTouchDevice() then
        self.ges_events = {
            TapOptions = { GestureRange:new{ ges = "tap", range = self.dimen } },
            HoldOptions = { GestureRange:new{ ges = "hold", range = self.dimen } },
            SwipeOptions = { GestureRange:new{ ges = "swipe", range = self.dimen } },
        }
    end
end

local function chip(bb, p, x, y, w, h, label, on, face, bold)
    if on then
        Theme.roundRect(bb, x, y, w, h, p.on_bg, S(6))
        Theme.border(bb, x, y, w, h, math.max(1, S(1.5)), p.on_border, S(6))
    else
        Theme.roundRect(bb, x, y, w, h, p.bg, S(6))
        Theme.border(bb, x, y, w, h, math.max(1, S(1)), p.field, S(6))
    end
    local f = on and bold or face
    local tw = Theme.textWidth(label, f)
    Theme.text(bb, x + math.floor((w - math.min(tw, w - S(8))) / 2), y + math.floor(h / 2) + S(5), label, f,
        on and p.on_ink or p.ink, w - S(8))
end

function Options:paintTo(bb)
    local ok, err = xpcall(self.paint, debug.traceback, self, bb)
    if not ok then
        logger.err("Foliore: painting the reading options failed:", err)
    end
end

function Options:paint(bb)
    local p = Theme.palette()
    local prefs = Typography.prefs()
    local box = self.box
    Theme.roundRect(bb, box.x, box.y, box.w, box.h, p.bg, S(10))
    Theme.border(bb, box.x, box.y, box.w, box.h, math.max(1, S(1.5)), p.ink, S(10))
    local label_face = Theme.face(Theme.SANS, 13.5)
    local face = Theme.face(Theme.SANS, 14.5)
    local bold = Theme.face(Theme.SANS_BOLD, 14.5)
    local left, right = box.x + S(22), box.x + box.w - S(20)
    local width = right - left
    local chip_h = S(40)
    self.targets = {}

    -- The text's size: A−, the size, A+.
    local y = box.y
    Theme.text(bb, left, y + S(36), I18n.t("reader.fontSize"), label_face, p.muted)
    local cy = y + S(47)
    local small_w = S(70)
    chip(bb, p, left, cy, small_w, chip_h, "A−", false, face, bold)
    chip(bb, p, right - small_w, cy, small_w, chip_h, "A+", false, face, bold)
    local size_face = Theme.face(Theme.SANS_BOLD, 18)
    local size = tostring(prefs.size)
    Theme.text(bb, left + math.floor((width - Theme.textWidth(size, size_face)) / 2), cy + S(27), size, size_face, p.ink)
    self.targets[#self.targets + 1] = { x = left, y = cy, w = small_w, h = chip_h, key = "size", value = prefs.size - 1 }
    self.targets[#self.targets + 1] = { x = right - small_w, y = cy, w = small_w, h = chip_h, key = "size", value = prefs.size + 1 }

    -- The rows of choices.
    for i, row in ipairs(ROWS) do
        local ry = y + S(75) * i
        Theme.text(bb, left, ry + S(36), I18n.t(row.label), label_face, p.muted)
        local n = #row.choices
        local gap = S(10)
        local cw = math.floor((width - gap * (n - 1)) / n)
        for j, choice in ipairs(row.choices) do
            local x = left + (j - 1) * (cw + gap)
            local w = j == n and right - x or cw
            if row.many then
                local on = prefs[choice[1]]
                chip(bb, p, x, ry + S(47), w, chip_h, I18n.t(choice[2]), on, face, bold)
                self.targets[#self.targets + 1] = { x = x, y = ry + S(47), w = w, h = chip_h, key = choice[1], value = not on }
            else
                chip(bb, p, x, ry + S(47), w, chip_h, I18n.t(choice[2]), prefs[row.key] == choice[1], face, bold)
                self.targets[#self.targets + 1] = { x = x, y = ry + S(47), w = w, h = chip_h, key = row.key, value = choice[1] }
            end
        end
    end

    -- Justified, or set left.
    local jy = y + S(75) * #ROWS + S(115)
    Theme.text(bb, left, jy + S(6), I18n.t("reader.justify"), Theme.face(Theme.SANS, 15), p.ink)
    local tw, th = S(44), S(24)
    local tx, ty = right - tw, jy - math.floor(th / 2)
    if prefs.justify then
        Theme.roundRect(bb, tx, ty, tw, th, p.brass, math.floor(th / 2))
        Theme.circle(bb, tx + tw - math.floor(th / 2), ty + math.floor(th / 2), S(9), p.bg)
    else
        Theme.roundRect(bb, tx, ty, tw, th, p.track, math.floor(th / 2))
        Theme.circle(bb, tx + math.floor(th / 2), ty + math.floor(th / 2), S(9), p.bg)
    end
    self.targets[#self.targets + 1] = { x = left, y = jy - S(22), w = width, h = S(44), key = "justify", value = not prefs.justify }
end

function Options:onTapOptions(_, ges)
    local pos = ges.pos
    if not pos:intersectWith(self.box) then
        self:close()
        if self.onOutside then
            self.onOutside(ges)
        end
        return true
    end
    for _, t in ipairs(self.targets or {}) do
        if pos.x >= t.x and pos.x < t.x + t.w and pos.y >= t.y and pos.y < t.y + t.h then
            self:choose(t.key, t.value)
            break
        end
    end
    return true
end

function Options:onHoldOptions()
    return true
end

function Options:onSwipeOptions(_, ges)
    if not ges.pos:intersectWith(self.box) then
        self:close()
    end
    return true
end

--- Keeps a choice and sets it in the book.
function Options:choose(key, value)
    if key == "size" then
        value = math.max(Typography.MIN_SIZE, math.min(Typography.MAX_SIZE, value))
    end
    if Typography.prefs()[key] == value then
        return
    end
    Typography.set(key, value)
    UIManager:setDirty(self, "ui", self.box)
    -- After the window shows the choice, the book is laid out again under it.
    UIManager:nextTick(function()
        local ok, err = pcall(Typography.apply, self.ui, key)
        if not ok then
            logger.warn("Foliore: the reading option could not be set", key, err)
        end
    end)
end

function Options:show()
    UIManager:show(self, "ui", self.box)
    return self
end

function Options:close()
    if self.closed then
        return
    end
    self.closed = true
    UIManager:close(self, "ui", self.box)
    if self.onClose then
        self.onClose()
    end
end

return Options
