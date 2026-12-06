--[[--
A question at the foot of the page, over the book, that stays until it is
answered: where another device read last, when that is behind the page open
here ("On your phone you stopped at 42%", then "Stay at 58%" and "Go to
42%"). The same card as the note of snackbar.lua, a line taller; a tap
elsewhere is the reader's, as always, and the question stays.
]]
local Geom = require("ui/geometry")
local Theme = require("foliore/theme")
local UIManager = require("ui/uimanager")

local S = Theme.S

local Ask = {}

local NAME = "foliore_ask"
local ZONE = "foliore_ask_tap"

local current

--- Takes the question away (and repaints the page under it).
function Ask.hide()
    local card = current
    if not card then
        return
    end
    current = nil
    card.view.view_modules[NAME] = nil
    card.ui:unRegisterTouchZones({ card.zone })
    UIManager:setDirty(card.view.dialog, "ui", card.dimen)
end

function Ask.showing()
    return current ~= nil
end

--[[--
Shows a question in the reader (its ReaderUI): text, and two answers, each
{ label, action }; the second is drawn last, at the right. A label may be a
function, asked again at each repaint (the page under it turns).
]]
function Ask.show(ui, text, first, second)
    Ask.hide()
    local view = ui.view
    local screen = view.dialog.dimen or Geom:new{ w = view.dimen.w, h = view.dimen.h }
    local w, h = screen.w, screen.h
    local face = Theme.face(Theme.SANS, 15)
    local bold = Theme.face(Theme.SANS_BOLD, 15)
    local box_w = math.min(w - S(64), S(520))
    local box_h = S(86)
    local x = math.floor((w - box_w) / 2)
    local y = h - S(48) - box_h
    local card = { ui = ui, view = view, dimen = Geom:new{ x = x, y = y, w = box_w, h = box_h } }
    local pad = S(20)
    local answers_y = y + S(64)
    local function label(answer)
        return type(answer[1]) == "function" and answer[1]() or answer[1]
    end

    card.module = {
        paintTo = function(_, bb)
            local p = Theme.palette()
            local first_label, second_label = label(first), label(second)
            local first_w = Theme.textWidth(first_label, bold)
            local second_x = x + box_w - pad - Theme.textWidth(second_label, bold)
            local first_x = second_x - S(32) - first_w
            card.split = first_x + first_w + S(16)
            Theme.roundRect(bb, x, y, box_w, box_h, p.bg, S(10))
            Theme.border(bb, x, y, box_w, box_h, math.max(1, S(1.5)), p.ink, S(10))
            Theme.text(bb, x + pad, y + S(33), text, face, p.ink, box_w - 2 * pad)
            Theme.text(bb, first_x, answers_y, first_label, bold, p.brass_ink)
            Theme.text(bb, second_x, answers_y, second_label, bold, p.brass_ink)
        end,
    }
    view:registerViewModule(NAME, card.module)
    card.zone = {
        id = ZONE,
        ges = "tap",
        screen_zone = { ratio_x = x / w, ratio_y = y / h, ratio_w = box_w / w, ratio_h = box_h / h },
        handler = function(ges)
            -- Only the answers' line answers; the text above it does nothing.
            if ges.pos.y < y + S(42) then
                return true
            end
            local answer = ges.pos.x >= (card.split or x + box_w / 2) and second or first
            Ask.hide()
            answer[2]()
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
            "foliore_snackbar_tap",
        },
    }
    ui:registerTouchZones({ card.zone })
    current = card
    UIManager:setDirty(view.dialog, "ui", card.dimen)
end

return Ask
