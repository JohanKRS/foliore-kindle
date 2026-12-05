--[[--
The app's words, in the language the account chose in Foliore (the server
says which); before signing in, in the Kindle's language.
]]
local Settings = require("foliore/settings")

local I18n = {}

-- The words in each language (made by tools/i18n/strings.mjs from the web's translations).
local STRINGS = require("foliore/strings")

local device_language

--- The Kindle's own language (its locale file), for the screens before signing in.
local function kindleLanguage()
    local file = io.open("/var/local/system/locale", "r")
    if not file then
        return nil
    end
    local text = file:read("*a") or ""
    file:close()
    return text:match("LANG=([%a_%-]+)")
end

local function deviceLanguage()
    if device_language then
        return device_language
    end
    local device = kindleLanguage() or (G_reader_settings and G_reader_settings:readSetting("language")) or os.getenv("LANGUAGE") or ""
    device = device:gsub("_", "-")
    if STRINGS[device] then
        device_language = device
        return device_language
    end
    -- By the language alone: Portuguese is Brazil's, Chinese the simplified one.
    local base = device:match("^(%a%a)")
    local by_base = { pt = "pt-BR", zh = "zh-CN" }
    base = base and (by_base[base:lower()] or base:lower())
    device_language = (base and STRINGS[base]) and base or "en"
    return device_language
end

--- The language in use: the account's in Foliore, or the Kindle's.
function I18n.language()
    local chosen = Settings.get("language")
    if chosen and STRINGS[chosen] then
        return chosen
    end
    return deviceLanguage()
end

--- Which form a count takes in a language: "one" or "other" (CLDR's rules, as Intl.PluralRules).
local function plural(lang, n)
    if lang == "ja" or lang == "zh-CN" then
        return "other"
    end
    if lang == "pt-BR" or lang == "fr" then
        return math.floor(n) <= 1 and n >= 0 and "one" or "other"
    end
    return n == 1 and "one" or "other"
end

--[[--
The text for key, with %{name} filled from vars. With vars.count, the form
for that count (key.one, key.other) where the key has forms.
]]
function I18n.t(key, vars)
    local lang = I18n.language()
    local strings = STRINGS[lang] or STRINGS.en
    if vars and type(vars.count) == "number" then
        local form = key .. "." .. plural(lang, vars.count)
        local other = key .. ".other"
        if strings[form] or STRINGS.en[form] or strings[other] then
            key = (strings[form] or STRINGS.en[form]) and form or other
        end
    end
    local text = strings[key] or STRINGS.en[key] or key
    if vars then
        text = text:gsub("%%{(%w+)}", function(name)
            local value = vars[name]
            return value ~= nil and tostring(value) or ""
        end)
    end
    return text
end

--- Months, days, hours and number signs in the interface's language.
function I18n.formats()
    return require("foliore/dates").format(I18n.language())
end

--- A number as the language writes it: 1234.5 → "1.234,5" in Portuguese (digits: decimals kept, at most).
function I18n.number(value, digits)
    local f = I18n.formats()
    local scale = 10 ^ (digits or 0)
    local rounded = math.floor(value * scale + 0.5) / scale
    local whole = math.floor(math.abs(rounded))
    local text = tostring(whole)
    if f.group ~= "" and (whole >= 10000 or (whole >= 1000 and f.group4)) then
        text = text:reverse():gsub("(%d%d%d)", "%1" .. f.group:reverse()):reverse()
        if text:sub(1, #f.group) == f.group then
            text = text:sub(#f.group + 1)
        end
    end
    local fraction = math.abs(rounded) - whole
    if digits and digits > 0 and fraction > 1e-9 then
        local decimals = string.format("%." .. digits .. "f", fraction):sub(3):gsub("0+$", "")
        text = text .. f.decimal .. decimals
    end
    return (rounded < 0 and "-" or "") .. text
end

--- A time spent: 3725 seconds → "1 h 2 min"; under a minute, "1 min".
function I18n.duration(seconds)
    local f = I18n.formats()
    local minutes = math.max(1, math.floor(seconds / 60 + 0.5))
    local hours = math.floor(minutes / 60)
    local rest = minutes % 60
    if hours == 0 then
        return string.format(f.minute, rest)
    end
    local text = string.format(f.hour, hours):gsub("%d+", I18n.number(hours), 1)
    if rest == 0 then
        return text
    end
    return text .. " " .. string.format(f.minute, rest)
end

--- The text for a server's error code.
function I18n.error(code)
    local key = "error." .. tostring(code or "unknown")
    local text = I18n.t(key)
    if text == key then
        return I18n.t("error.unknown")
    end
    return text
end

return I18n
