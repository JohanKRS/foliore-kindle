--[[--
How Foliore's books are set in the reader: the type and its size, the space
between lines, the margins, justified or not, and light or dark (the reading's
own, apart from the interface's). One choice for every book, kept on the
device: each book opens with it, and a change in the options
(reader/options.lua) is set at once.

Always: no hyphenation, no widow or orphan lines, the publisher's fonts and
line heights give way to the choice, unless the book's own formatting is
chosen (then only the size and the margins are Foliore's).
]]
local Device = require("device")
local Event = require("ui/event")
local Settings = require("foliore/settings")
local logger = require("logger")
local Screen = Device.screen

local Typography = {}

Typography.DEFAULTS = {
    size = 18,
    font = "serif",
    spacing = "normal",
    margins = "medium",
    justify = true,
    -- Links like the words around them: no colour, underline, bold or italics of their own.
    plain_links = false,
    -- The book's own type, sizes, spacing and colours instead of the choices above (the margins stay Foliore's).
    publisher = false,
    dark = false,
    -- The reading line at the foot of the page (reader/footer.lua): what it shows.
    line_chapter = true,
    line_pages = false,
    line_percent = true,
    line_bar = false,
    -- Whose progress the pages, the percent and the bar count: the book's (as the web's) or the chapter's.
    line_scope = "book",
}
Typography.MIN_SIZE = 12
Typography.MAX_SIZE = 40

