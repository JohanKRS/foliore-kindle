--[[--
JSON with the C decoder KOReader ships (rapidjson), with null read as nil.
]]
local rapidjson = require("rapidjson")

local Json = {}

local null = rapidjson.null

local function strip(value, strict)
    if type(value) ~= "table" then
        return value
    end
    local mt = getmetatable(value)
    local array = mt and mt.__jsontype == "array"
    for key, item in pairs(value) do
        if item == null then
            if strict and array then return nil end
            value[key] = nil
        else
            if type(item) == "table" and not strip(item, strict) then return nil end
        end
    end
    return value
end

function Json.decode(text, strict, keep_nulls)
    local ok, value = pcall(rapidjson.decode, text)
    if not ok or value == nil then
        return nil
    end
    return keep_nulls and value or strip(value, strict)
end

function Json.encode(value)
    return rapidjson.encode(value)
end

-- A whole number rapidjson wrote as a double: "1796594605000.0", "1.796594605e+12".
local function whole(number)
    if not number:find("[%.eE]") then
        return number
    end
    local value = tonumber(number)
    if value and value == math.floor(value) and math.abs(value) < 2 ^ 53 then
        return string.format("%.0f", value)
    end
    return number
end

--[[--
JSON with whole numbers written as such. On the Kindle (a 32-bit LuaJIT)
rapidjson writes a whole number past 2^31 as a double ("1796594605000.0"),
and Foliore's server takes times in milliseconds only as whole numbers: it
refused every place read the Kindle sent. Strings stay as they are.
]]
function Json.encodeWhole(value)
    local text = rapidjson.encode(value)
    if type(text) ~= "string" or not text:find("%d[%.eE]") then
        return text
    end
    local out, i, n = {}, 1, #text
    while i <= n do
        local quote = text:find('"', i, true) or n + 1
        out[#out + 1] = text:sub(i, quote - 1):gsub("%-?%d+[%.%deE%+%-]*", whole)
        if quote > n then
            break
        end
        -- A string, as it is, up to its closing quote.
        local j = quote + 1
        while j <= n do
            local c = text:byte(j)
            if c == 92 then
                j = j + 2
            elseif c == 34 then
                break
            else
                j = j + 1
            end
        end
        out[#out + 1] = text:sub(quote, j)
        i = j + 1
    end
    return table.concat(out)
end

--- An empty JSON object (an empty Lua table would be an array).
function Json.object()
    return rapidjson.object()
end

--- A JSON array, even when empty: list as it is.
function Json.array(list)
    return rapidjson.array(list or {})
end

return Json
