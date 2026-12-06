--[[--
Licenses and acknowledgements (Settings › About): the app's license and those
of the work it carries (KOReader, Cormorant Garamond, Noto Sans and Serif, Material Icons, the
dictionaries from Wiktionary), then thanks, as the README has them. A page
that scrolls.
]]
local Base = require("foliore/ui/base")
local Chrome = require("foliore/ui/chrome")
local I18n = require("foliore/i18n")
local Theme = require("foliore/theme")

local S = Theme.S

local PAD = 32

local Licenses = Base:extend{
    name = "foliore_licenses",
}

--- What the page says: each work with its license (SPDX names, the same in every language), then the thanks.
local function entries()
    return {
        { name = I18n.t("licenses.app"), license = "GPL-3.0" },
        { name = "KOReader v2026.07.2", license = "AGPL-3.0 · koreader.rocks" },
        { name = "Cormorant Garamond", license = "OFL-1.1 · Cormorant Project Authors" },
        { name = "Noto Sans · Noto Serif", license = "OFL-1.1 · Noto Project Authors" },
        { name = "Material Icons", license = "Apache-2.0 · Google" },
        { name = I18n.t("about.wiktionaryName"), license = "CC BY-SA 4.0", text = I18n.t("about.wiktionary") },
    }
end

-- Marks that never begin a line (Chinese and Japanese).
local CLOSING = { ["、"] = true, ["。"] = true, ["，"] = true, ["；"] = true, ["："] = true, ["）"] = true, ["」"] = true, ["』"] = true }

--- Whether a character is one of Chinese or Japanese, which lines may break around.
local function wide(char)
    local lead = char:byte(1)
    return #char == 3 and ((lead >= 0xE3 and lead <= 0xE9) or lead == 0xEF)
end

--- The text as words (and single Chinese or Japanese characters), each knowing whether a space comes before it.
local function units(text)
    local list = {}
    local word, word_space, space = nil, false, false
    local function flush()
        if word then
            list[#list + 1] = { text = word, space = word_space }
            word = nil
        end
    end
    for char in text:gmatch("[%z\1-\127\194-\244][\128-\191]*") do
        if char:match("^%s$") then
            flush()
            space = true
        elseif wide(char) then
            flush()
            list[#list + 1] = { text = char, space = space, wide = true }
            space = false
        elseif word then
            word = word .. char
        else
            word, word_space, space = char, space, false
        end
    end
    flush()
    return list
end

local function join(line)
    local parts = {}
    for i, unit in ipairs(line) do
        parts[#parts + 1] = (i > 1 and unit.space) and " " .. unit.text or unit.text
    end
    return table.concat(parts)
end

--[[--
Text in lines no wider than width: at spaces, and between the characters of
Chinese and Japanese (not before a closing mark). A last line of one word
takes the word before it along, so no paragraph ends on a word alone.
]]
local function wrap(text, face, width)
    local space_w = Theme.textWidth(" ", face)
    local lines, line, line_w = {}, {}, 0
    for _, unit in ipairs(units(text)) do
        local uw = Theme.textWidth(unit.text, face)
        local add = (#line > 0 and unit.space) and (space_w + uw) or uw
        if #line > 0 and not CLOSING[unit.text] and line_w + add > width then
            lines[#lines + 1] = line
            line = { unit }
            line_w = uw
        else
            line[#line + 1] = unit
            line_w = line_w + add
        end
    end
    if #line > 0 then
        lines[#lines + 1] = line
    end
    local n = #lines
    if n >= 2 and #lines[n] == 1 and not lines[n][1].wide and #lines[n - 1] > 1 then
        local moved = { lines[n - 1][#lines[n - 1]], lines[n][1] }
        if Theme.textWidth(join(moved), face) <= width then
            lines[n - 1][#lines[n - 1]] = nil
            lines[n] = moved
        end
    end
    local out = {}
    for i, each in ipairs(lines) do
        out[i] = join(each)
    end
    return out
end

--- The page laid out once: lines with their face, colour and place from the top of what scrolls.
function Licenses:layout(width)
    -- At the size and weight of Settings › Text (k: the size's factor).
    local k = Theme.textScale()
    local f = {
        name = Theme.reading("bold", 16),
        license = Theme.reading("body", 14),
        text = Theme.reading("body", 14),
        heading = Theme.reading("serif", 24),
    }
    local p = Theme.palette()
    local lines = {}
    local y = 8
    local function add(text, face, color, height)
        lines[#lines + 1] = { text = text, face = face, color = color, y = y }
        y = y + height * k
    end
    local function paragraph(text, face, color)
        for _, line in ipairs(wrap(text, face, width)) do
            add(line, face, color, 21)
        end
    end
    for i, entry in ipairs(entries()) do
        y = y + (i == 1 and 6 or 18)
        add(entry.name, f.name, p.ink, 24)
        add(entry.license, f.license, p.muted, 21)
        if entry.text then
            y = y + 4
            paragraph(entry.text, f.text, p.ink)
        end
        lines[#lines].rule = true
    end
    y = y + 34
    add(I18n.t("licenses.thanksTitle"), f.heading, p.ink, 36)
    paragraph(I18n.t("licenses.thanks"), f.text, p.ink)
    y = y + 14
    paragraph(I18n.t("licenses.independent"), f.text, p.muted)
    self.lines = lines
    self.k = k
    self.content = S(y + 24)
end

function Licenses:paint(bb)
    local p = Theme.palette()
    local w, h = bb:getWidth(), bb:getHeight()
    Theme.rect(bb, 0, 0, w, h, p.bg)
    local left = S(PAD)
    if not self.lines then
        self:layout(w - 2 * left)
    end

    -- What scrolls, under the header.
    local top = S(Chrome.HEADER)
    self.scroll = { top = top, height = h - top, content = self.content }
    for _, line in ipairs(self.lines) do
        local y = top + S(line.y) - self.offset
        if y > top - S(30) and y < h then
            Theme.text(bb, left, y + S(18 * self.k), line.text, line.face, line.color)
            if line.rule then
                Theme.rect(bb, left, y + S(30 * self.k), w - 2 * left, math.max(1, S(1)), p.line)
            end
        end
    end

    -- ← Licenses and acknowledgements
    Theme.rect(bb, 0, 0, w, top, p.bg)
    local icon = S(26)
    Theme.paintIcon(bb, "back", S(36), S(19), icon, p.hex.ink)
    local title_x = S(36) + icon + S(14)
    Theme.text(bb, title_x, S(42), I18n.t("licenses.title"), Theme.face(Theme.SERIF, 26), p.ink, w - title_x - S(PAD))
    self:tap(0, 0, w, top, self.onBack)
    Theme.rect(bb, 0, top - math.max(1, S(1)), w, math.max(1, S(1)), p.rule)
end

return Licenses