-- The height of a line, in the type's size (as CSS writes it).
local SPACING = { tight = 1.35, normal = 1.55, wide = 1.8 }
-- The margins, in the mockups' units (a screen 632 wide): the sides by choice; the top;
-- the bottom over the reading line (reader/footer.lua).
local SIDES = { narrow = 24, medium = 46, wide = 72 }
local TOP = 38
local BOTTOM = 54
-- The type, by choice: the first the device has (Bookerly and Amazon Ember are the Kindle's own).
local FONTS = {
    serif = { "Bookerly", "Literata", "Noto Serif", "FreeSerif" },
    sans = { "Amazon Ember", "Noto Sans", "FreeSans" },
    mono = { "Droid Sans Mono", "Noto Sans Mono", "FreeMono" },
}

local cached_prefs
local LAYOUT_KEYS = { size = true, font = true, spacing = true, margins = true, justify = true, publisher = true }
Typography.version = 0

--- The choice as it is now (each value checked, the defaults for what is missing).
function Typography.prefs()
    if cached_prefs then
        return cached_prefs
    end
    local saved = Settings.get("reader")
    local prefs = {}
    for key, default in pairs(Typography.DEFAULTS) do
        local value
        if type(saved) == "table" then
            value = saved[key]
        end
        if value == nil or type(value) ~= type(default) then
            value = default
        end
        prefs[key] = value
    end
    prefs.size = math.max(Typography.MIN_SIZE, math.min(Typography.MAX_SIZE, math.floor(prefs.size)))
    if not SPACING[prefs.spacing] then
        prefs.spacing = Typography.DEFAULTS.spacing
    end
    if not SIDES[prefs.margins] then
        prefs.margins = Typography.DEFAULTS.margins
    end
    if not FONTS[prefs.font] then
        prefs.font = Typography.DEFAULTS.font
    end
    cached_prefs = prefs
    return prefs
end

function Typography.set(key, value)
    local cur = Typography.prefs()
    if cur[key] == value then
        return
    end
    local prefs = {}
    for k, v in pairs(cur) do
        prefs[k] = v
    end
    prefs[key] = value
    cached_prefs = nil
    Settings.set("reader", prefs)
    if LAYOUT_KEYS[key] then
        Typography.version = Typography.version + 1
    end
end

local faces

--- The engine's name of the type chosen: the first of its kind the device has.
function Typography.face(font)
    if not faces then
        faces = {}
        local ok, cre = pcall(function()
            return require("document/credocument"):engineInit()
        end)
        if ok and cre then
            for _, name in ipairs(cre.getFontFaces()) do
                faces[name] = true
            end
        else
            logger.warn("Foliore: the reader's fonts could not be listed", cre)
        end
    end
    local list = FONTS[font] or FONTS.serif
    for _, name in ipairs(list) do
        if faces[name] then
            return name
        end
    end
    return list[#list]
end

--- From the mockups' units to KOReader's (which it scales by the screen's shorter side over 600).
local function units(px)
    return math.floor(px * 600 / 632 + 0.5)
end

--- The page's margins (left, top, right, bottom) in KOReader's units.
function Typography.margins(prefs)
    local side = units(SIDES[prefs.margins])
    return { side, units(TOP), side, units(BOTTOM) }
end

--[[--
The CSS over the book's: the type and the line height everywhere (keeping
code in a monospace type), justified or set left, no widow or orphan lines,
the page's margins Foliore's alone (as the web does, the book's own on
its body are let go), and links as plain text when chosen. With the book's
own formatting, only the margins, the lines kept together and the links.
]]
function Typography.css(prefs)
    local align = prefs.justify and "justify" or "left"
    local rules = {
        "body { margin: 0 !important; padding: 0 !important; }",
        "body { orphans: 2; widows: 2; }",
        "DocFragment { orphans: 2 !important; widows: 2 !important; }",
    }
    if not prefs.publisher then
        rules[#rules + 1] = "* { font-family: inherit !important; }"
        rules[#rules + 1] = "listing, plaintext, xmp, samp, tt, kbd, pre, code { font-family: monospace !important; }"
        rules[#rules + 1] = "body { line-height: " .. SPACING[prefs.spacing] .. " !important; }"
        rules[#rules + 1] = "body * { line-height: inherit !important; }"
        rules[#rules + 1] = "sub, sup { line-height: 0 !important; }"
        rules[#rules + 1] = "body, p, li { text-align: " .. align .. " !important; }"
    end
    if prefs.plain_links then
        -- As the web's Links as plain text: the engine's own navy, the book's colour and underline go; bold or
        -- italic words inside a link stay, a note's number stays raised, and a tap still follows the link.
        rules[#rules + 1] = "a[href], a[href] * { color: inherit !important; text-decoration: none !important;"
            .. " background-color: transparent !important; border-bottom: none !important; }"
        rules[#rules + 1] = "a[href] { font-weight: inherit !important; font-style: inherit !important; }"
    end
    return table.concat(rules, "\n")
end

--[[--
A book about to open (its settings read, nothing laid out yet): set as chosen.
config: the book's DocSettings, as KOReader reads them next.
]]
function Typography.prepare(config)
    local prefs = Typography.prefs()
    local margins = Typography.margins(prefs)
    config:saveSetting("copt_view_mode", 0)
    config:saveSetting("copt_font_size", prefs.size)
    config:saveSetting("copt_line_spacing", 100)
    config:saveSetting("copt_h_page_margins", { margins[1], margins[3] })
    config:saveSetting("copt_t_page_margin", margins[2])
    config:saveSetting("copt_b_page_margin", margins[4])
    config:saveSetting("copt_sync_t_b_page_margins", 0)
    config:saveSetting("copt_status_line", 1)
    config:saveSetting("copt_nightmode_images", 1)
    config:saveSetting("font_face", Typography.face(prefs.font))
    config:makeFalse("hyphenation")
    config:delSetting("style_tweaks")
    config:saveSetting("book_style_tweak", Typography.css(prefs))
    config:makeTrue("book_style_tweak_enabled")
end

--- Sets a change of the options (what: the key changed) in the book open in the reader (its ReaderUI).
function Typography.apply(ui, what)
    local prefs = Typography.prefs()
    local document = ui.document
    local configurable = document.configurable
    if what == "size" then
        configurable.font_size = prefs.size
        document:setFontSize(Screen:scaleBySize(prefs.size))
        ui:handleEvent(Event:new("UpdatePos"))
    elseif what == "font" then
        ui:handleEvent(Event:new("SetFont", Typography.face(prefs.font)))
    elseif what == "margins" then
        local margins = Typography.margins(prefs)
        configurable.h_page_margins = { margins[1], margins[3] }
        configurable.t_page_margin, configurable.b_page_margin = margins[2], margins[4]
        ui.typeset.unscaled_margins = margins
        ui:handleEvent(Event:new("SetPageMargins", margins))
    elseif what == "spacing" or what == "justify" or what == "plain_links" or what == "publisher" then
        ui.styletweak.book_style_tweak = Typography.css(prefs)
        ui.styletweak.book_style_tweak_enabled = true
        ui.styletweak:updateCssText(true)
    elseif what == "dark" then
        Typography.night(ui, prefs.dark)
    elseif what:match("^line") then
        -- The line under the page, and the bar at the foot when it is open over the line (it says the progress too).
        local h = math.max(require("foliore/reader/footer").height(), require("foliore/reader/controls").bottomHeight())
        require("ui/uimanager"):setDirty(ui, "ui", require("ui/geometry"):new{
            x = 0, y = Screen:getHeight() - h, w = Screen:getWidth(), h = h })
    end
end

--[[--
Restore defaults: every choice back to Foliore's own. Returns the keys that
changed, for Typography.applyAll.
]]
function Typography.reset()
    local before = Typography.prefs()
    local changed = {}
    local prefs = {}
    for key, default in pairs(Typography.DEFAULTS) do
        prefs[key] = default
        if before[key] ~= default then
            changed[#changed + 1] = key
        end
    end
    if #changed > 0 then
        cached_prefs = nil
        Settings.set("reader", prefs)
        Typography.version = Typography.version + 1
    end
    table.sort(changed)
    return changed
end

--- Sets several changes in the book open (its ReaderUI), each once: the book's CSS once for all of its keys.
function Typography.applyAll(ui, keys)
    local css_done, line_done = false, false
    for _, key in ipairs(keys) do
        local css = key == "spacing" or key == "justify" or key == "plain_links" or key == "publisher"
        local line = key:match("^line") ~= nil
        if not ((css and css_done) or (line and line_done)) then
            css_done, line_done = css_done or css, line_done or line
            local ok, err = pcall(Typography.apply, ui, key)
            if not ok then
                logger.warn("Foliore: the reading option could not be set", key, err)
            end
        end
    end
end

--[[--
The reading dark or light: KOReader's night mode, which inverts the screen
(the book's pictures stay as they are). Only while a book is open: the
interface has its own dark palette.
]]
function Typography.night(ui, on)
    if (Screen.night_mode and true or false) ~= (on and true or false) then
        ui:handleEvent(Event:new("ToggleNightMode"))
    end
end

return Typography
