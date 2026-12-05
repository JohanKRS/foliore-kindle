--[[--
Requests to the Foliore server (docs/devices.md in foliore-web).

Every request carries X-Foliore-Request; a signed-in one carries the device's
token in the Authorization header, and in X-Foliore-Device too, for hosts that
drop Authorization. Requests block until they end: callers run them one per
tick of the UI, or with the screen showing that it works.
]]
local Device = require("device")
local Json = require("foliore/json")
local Settings = require("foliore/settings")
local http = require("socket.http")
local logger = require("logger")
local ltn12 = require("ltn12")
local socket = require("socket")
local socketutil = require("socketutil")

local Api = {}

--- The server's address as typed ("books.example.org/library") as a URL ending in "/".
function Api.normalize(address)
    local text = (address or ""):gsub("^%s+", ""):gsub("%s+$", "")
    if text == "" then
        return nil
    end
    if not text:match("^%a[%w+.-]*://") then
        text = "https://" .. text
    end
    text = text:gsub("index%.php.*$", "")
    if text:sub(-1) ~= "/" then
        text = text .. "/"
    end
    return text
end

local function encode(value)
    return (tostring(value):gsub("[^%w%-_%.~]", function(c)
        return string.format("%%%02X", string.byte(c))
    end))
end

function Api.url(server, route, query)
    local url = server .. "index.php?api=" .. route
    if query then
        local keys = {}
        for key in pairs(query) do
            table.insert(keys, key)
        end
        table.sort(keys)
        for _, key in ipairs(keys) do
            url = url .. "&" .. encode(key) .. "=" .. encode(query[key])
        end
    end
    return url
end

local function deviceName()
    local model = Device.model or "Kindle"
    if Device:isKindle() then
        return model:gsub("^Kindle", "Kindle "):gsub("%s+", " ")
    end
    return "KOReader (" .. model .. ")"
end

Api.deviceName = deviceName

--[[--
One request. options:
  method ("GET"), route, query, body (a table, sent as JSON), server and token
  (the signed-in ones by default), etag (sent as If-None-Match), file (a path:
  the answer's body is written there, through a temporary file, when it is 200),
  timeout ({ block, total } seconds), headers (more headers).
Returns a table: status (nil when the server could not be reached), json (the
decoded body), headers, error (the server's error code, or "network").
]]
function Api.request(options)
    local server = options.server or Settings.get("server")
    local token = options.token
    if token == nil then
        token = Settings.get("token")
    end
    local headers = {
        ["X-Foliore-Request"] = "1",
        ["Accept"] = "application/json",
    }
    if token and token ~= false then
        headers["Authorization"] = "Bearer " .. token
        headers["X-Foliore-Device"] = token
    end
    if options.etag then
        headers["If-None-Match"] = options.etag
    end
    for name, value in pairs(options.headers or {}) do
        headers[name] = value
    end
    local source
    local method = options.method or "GET"
    if method == "POST" then
        local body = Json.encode(options.body or Json.object())
        headers["Content-Type"] = "application/json"
        headers["Content-Length"] = tostring(#body)
        source = ltn12.source.string(body)
    end

    local chunks = {}
    local temporary, handle
    local sink
    if options.file then
        temporary = options.file .. ".part"
        handle = io.open(temporary, "wb")
        if not handle then
            return { error = "disk" }
        end
        sink = ltn12.sink.file(handle)
    else
        sink = ltn12.sink.table(chunks)
    end

    local timeout = options.timeout or (options.file and { 20, 600 } or { 15, 60 })
    socketutil:set_timeout(timeout[1], timeout[2])
    local url = Api.url(server, options.route, options.query)
    local code, response_headers, status = socket.skip(1, http.request{
        url = url,
        method = method,
        headers = headers,
        source = source,
        sink = sink,
    })
    socketutil:reset_timeout()

    if options.file then
        -- ltn12.sink.file closes the handle when the body ends.
        pcall(function() handle:close() end)
    end
    if type(code) ~= "number" or response_headers == nil then
        logger.warn("Foliore: no answer from", url, status or code)
        if temporary then
            os.remove(temporary)
        end
        return { error = "network" }
    end

    local result = { status = code, headers = response_headers }
    if options.file then
        if code == 200 then
            os.remove(options.file)
            local ok = os.rename(temporary, options.file)
            if not ok then
                result.error = "disk"
            end
        else
            os.remove(temporary)
        end
        return result
    end
    local text = table.concat(chunks)
    if text ~= "" then
        result.json = Json.decode(text)
    end
    if code >= 400 then
        local err = result.json and result.json.error
        result.error = type(err) == "table" and err.code or ("http_" .. code)
        result.details = type(err) == "table" and err or nil
        logger.warn("Foliore:", method, options.route, code, result.error)
    end
    return result
end

--- A header of an answer, whatever its case.
function Api.header(result, name)
    if not result or not result.headers then
        return nil
    end
    local wanted = name:lower()
    for key, value in pairs(result.headers) do
        if key:lower() == wanted then
            return value
        end
    end
    return nil
end

return Api
