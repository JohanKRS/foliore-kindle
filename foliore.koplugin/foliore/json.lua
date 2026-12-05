--[[--
JSON with the C decoder KOReader ships (rapidjson), with null read as nil.
]]
local rapidjson = require("rapidjson")

local Json = {}

local null = rapidjson.null

local function strip(value)
    if type(value) ~= "table" then
        return value
    end
    for key, item in pairs(value) do
        if item == null then
            value[key] = nil
        else
            strip(item)
        end
    end
    return value
end

function Json.decode(text)
    local ok, value = pcall(rapidjson.decode, text)
    if not ok or value == nil then
        return nil
    end
    return strip(value)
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
