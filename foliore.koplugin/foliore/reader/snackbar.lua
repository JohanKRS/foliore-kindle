--[[--
A note at the foot of the page, over the book, with one action: as the web's
reader says "Picked up where you left off · Undo". It goes after 8 seconds,
or with a tap on it; a tap anywhere else is the reader's, as always.
]]
local Geom = require("ui/geometry")
local Theme = require("foliore/theme")
local UIManager = require("ui/uimanager")

local S = Theme.S

local Snackbar = {}

local NAME = "foliore_snackbar"
local ZONE = "foliore_snackbar_tap"

local current

--- Takes the note away (and repaints the page under it).
function Snackbar.hide()
    local note = current
    if not note then
        return
    end
    current = nil
    UIManager:unschedule(note.timer)
    note.view.view_modules[NAME] = nil
    note.ui:unRegisterTouchZones({ note.zone })
    UIManager:setDirty(note.view.dialog, "ui", note.dimen)
end

--[[--
Shows a note in the reader (its ReaderUI): text, and the action's label and
what it does.
]]
function Snackbar.show(ui, text, label, action)
    Snackbar.hide()
    local view = ui.view
    local screen = view.dialog.dimen or Geom:new{ w = view.dimen.w, h = view.dimen.h }
    local w, h = screen.w, screen.h
    local face = Theme.face(Theme.SANS, 15)
    local bold = Theme.face(Theme.SANS_BOLD, 15)
    local box_w = math.min(w - S(64), S(520))
    local box_h = S(56)
    local x = math.floor((w - box_w) / 2)
    local y = h - S(48) - box_h
    local label_w = Theme.textWidth(label, bold)
    local note = { ui = ui, view = view, dimen = Geom:new{ x = x, y = y, w = box_w, h = box_h } }
    local action_x = x + box_w - S(20) - label_w

    note.module = {
        paintTo = function(_, bb)
            local p = Theme.palette()
            Theme.roundRect(bb, x, y, box_w, box_h, p.bg, S(10))
            Theme.border(bb, x, y, box_w, box_h, math.max(1, S(1.5)), p.ink, S(10))
            local baseline = y + math.floor(box_h / 2) + S(6)
            Theme.text(bb, x + S(20), baseline, text, face, p.ink, action_x - x - S(40))
            Theme.text(bb, action_x, baseline, label, bold, p.brass_ink)
        end,
    }
    view:registerViewModule(NAME, note.module)
    note.zone = {
        id = ZONE,
        ges = "tap",
        screen_zone = { ratio_x = x / w, ratio_y = y / h, ratio_w = box_w / w, ratio_h = box_h / h },
        handler = function(ges)
            local on_action = ges.pos.x >= action_x - S(24)
            Snackbar.hide()
            if on_action then
                action()
            end
            return true
        end,
        overrides = {
            "readerfooter_tap",
            "readerconfigmenu_ext_tap",
            "readerconfigmenu_tap",
            "readermenu_ext_tap",
            "readermenu_tap",
            "tap_forward",
            "tap_backward",
            "readerhighlight_tap",
        },
    }
    ui:registerTouchZones({ note.zone })
    note.timer = function()
        if current == note then
            Snackbar.hide()
        end
    end
    current = note
    UIManager:scheduleIn(8, note.timer)
    UIManager:setDirty(view.dialog, "ui", note.dimen)
end

return Snackbar
