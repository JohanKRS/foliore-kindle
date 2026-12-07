--[[--
What a downloaded version brings, before it is put in place: a window under
the line or over the row whose Update opened it, with the title of each change
of its notes (and of those of the versions this Kindle skipped, each under its
number), as CHANGELOG.md groups them. "Not now" or a tap anywhere else closes
it; Update restarts on the new version (Updater.apply). What does not fit
turns in pages, with ‹ › or a swipe.
]]
local Device = require("device")
local Geom = require("ui/geometry")
local GestureRange = require("ui/gesturerange")
local I18n = require("foliore/i18n")
local InputContainer = require("ui/widget/container/inputcontainer")
local Refresh = require("foliore/ui/refresh")
local Release = require("foliore/release")
local Theme = require("foliore/theme")
local UIManager = require("ui/uimanager")
local Screen = Device.screen

local S = Theme.S

local PAD = 24
local TITLE = 56
local FOOT = 60
local LINE = 22

local Changes = InputContainer:extend{
    name = "foliore_changes",
    version = nil,
    -- { { version, text } }, newest first (Updater.notes).
    notes = nil,
    -- Where Update was: { y, h } of its line or row; the window opens under it, or over it low on the screen.
    anchor = nil,
}

--[[--
The rows, from the top: { kind = "version" | "heading" | "item", text or lines,
height }. A version's number only for those after the first, which the title
names; an item is the title of a change (Release.title), wrapped.
]]
function Changes:rows(width)
    local face = Theme.face(Theme.SANS, 15.5)
    local rows = {}
    for n, entry in ipairs(self.notes) do
        local changes = Release.changes(entry.text)
        local first = #rows + 1
        for _, section in ipairs(changes.sections) do
            local items = {}
            for _, item in ipairs(section.items) do
                if not item.paragraph then
                    local lines = Theme.wrap(Release.title(item), face, width - S(20))
                    items[#items + 1] = { kind = "item", lines = lines, height = #lines * S(LINE) + S(6) }
                end
            end
            if #items > 0 then
                if section.heading ~= "" then
                    rows[#rows + 1] = { kind = "heading", text = section.heading, height = S(32) }
                end
                for _, item in ipairs(items) do rows[#rows + 1] = item end
            end
        end
        if n > 1 and #rows >= first then
            table.insert(rows, first, { kind = "version", text = entry.version, height = S(40) })
        end
    end
    return rows
end

--[[--
The rows in pages no taller than room: a version's number or a heading never
last on a page, away from what it names.
]]
local function paginate(rows, room)
    local pages, page, used = {}, {}, 0
    for i, row in ipairs(rows) do
        local need = row.height
        -- A number or a heading goes with the row after it.
        local j = i
        while rows[j] and rows[j].kind ~= "item" and rows[j + 1] do
            j = j + 1
            need = need + rows[j].height
        end
        if #page > 0 and used + need > room then
            pages[#pages + 1] = page
            page, used = {}, 0
        end
        page[#page + 1] = row
        used = used + row.height
    end
    if #page > 0 then pages[#pages + 1] = page end
    return pages
end

function Changes:init()
    local sw, sh = Screen:getWidth(), Screen:getHeight()
    self.dimen = Geom:new{ x = 0, y = 0, w = sw, h = sh }
    local width = math.min(S(520), sw - S(48))
    local anchor = self.anchor or { y = S(70), h = S(30) }
    local below = anchor.y + anchor.h / 2 < sh / 2
    -- Room for the window: under the anchor down to above the bottom bar, or over it up to the header.
    local space = below and (sh - S(82) - (anchor.y + anchor.h + S(8))) or (anchor.y - S(8) - S(76))
    local inner = width - 2 * S(PAD)
    local rows = self:rows(inner)
    local fixed = S(TITLE) + S(FOOT) + S(4)
    self.pages = paginate(rows, space - fixed)
    if #self.pages == 0 then self.pages = { {} } end
    local tallest = 0
    for _, page in ipairs(self.pages) do
        local h = 0
        for _, row in ipairs(page) do h = h + row.height end
        tallest = math.max(tallest, h)
    end
    local height = math.min(space, fixed + tallest)
    local x = math.floor((sw - width) / 2)
    local y = below and anchor.y + anchor.h + S(8) or anchor.y - S(8) - height
    self.box = Geom:new{ x = x, y = y, w = width, h = height }
    self.page = 1
    if Device:isTouchDevice() then
        self.ges_events = {
            TapChanges = { GestureRange:new{ ges = "tap", range = self.dimen } },
            SwipeChanges = { GestureRange:new{ ges = "swipe", range = self.dimen } },
        }
    end
end

-- A small hollow diamond, the ornament's, as each change's mark.
local function diamond(bb, cx, cy, r, color, bg)
    local t = math.max(1, S(1))
    for dy = -r, r do
        local side = r - math.abs(dy)
        Theme.rect(bb, cx - side, cy + dy, side * 2 + 1, 1, bg)
        Theme.rect(bb, cx - side, cy + dy, t, 1, color)
        Theme.rect(bb, cx + side - t + 1, cy + dy, t, 1, color)
    end
end

function Changes:paintTo(bb)
    local p = Theme.palette()
    local box = self.box
    Theme.roundRect(bb, box.x, box.y, box.w, box.h, p.bg, S(10))
    Theme.border(bb, box.x, box.y, box.w, box.h, math.max(1, S(1.5)), p.ink, S(10))
    local left, right = box.x + S(PAD), box.x + box.w - S(PAD)
    Theme.text(bb, left, box.y + S(44), I18n.t("update.version", { version = self.version }),
        Theme.face(Theme.SERIF, 27, true), p.ink, right - left)

    local face = Theme.face(Theme.SANS, 15.5)
    local small = Theme.face(Theme.SANS, 13.5)
    local number = Theme.face(Theme.SERIF, 20, true)
    local ascent = Theme.ascent(face)
    local y = box.y + S(TITLE)
    for _, row in ipairs(self.pages[self.page]) do
        if row.kind == "version" then
            local w = Theme.text(bb, left, y + S(30), row.text, number, p.ink)
            Theme.rect(bb, left + w + S(12), y + S(23), right - left - w - S(12), math.max(1, S(1)), p.line)
        elseif row.kind == "heading" then
            Theme.text(bb, left, y + S(24), row.text, small, p.muted, right - left)
        else
            local ly = y + S(6)
            diamond(bb, left + S(5), ly + math.floor(S(LINE) / 2), S(4), p.brass, p.bg)
            for _, line in ipairs(row.lines) do
                Theme.text(bb, left + S(20), ly + math.floor((S(LINE) - face.size * 1.3) / 2) + ascent, line, face, p.ink)
                ly = ly + S(LINE)
            end
        end
        y = y + row.height
    end

    -- Not now and Update at the right; ‹ 1 of 2 › at the left when it turns in pages.
    local base = box.y + box.h - S(24)
    local bold = Theme.face(Theme.SANS_BOLD, 15.5)
    local go = I18n.t("update.install")
    local later = I18n.t("update.later")
    local go_x = right - Theme.textWidth(go, bold)
    local later_x = go_x - S(34) - Theme.textWidth(later, face)
    Theme.text(bb, go_x, base, go, bold, p.brass_ink)
    Theme.text(bb, later_x, base, later, face, p.muted)
    self.taps = {
        go = Geom:new{ x = go_x - S(14), y = base - S(30), w = right - go_x + S(24), h = S(46) },
        later = Geom:new{ x = later_x - S(14), y = base - S(30), w = go_x - later_x - S(6), h = S(46) },
    }
    if #self.pages > 1 then
        local icon = S(22)
        local iy = base - S(16)
        local back, on = self.page > 1, self.page < #self.pages
        Theme.paintIcon(bb, "chevron-left", left - S(4), iy, icon, back and p.hex.ink or p.hex.line)
        local label = I18n.t("update.pages", { page = self.page, pages = #self.pages })
        local lx = left - S(4) + icon + S(6)
        local lw = Theme.text(bb, lx, base - S(1), label, small, p.muted)
        Theme.paintIcon(bb, "chevron-right", lx + lw + S(6), iy, icon, on and p.hex.ink or p.hex.line)
        self.taps.back = Geom:new{ x = left - S(14), y = base - S(30), w = icon + S(16), h = S(46) }
        self.taps.next = Geom:new{ x = lx + lw - S(4), y = base - S(30), w = icon + S(26), h = S(46) }
    end
end

--- Shows another page, refreshing the window alone.
function Changes:turn(by)
    local page = self.page + by
    if page < 1 or page > #self.pages then return end
    self.page = page
    UIManager:setDirty(self, Refresh.WINDOW, self.box)
end

function Changes:onTapChanges(_, ges)
    local pos = ges.pos
    if not pos:intersectWith(self.box) then
        self:close()
        return true
    end
    local taps = self.taps or {}
    if taps.go and pos:intersectWith(taps.go) then
        self:close()
        require("foliore/updater").apply()
    elseif taps.later and pos:intersectWith(taps.later) then
        self:close()
    elseif taps.back and pos:intersectWith(taps.back) then
        self:turn(-1)
    elseif taps.next and pos:intersectWith(taps.next) then
        self:turn(1)
    end
    return true
end

function Changes:onSwipeChanges(_, ges)
    if not ges.pos:intersectWith(self.box) then
        self:close()
    elseif ges.direction == "west" or ges.direction == "north" then
        self:turn(1)
    elseif ges.direction == "east" or ges.direction == "south" then
        self:turn(-1)
    end
    return true
end

function Changes:show()
    UIManager:show(self, "ui", self.box)
    return self
end

function Changes:close()
    if self.closed then return end
    self.closed = true
    UIManager:close(self, Refresh.WINDOW, self.box)
end

return Changes
