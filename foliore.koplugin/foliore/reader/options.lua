--[[--
The reading options (Tт), in a small window under the button, as the mockup
draws it: the text's size, the type, the space between lines, the margins,
light or dark, what the reading line shows and whose progress it counts,
justified, links as plain text, the book's own formatting (which leaves the
type, the spacing and justified to the book, faint here), and Restore
defaults. Each choice is set in the book at once and kept for every book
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
local Refresh = require("foliore/ui/refresh")
local logger = require("logger")
local Screen = Device.screen

local S = Theme.S

local Options = InputContainer:extend{
    name = "foliore_reader_options",
}

local ROWS = {
    { key = "font", label = "reader.font", book = true, choices = {
        { "serif", "reader.fontSerif" }, { "sans", "reader.fontSans" }, { "mono", "reader.fontMono" } } },
    { key = "spacing", label = "reader.lineHeight", book = true, choices = {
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

-- The switches under the rows, each on its own line. book: the book's own formatting decides it instead.
local SWITCHES = {
    { key = "justify", label = "reader.justify", book = true },
    { key = "plain_links", label = "reader.plainLinks" },
    { key = "publisher", label = "reader.publisherStyles" },
}
-- The size's row, a row of choices (its name over them), a switch, and the last line (Restore defaults), in the
-- mockups' units. The size's is taller: its number and large A stand as far under its name as the choices do.
local SIZE_ROW = 74
local ROW = 64
local SWITCH_H = 54
local RESET_H = 48
-- Between two choices, and between the size's A's and its number: the same space everywhere, from the name's edge.
local GAP = 24

--- Options:new{ ui (the ReaderUI), onClose }.
function Options:init()
    local w, h = Screen:getWidth(), Screen:getHeight()
    self.dimen = Geom:new{ x = 0, y = 0, w = w, h = h }
    local box_w = math.min(S(440), w - S(16))
    -- Under the top bar, as far from its line as the bottom bar's words are from theirs.
    self.box = Geom:new{ x = w - S(8) - box_w, y = S(60) + S(12), w = box_w,
        h = S(SIZE_ROW) + S(ROW) * #ROWS + S(SWITCH_H) * #SWITCHES + S(RESET_H) }
    if Device:isTouchDevice() then
        self.ges_events = {
            TapOptions = { GestureRange:new{ ges = "tap", range = self.dimen } },
            HoldOptions = { GestureRange:new{ ges = "hold", range = self.dimen } },
            SwipeOptions = { GestureRange:new{ ges = "swipe", range = self.dimen } },
        }
    end
end

-- The fonts' choices, each in its own type (the reading's types are the Kindle's; these are their kind).
local FACES = { serif = "NotoSerif-Regular.ttf", sans = Theme.SANS, mono = "DroidSansMono.ttf" }
local BOLD = { serif = "NotoSerif-Bold.ttf", sans = Theme.SANS_BOLD, mono = "DroidSansMono.ttf" }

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
    local face = Theme.face(Theme.SANS, 15)
    local bold = Theme.face(Theme.SANS_BOLD, 15)
    local left, right = box.x + S(22), box.x + box.w - S(20)
    local width = right - left
    local row_h = S(36)
    local line = math.max(1, S(1))
    self.targets = {}

    local gap = S(GAP)

    -- The text's size: a small A, the size, a large A, the choices' space between them (the number's room is the
    -- widest size's, so that the A's stay put).
    local y = box.y
    Theme.label(bb, left, y + S(30), I18n.t("reader.fontSize"), width)
    local cy = y + S(38)
    local small_a, large_a = Theme.face("NotoSerif-Regular.ttf", 16), Theme.face("NotoSerif-Regular.ttf", 25)
    local size_face = Theme.face(Theme.SERIF_BOLD, 26, true)
    local size = tostring(self.pending_size or prefs.size)
    local small_w, large_w = Theme.textWidth("A", small_a), Theme.textWidth("A", large_a)
    local nx = left + small_w + gap
    local nw = Theme.textWidth(tostring(Typography.MAX_SIZE), size_face)
    local lx = nx + nw + gap
    Theme.text(bb, left, cy + S(22), "A", small_a, p.ink)
    Theme.text(bb, nx + math.floor((nw - Theme.textWidth(size, size_face)) / 2), cy + S(24), size, size_face, p.ink)
    Theme.text(bb, lx, cy + S(24), "A", large_a, p.ink)
    self.targets[#self.targets + 1] = { x = left - S(12), y = cy, w = nx - S(4) - (left - S(12)), h = row_h,
        key = "size", value = -1 }
    self.targets[#self.targets + 1] = { x = nx + nw + S(4), y = cy, w = lx + large_w + S(28) - (nx + nw + S(4)), h = row_h,
        key = "size", value = 1 }

    -- The rows of choices, each under a thin line.
    for i, row in ipairs(ROWS) do
        local ry = y + S(SIZE_ROW) + S(ROW) * (i - 1)
        local off = row.book and prefs.publisher
        Theme.rect(bb, left, ry + S(2), width, line, p.line)
        Theme.label(bb, left, ry + S(28), I18n.t(row.label), width, off)
        -- Each choice as wide as its word in bold, so that the one chosen doesn't push the others.
        local x = left
        for _, choice in ipairs(row.choices) do
            local f, b = face, bold
            if row.key == "font" then
                f, b = Theme.face(FACES[choice[1]], 15), Theme.face(BOLD[choice[1]], 15)
            end
            local on, value
            if row.many then
                on = prefs[choice[1]] and true or false
                value = not on
            else
                on = prefs[row.key] == choice[1]
                value = choice[1]
            end
            local word = I18n.t(choice[2])
            local w = Theme.textWidth(word, b)
            Theme.choice(bb, x - S(4), ry + S(31), w + S(8), S(32), word, on, f, b, off)
            if not off then
                self.targets[#self.targets + 1] = { x = x - math.floor(gap / 2), y = ry + S(29), w = w + gap, h = S(36),
                    key = row.many and choice[1] or row.key, value = value }
            end
            x = x + w + gap
        end
    end

    -- The switches, each under a thin line.
    local sy = y + S(SIZE_ROW) + S(ROW) * #ROWS
    for i, switch in ipairs(SWITCHES) do
        local ly = sy + S(SWITCH_H) * (i - 1)
        Theme.rect(bb, left, ly + S(2), width, line, p.line)
        local jy = ly + S(2) + math.floor(S(SWITCH_H) / 2)
        local on = prefs[switch.key] and true or false
        local off = switch.book and prefs.publisher
        Theme.text(bb, left, jy + S(6), I18n.t(switch.label), Theme.face(Theme.SANS, 15), off and p.field or p.ink)
        Theme.switch(bb, right, jy, on, off)
        if not off then
            self.targets[#self.targets + 1] = { x = left, y = jy - S(22), w = width, h = S(44), key = switch.key, value = not on }
        end
    end

    -- Restore defaults, quiet, in the middle of the last line.
    local ry = sy + S(SWITCH_H) * #SWITCHES
    Theme.rect(bb, left, ry + S(2), width, line, p.line)
    local reset = I18n.t("reader.resetSettings")
    local reset_face = Theme.face(Theme.SANS, 14)
    local ty = ry + S(2) + math.floor(S(RESET_H) / 2) + S(5)
    Theme.text(bb, left + math.floor((width - Theme.textWidth(reset, reset_face)) / 2), ty, reset, reset_face, p.muted)
    self.targets[#self.targets + 1] = { x = left, y = ry + S(4), w = width, h = S(RESET_H) - S(4), key = "reset", value = true }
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

--- Applies a pending font-size change (coalesced from rapid +A / -A taps).
function Options:flushSize()
    if self.size_timer then
        UIManager:unschedule(self.size_timer)
        self.size_timer = nil
    end
    local target = self.pending_size
    self.pending_size = nil
    if target and target ~= Typography.prefs().size then
        Typography.set("size", target)
        local ok, err = pcall(Typography.apply, self.ui, "size")
        if not ok then
            logger.warn("Foliore: the reading option could not be set", "size", err)
        end
    end
end

--- Keeps a choice and sets it in the book.
function Options:choose(key, value)
    if key == "size" then
        local current = self.pending_size or Typography.prefs().size
        local target = math.max(Typography.MIN_SIZE, math.min(Typography.MAX_SIZE, current + value))
        if target == current then
            return
        end
        self.pending_size = target
        UIManager:setDirty(self, "ui", Geom:new{ x = self.box.x, y = self.box.y, w = self.box.w, h = S(SIZE_ROW) })
        if self.size_timer then
            UIManager:unschedule(self.size_timer)
        end
        self.size_timer = function()
            self.size_timer = nil
            self:flushSize()
        end
        UIManager:scheduleIn(0.25, self.size_timer)
        return
    end
    if key == "reset" then
        -- The size waiting to be set goes too: the defaults' is set with the rest.
        if self.size_timer then
            UIManager:unschedule(self.size_timer)
            self.size_timer = nil
        end
        self.pending_size = nil
        local changed = Typography.reset()
        UIManager:setDirty(self, "ui", self.box)
        if #changed > 0 then
            UIManager:nextTick(function()
                Typography.applyAll(self.ui, changed)
            end)
        end
        return
    end
    if self.pending_size then
        self:flushSize()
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
    self:flushSize()
    UIManager:close(self, Refresh.WINDOW, self.box)
    if self.onClose then
        self.onClose()
    end
end

return Options
