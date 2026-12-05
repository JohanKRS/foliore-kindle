--[[--
All the conversations the Kindle can have again, newest first: about the
library, and about the books it keeps (the others, about covers or details,
are the web's). A tap opens one where it was had.
]]
local Ai = require("foliore/ai")
local AiMenu = require("foliore/ui/aimenu")
local Base = require("foliore/ui/base")
local Covers = require("foliore/ui/covers")
local I18n = require("foliore/i18n")
local Store = require("foliore/store")
local Theme = require("foliore/theme")
local UIManager = require("ui/uimanager")

local S = Theme.S

local HEADER = 64
local PAD = 24
local ROW = 92

local Conversations = Base:extend{
    name = "foliore_conversations",
    -- Covers are pictures: the Kindle dithers them when it refreshes.
    dithered = true,
}

--- Conversations:new{ onOpen(conversation), onClose }.
function Conversations:setup()
    self.list = Ai.kept()
    UIManager:nextTick(function()
        Ai.list(function(list)
            if list and not self.closed then
                self.list = list
                self:refresh()
            end
        end)
    end)
end

--- When a conversation was last had (the server's seconds): the hour today, "Yesterday", or the day.
local function when(seconds, today, yesterday, formats)
    if type(seconds) ~= "number" then
        return ""
    end
    local day = os.date("*t", math.floor(seconds))
    if day.year == today.year and day.yday == today.yday then
        return string.format("%02d:%02d", day.hour, day.min)
    end
    if day.year == yesterday.year and day.yday == yesterday.yday then
        return I18n.t("chat.yesterday")
    end
    return day.day .. " " .. (formats.months_short[day.month] or "")
end

function Conversations:paint(bb)
    local p = Theme.palette()
    local w, h = bb:getWidth(), bb:getHeight()
    Theme.rect(bb, 0, 0, w, h, p.bg)
    local top = S(HEADER) + 1
    local height = h - top
    -- At the size and weight of Settings › Text (k: the size's factor).
    local k = Theme.textScale()
    local row = S(ROW * k)
    self.scroll = { top = top, height = height, content = #self.list * row + S(16) }
    local title = Theme.reading("bold", 16)
    local small = Theme.reading("body", 13)
    local x0, x1 = S(PAD), w - S(PAD)
    local now = os.time()
    local today = os.date("*t", now)
    local yesterday = os.date("*t", now - 86400)
    local formats = I18n.formats()
    local view = bb:viewport(0, top, w, height)
    for i, conversation in ipairs(self.list) do
        local y = S(8) + (i - 1) * row - self.offset
        if y + row > 0 and y < height then
            local mid = y + math.floor(row / 2)
            if conversation.kind == "library" then
                Theme.border(view, x0, mid - S(24), S(48), S(48), math.max(1, S(1)), p.line, S(10))
                Theme.paintIcon(view, "library", x0 + S(12), mid - S(12), S(24), p.hex.ink)
            else
                local book = Store.book(conversation.bookIds[1])
                if book then
                    Covers.paint(view, book, x0 + S(8), mid - S(26), S(34), S(52), false, S(2))
                end
            end
            local tx = x0 + S(48) + S(18)
            local date = when(conversation.updatedAt, today, yesterday, formats)
            local dw = Theme.textWidth(date, small)
            Theme.text(view, x1 - dw, mid - S(14 * k), date, small, p.muted)
            Theme.text(view, tx, mid - S(14 * k), AiMenu.label(conversation), small, p.muted, x1 - dw - S(16) - tx)
            local lines = Theme.wrap(AiMenu.words(conversation), title, x1 - tx, 2)
            for j, line in ipairs(lines) do
                Theme.text(view, tx, mid + S(10 * k) + (j - 1) * S(21 * k) - (#lines - 1) * S(4 * k), line, title, p.ink)
            end
            if i < #self.list then
                Theme.rect(view, tx, y + row - 1, x1 - tx, math.max(1, S(1)), p.line)
            end
            local ty = math.max(top, top + y)
            local th = math.min(top + height, top + y + row) - ty
            if th > 0 then
                self:tap(0, ty, w, th, function()
                    self.onOpen(conversation)
                end)
            end
        end
    end
    if #self.list == 0 then
        local face = Theme.face(Theme.SERIF, 22)
        local text = I18n.t("chat.none")
        Theme.text(bb, math.floor((w - Theme.textWidth(text, face)) / 2), top + S(120), text, face, p.muted)
    end

    Theme.rect(bb, 0, 0, w, S(HEADER), p.bg)
    Theme.text(bb, S(PAD), S(43), I18n.t("chat.allTitle"), Theme.face(Theme.SERIF, 30), p.ink, w - S(120))
    local icon = S(26)
    local cx = w - S(PAD) + S(4) - icon
    Theme.paintIcon(bb, "close", cx, S(19), icon, p.hex.ink)
    self:tap(cx - S(12), 0, icon + S(24), S(HEADER), function()
        self:close()
    end)
    Theme.rule(bb, S(HEADER))
end

function Conversations:show()
    UIManager:show(self, "flashui")
    return self
end

function Conversations:close()
    if self.closed then
        return
    end
    self.closed = true
    UIManager:close(self, "flashui")
    if self.onClose then
        self.onClose()
    end
end

return Conversations
