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

--- An empty JSON object (an empty Lua table would be an array).
function Json.object()
    return rapidjson.object()
end

--- A JSON array, even when empty: list as it is.
function Json.array(list)
    return rapidjson.array(list or {})
end

return Json
