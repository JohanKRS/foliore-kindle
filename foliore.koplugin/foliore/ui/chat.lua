--[[--
A conversation with the AI, on the whole screen (a window that would reach the
screen's edges is a page instead): its name on top with its buttons, what was
said, newest at the foot, and the box to write in over the Kindle's keyboard.
The conversation about the library and the one about the book are both shown
by it; what each says and does is theirs (ui/librarychat.lua,
reader/bookchat.lua).

What is shown is a list of parts, from the conversation's owner:
  { kind = "me", text, quote = { text, where } }   what the reader said
  { kind = "step", icon, parts = { { text, bold } }, running }   the AI looking
  { kind = "reply", text }   the AI's words (**bold**, lists)
  { kind = "books", books }   the books it means, each opening its page
  { kind = "link", label, action }   a passage to go to
  { kind = "note", text }, { kind = "error", text }
  { kind = "thinking" }, { kind = "starters", list = { { icon, text } } }
]]
local Base = require("foliore/ui/base")
local Covers = require("foliore/ui/covers")
local Device = require("device")
local Geom = require("ui/geometry")
local I18n = require("foliore/i18n")
local InputText = require("ui/widget/inputtext")
local Rich = require("foliore/ui/rich")
local TextBoxWidget = require("ui/widget/textboxwidget")
local Theme = require("foliore/theme")
local UIManager = require("ui/uimanager")
local Screen = Device.screen

local S = Theme.S

local HEADER = 64
local PAD = 24
local MAX_LINES = 4

local Chat = Base:extend{
    name = "foliore_chat",
    -- Under the Kindle's keyboard, it still takes the taps above it.
    is_always_active = true,
}

--[[--
Chat:new{ title, placeholder, chip = { icon, label, action } (beside the
buttons), onNew, onClose, onSend(text), onStop (while it answers), onOpen(book),
parts() (what is shown), busy() (whether it answers now), attachment()
(the passage asked about: { text, where }, or nil), onDetach }.
]]
function Chat:setup()
    self.version = 0
    self.stick = true
    local face = Theme.face(Theme.SANS, 15)
    self.input_face = face
    self:makeInput("")
end

--- The box to write in, as wide as the pill leaves it.
function Chat:makeInput(text)
    local w = Screen:getWidth()
    self.input_w = w - S(16) * 2 - S(22) - S(52)
    self.lines = 1
    self.input = InputText:new{
        text = text,
        hint = self.placeholder or "",
        face = self.input_face,
        width = self.input_w,
        height = self:lineHeight(),
        scroll = true,
        bordersize = 0,
        padding = 0,
        margin = 0,
        focused = true,
        parent = self,
        enter_callback = function()
            self:send()
        end,
        edit_callback = function()
            if self.input then
                self:grow()
            end
        end,
    }
    self[1] = self.input
    -- The keyboard's coming and going moves the box over it.
    local keyboard = self.input.keyboard
    if keyboard then
        local shown, closed = keyboard.onShow, keyboard.onCloseWidget
        keyboard.onShow = function(k)
            local r = shown(k)
            self:keyboardMoved()
            return r
        end
        keyboard.onCloseWidget = function(k)
            closed(k)
            self:keyboardMoved()
        end
    end
end

function Chat:lineHeight()
    if not self.line_h then
        local probe = TextBoxWidget:new{ text = "Ag", face = self.input_face, width = S(200), for_measurement_only = true }
        self.line_h = probe:getLineHeight()
        probe:free(true)
    end
    return self.line_h
end

--- The box grows with what is written, up to a few lines (then it scrolls).
function Chat:grow()
    local text = self.input:getText()
    local lines = 1
    if text ~= "" then
        local scroll_bar = require("ui/widget/scrolltextwidget")
        local inner_w = self.input_w - scroll_bar.scroll_bar_width - scroll_bar.text_scroll_span
        if text:find("\n", 1, true) or Theme.textWidth(text, self.input_face) > inner_w - S(16) then
            local probe = TextBoxWidget:new{
                text = text, face = self.input_face, for_measurement_only = true,
                width = inner_w,
            }
            lines = math.min(MAX_LINES, math.max(1, math.floor(probe:getTextHeight() / self:lineHeight() + 0.5)))
            probe:free(true)
        end
    end
    if lines ~= self.lines then
        self.lines = lines
        self.input.height = lines * self:lineHeight()
        self.input:initTextBox()
        self:refresh()
    end
end

--- A tap in the box (InputText asks its parent): the keyboard shows.
function Chat:onSwitchFocus(input)
    input.focused = true
    input:onShowKeyboard()
end

function Chat:getFocusableWidgetXY()
    return nil
end

function Chat:keyboardMoved()
    self:refresh()
end

--- The keyboard's top, when it shows.
function Chat:keyboardTop()
    local keyboard = self.input and self.input.keyboard
    if keyboard and keyboard:isVisible() and keyboard.dimen and keyboard.dimen.h > 0 then
        return Screen:getHeight() - keyboard.dimen.h
    end
    return nil
end

--- What is shown changed: laid out again, and the screen shows the newest.
function Chat:changed(keep_place)
    self.version = self.version + 1
    if not keep_place then
        self.stick = true
    end
    self:refresh()
end

function Chat:send()
    local text = self.input:getText():gsub("^%s+", ""):gsub("%s+$", "")
    local attached = self.attachment and self.attachment()
    if (text == "" and not attached) or (self.busy and self.busy()) then
        return
    end
    self.input:setText("")
    self:grow()
    self.input:onCloseKeyboard()
    self.onSend(text)
end

--- What the empty box says (it changes with a passage asked about, or without).
function Chat:setHint(text)
    if self.input.hint ~= text then
        self.input.hint = text
        self.input:initTextBox()
        self:refresh()
    end
end

--- Puts text back in the box (a message the AI could not answer).
function Chat:restore(text)
    if self.input:getText() == "" and text and text ~= "" then
        self.input:setText(text)
        self:grow()
    end
end

-- ---- Laying out what was said ----

function Chat:faces()
    if not self.f then
        -- At the size and weight of Settings › Text (k: the size's factor).
        local k = Theme.textScale()
        self.f = {
            text = Theme.reading("body", 15),
            bold = Theme.reading("bold", 15),
            small = Theme.reading("body", 13.5),
            small_bold = Theme.reading("bold", 13.5),
            where = Theme.reading("body", 12.5),
            quote = Theme.face(Theme.SERIF_ITALIC, 18 * k),
            link = Theme.reading("bold", 15),
            k = k,
        }
    end
    return self.f
end

--- A line of words, some bold, broken at width: { height, paint(bb, x, y, color) }.
local function words(parts, face, bold, width, line_h)
    local list = {}
    for _, part in ipairs(parts) do
        list[#list + 1] = { text = part.text, bold = part.bold }
    end
    local lines = Rich.wrap(list, face, bold, width)
    local ascent = Theme.ascent(face)
    local lead = math.floor((line_h - face.size * 1.3) / 2)
    return {
        height = #lines * line_h,
        paint = function(bb, x, y, color)
            for i, line in ipairs(lines) do
                for _, word in ipairs(line) do
                    Theme.text(bb, x + word.x, y + (i - 1) * line_h + lead + ascent, word.text, word.bold and bold or face, color)
                end
            end
        end,
    }
end

--- One part laid out across width: { height, gap (before it), paint(bb, x, y, p), taps(y) }.
function Chat:place(part, width, before)
    local p = Theme.palette()
    local f = self:faces()
    local after_me = before and before.kind == "me"
    local gap = not before and 0 or (part.kind == "me" or after_me) and S(22) or S(12)
    if part.kind == "me" then
        local inner = math.floor(width * 0.8) - S(32)
        local body = (part.text and part.text ~= "") and Rich.layout(part.text, inner, { face = f.text, bold = f.bold, line = S(22 * f.k) }) or nil
        local quote, where
        if part.quote then
            quote = Rich.layout(part.quote.text, inner - S(18), { face = f.quote, bold = f.quote, line = S(24 * f.k) })
            where = part.quote.where
        end
        local widest = 0
        local function measure(text, face)
            widest = math.max(widest, Theme.textWidth(text, face))
        end
        for _, run in ipairs(Rich.blocks(part.text or "")) do
            for _, line in ipairs(run.lines) do
                local text = {}
                for _, r in ipairs(line.runs) do
                    text[#text + 1] = r.text
                end
                measure(table.concat(text), f.text)
            end
        end
        if part.quote then
            -- The quote and its place stand off the bar beside them.
            widest = math.max(widest, Theme.textWidth(part.quote.text, f.quote) + S(18))
            if where then
                widest = math.max(widest, Theme.textWidth(where, f.where) + S(18))
            end
        end
        local bw = math.min(inner, widest) + S(32)
        local h = S(12)
        local quote_h = 0
        if quote then
            quote_h = quote.height + (where and S(22 * f.k) or 0)
            h = h + quote_h + (body and S(10) or 0)
        end
        if body then
            h = h + body.height
        end
        h = h + S(12)
        return {
            height = h, gap = gap,
            paint = function(bb, x, y)
                local bx = x + width - bw
                Theme.roundRect(bb, bx, y, bw, h, p.ink, S(18))
                local ty = y + S(12)
                if quote then
                    Theme.rect(bb, bx + S(16), ty + S(2), math.max(2, S(2)), quote_h - S(4), p.field)
                    quote.paint(bb, bx + S(30), ty, p.bg)
                    if where then
                        Theme.text(bb, bx + S(30), ty + quote.height + S(16 * f.k), where, f.where, p.field, bw - S(46))
                    end
                    ty = ty + quote_h + S(10)
                end
                if body then
                    body.paint(bb, bx + S(16), ty, p.bg)
                end
            end,
        }
    elseif part.kind == "step" then
        local text = words(part.parts, f.small, f.small_bold, width - S(28), S(20 * f.k))
        return {
            height = text.height, gap = gap,
            paint = function(bb, x, y)
                Theme.paintIcon(bb, part.icon or "read", x, y + S(1), S(18), p.hex.muted)
                text.paint(bb, x + S(28), y, p.muted)
            end,
        }
    elseif part.kind == "thinking" then
        return {
            height = S(20 * f.k), gap = gap,
            paint = function(bb, x, y)
                Theme.text(bb, x, y + S(15 * f.k), I18n.t("chat.thinking"), f.small, p.muted)
            end,
        }
    elseif part.kind == "reply" then
        local text = Rich.layout(part.text, width, { face = f.text, bold = f.bold, line = S(23 * f.k) })
        return {
            height = text.height, gap = gap,
            paint = function(bb, x, y)
                text.paint(bb, x, y, p.ink)
            end,
        }
    elseif part.kind == "note" or part.kind == "error" then
        local text = words({ { text = part.text } }, f.small, f.small_bold, width, S(20 * f.k))
        return {
            height = text.height, gap = gap,
            paint = function(bb, x, y)
                text.paint(bb, x, y, part.kind == "error" and p.abandoned or p.muted)
            end,
        }
    elseif part.kind == "books" then
        local row = S(64 * f.k)
        return {
            height = #part.books * row, gap = gap + S(4),
            paint = function(bb, x, y)
                for i, book in ipairs(part.books) do
                    local ry = y + (i - 1) * row
                    Covers.paint(bb, book, x, ry + math.floor((row - S(54)) / 2), S(36), S(54), false, S(3))
                    Theme.text(bb, x + S(52), ry + S(26 * f.k), book.title or "", f.text, p.ink, width - S(52))
                    local fraction = book.reading and book.reading.fraction
                    local line
                    if book.reading and book.reading.finishedAt then
                        line = I18n.t("chat.finished")
                    elseif fraction and fraction > 0 then
                        line = I18n.t("reader.percent", { percent = math.floor(fraction * 100 + 0.5) })
                    else
                        line = book.authors and book.authors[1] or ""
                    end
                    Theme.text(bb, x + S(52), ry + S(48 * f.k), line, f.small, p.muted, width - S(52))
                end
            end,
            taps = function(screen, x, y)
                for i, book in ipairs(part.books) do
                    screen:tap(x - S(8), y + (i - 1) * row, width + S(16), row, function()
                        if self.onOpen then
                            self.onOpen(book)
                        end
                    end)
                end
            end,
        }
    elseif part.kind == "link" then
        return {
            height = S(30 * f.k), gap = gap,
            paint = function(bb, x, y)
                local tw = Theme.text(bb, x, y + S(21 * f.k), part.label, f.link, p.brass_ink, width - S(30))
                Theme.paintIcon(bb, "arrow-forward", x + tw + S(8), y + S(15 * f.k) - S(10), S(20), p.hex.brass_ink)
            end,
            taps = function(screen, x, y)
                local tw = Theme.textWidth(part.label, f.link)
                screen:tap(x - S(8), y - S(6), tw + S(44), S(42), part.action)
            end,
        }
    elseif part.kind == "starters" then
        local row = S(56 * f.k)
        return {
            height = #part.list * (row + S(10)), gap = gap,
            paint = function(bb, x, y)
                for i, starter in ipairs(part.list) do
                    local ry = y + (i - 1) * (row + S(10))
                    Theme.border(bb, x, ry, width, row, math.max(1, S(1)), p.line, S(12))
                    Theme.paintIcon(bb, starter.icon, x + S(16), ry + math.floor((row - S(24)) / 2), S(24), p.hex.brass)
                    Theme.text(bb, x + S(54), ry + math.floor(row / 2) + S(7 * f.k), starter.text, f.text, p.ink, width - S(70))
                end
            end,
            taps = function(screen, x, y)
                for i, starter in ipairs(part.list) do
                    screen:tap(x, y + (i - 1) * (row + S(10)), width, row, function()
                        self.onSend(starter.text)
                    end)
                end
            end,
        }
    end
    return { height = 0, gap = 0, paint = function() end }
end

--- What was said, laid out for the width (again only when it changed).
function Chat:layout(width)
    if self.laid and self.laid.version == self.version and self.laid.width == width then
        return self.laid
    end
    local placed, y, before = {}, 0, nil
    for _, part in ipairs(self.parts() or {}) do
        local item = self:place(part, width, before)
        y = y + item.gap
        item.y = y
        y = y + item.height
        placed[#placed + 1] = item
        before = part
    end
    self.laid = { version = self.version, width = width, items = placed, height = y }
    return self.laid
end

-- ---- Painting ----

function Chat:paint(bb)
    local p = Theme.palette()
    local w, h = bb:getWidth(), bb:getHeight()
    Theme.rect(bb, 0, 0, w, h, p.bg)

    -- The box to write in, over the keyboard when it shows.
    local floor = self:keyboardTop() or h
    local attached = self.attachment and self.attachment()
    local text_h = self.lines * self:lineHeight()
    local pill_h = math.max(S(52), text_h + S(24))
    local pill_y = floor - S(14) - pill_h
    local attach_h = 0
    if attached then
        attach_h = S(58)
    end
    local area_top = S(HEADER) + 1
    local area_bottom = pill_y - S(12) - attach_h
    local width = w - 2 * S(PAD)
    local laid = self:layout(width)
    local height = area_bottom - area_top
    local content = laid.height + S(20) * 2
    self.scroll = { top = area_top, height = height, content = content }
    if self.stick then
        self.offset = math.max(0, content - height)
        self.stick = false
    end
    self.offset = math.max(0, math.min(math.max(0, content - height), self.offset or 0))

    local view = bb:viewport(0, area_top, w, height)
    local top = S(20) - self.offset
    for _, item in ipairs(laid.items) do
        local y = top + item.y
        if y + item.height > 0 and y < height then
            item.paint(view, S(PAD), y)
            if item.taps then
                -- Taps in the screen's own places, cut to what shows.
                local screen = self
                item.taps({
                    tap = function(_, tx, ty, tw, th, action)
                        local y0 = math.max(area_top, area_top + ty)
                        local y1 = math.min(area_bottom, area_top + ty + th)
                        if y1 > y0 then
                            screen:tap(tx, y0, tw, y1 - y0, action)
                        end
                    end,
                }, S(PAD), y)
            end
        end
    end

    -- The passage asked about, over the box, with its ✕.
    if attached then
        local ay = pill_y - S(8) - attach_h
        Theme.rect(bb, 0, ay - S(4), w, attach_h + S(12), p.bg)
        local f = self:faces()
        Theme.rect(bb, S(PAD), ay + S(6), math.max(2, S(2)), attach_h - S(12), p.field)
        Theme.text(bb, S(PAD) + S(14), ay + S(26), attached.text:gsub("%s+", " "), f.quote, p.ink, w - 2 * S(PAD) - S(60))
        Theme.text(bb, S(PAD) + S(14), ay + S(46), attached.where or "", f.where, p.muted, w - 2 * S(PAD) - S(60))
        local cx = w - S(PAD) - S(24)
        Theme.paintIcon(bb, "close", cx, ay + S(16), S(22), p.hex.muted)
        self:tap(cx - S(12), ay, S(48), attach_h, function()
            if self.onDetach then
                self.onDetach()
            end
            self:changed(true)
        end)
    end

    -- The pill: the box and the button that sends (or stops the answer).
    Theme.rect(bb, 0, pill_y - S(10), w, floor - pill_y + S(10), p.bg)
    local px, pw = S(16), w - S(32)
    Theme.border(bb, px, pill_y, pw, pill_h, math.max(1, S(1)), p.field, math.min(S(26), math.floor(pill_h / 2)))
    local size = self.input:getSize()
    self.input:paintTo(bb, px + S(22), pill_y + math.floor((pill_h - size.h) / 2))
    self:tap(px, pill_y, pw - S(56), pill_h, function()
        self.input:onShowKeyboard()
    end)
    local busy = self.busy and self.busy()
    local d = S(42)
    local bx, by = px + pw - S(6) - d, pill_y + pill_h - S(5) - d
    if busy and self.onStop then
        Theme.circle(bb, bx + math.floor(d / 2), by + math.floor(d / 2), math.floor(d / 2), p.brass)
        Theme.paintIcon(bb, "stop", bx + S(9), by + S(9), d - S(18), p.hex.bg)
        self:tap(bx - S(6), pill_y, d + S(12), pill_h, self.onStop)
    else
        local ready = not busy
        Theme.circle(bb, bx + math.floor(d / 2), by + math.floor(d / 2), math.floor(d / 2), ready and p.brass or p.soft)
        Theme.paintIcon(bb, "arrow-up", bx + S(9), by + S(9), d - S(18), p.hex.bg)
        self:tap(bx - S(6), pill_y, d + S(12), pill_h, function()
            self:send()
        end)
    end

    -- The header: the name, the chip, a new conversation and ✕.
    Theme.rect(bb, 0, 0, w, S(HEADER), p.bg)
    local right = w - S(PAD) + S(4)
    local icon = S(26)
    local function button(name, action, enabled)
        local x = right - icon
        Theme.paintIcon(bb, name, x, S(19), icon, enabled == false and p.hex.soft or p.hex.ink)
        if enabled ~= false then
            self:tap(x - S(12), 0, icon + S(24), S(HEADER), action)
        end
        right = x - S(22)
    end
    button("close", function()
        self:close()
    end)
    if self.onNew then
        button("add-comment", function()
            self.onNew()
        end, not busy and self.hasMessages and self.hasMessages())
    end
    if self.chip then
        local chip = self.chip()
        local face = Theme.face(Theme.SANS, 14)
        local tw = Theme.textWidth(chip.label, face)
        local cw, ch = tw + S(30) + S(24), S(36)
        local cx, cy = right - cw + S(4), math.floor((S(HEADER) - ch) / 2)
        Theme.border(bb, cx, cy, cw, ch, math.max(1, S(1)), p.field, math.floor(ch / 2))
        Theme.paintIcon(bb, chip.icon, cx + S(12), cy + S(8), S(20), busy and p.hex.soft or p.hex.ink)
        Theme.text(bb, cx + S(38), cy + S(24), chip.label, face, busy and p.soft or p.ink)
        if not busy then
            self:tap(cx, 0, cw, S(HEADER), chip.action)
        end
        right = cx - S(16)
    end
    Theme.text(bb, S(PAD), S(43), self.title or "", Theme.face(Theme.SERIF, 30), p.ink, right - S(PAD))
    Theme.rule(bb, S(HEADER))
end

function Chat:onScrolled()
    -- Moved by the finger: the newest no longer has to show.
    self.stick = false
end

function Chat:show()
    UIManager:show(self, "flashui")
    return self
end

function Chat:close()
    if self.closed then
        return
    end
    self.closed = true
    if self.input then
        self.input:onCloseKeyboard()
    end
    UIManager:close(self, "flashui")
    if self.onClose then
        self.onClose()
    end
end

return Chat
