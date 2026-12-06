--[[--
What the screen shows while Foliore restarts on a new version: the name, and
"Updating to version 0.2.0". The e-ink keeps it until the new version shows.
]]
local Base = require("foliore/ui/base")
local I18n = require("foliore/i18n")
local Theme = require("foliore/theme")

local S = Theme.S

local Updating = Base:extend{
    name = "foliore_updating",
    version = nil,
}

function Updating:paint(bb)
    local p = Theme.palette()
    local w, h = bb:getWidth(), bb:getHeight()
    Theme.rect(bb, 0, 0, w, h, p.bg)
    local name = Theme.face(Theme.SERIF, 64)
    local nw = Theme.textWidth("Foliore", name)
    local y = math.floor(h * 0.42)
    Theme.text(bb, math.floor((w - nw) / 2), y, "Foliore", name, p.ink)
    Theme.ornament(bb, math.floor(w / 2), y + S(40), S(70))
    local face = Theme.face(Theme.SANS, 16)
    local text = I18n.t("update.installing", { version = self.version })
    local tw = math.min(Theme.textWidth(text, face), w - S(48))
    Theme.text(bb, math.floor((w - tw) / 2), y + S(96), text, face, p.muted, w - S(48))
end

return Updating
