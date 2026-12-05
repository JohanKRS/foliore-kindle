--[[--
The account's AI, as the Kindle talks with it (docs/devices.md in
foliore-web): whether there is a key (the ✦ shows only then), the
conversations, and the requests that wait for the AI, which go in the
background on the server (X-Foliore-Background) and are followed with
jobs/result a few seconds apart, so the screen stays free between them.
]]
local Api = require("foliore/api")
local Store = require("foliore/store")
local UIManager = require("ui/uimanager")
local logger = require("logger")

local Ai = {}

-- How often a request in the background, or a conversation the AI works on, is asked again.
Ai.FOLLOW = 2
-- Tries without the network before a request in the background is given up.
local RETRIES = 4

--- Whether the account has a key: the ✦ and its conversations show.
function Ai.keyed()
    local status = Store.get("ai")
    return status ~= nil and status.key == true
end

--- Whether the conversation in the reader can be had: it takes OpenAI's key (as on the web).
function Ai.reader()
    local status = Store.get("ai")
    return status ~= nil and status.key == true and status.openai == true
end

--- Asks the server whether the account has a key (at each sync). False when it did not answer.
function Ai.refresh()
    local result = Api.request({ route = "ai", timeout = { 10, 20 } })
    local status = result.status == 200 and result.json and result.json.ai
    if type(status) ~= "table" then
        return false
    end
    Store.set("ai", { key = status.hasApiKey == true, openai = status.hasOpenAiKey == true })
    return true
end

--[[--
A request that waits for the AI, in the background: done(result) runs with the
answer the request would have had (result.json; result.error and
result.status when it failed). Returns a function that stops following it.
]]
function Ai.background(route, body, done)
    local alive = true
    local misses = 0
    local function finish(result)
        if alive then
            alive = false
            done(result)
        end
    end
    local function follow(id)
        if not alive then
            return
        end
        local result = Api.request({ method = "POST", route = "jobs/result", body = { id = id }, timeout = { 10, 20 } })
        if not alive then
            return
        end
        if result.error == "network" then
            misses = misses + 1
            if misses >= RETRIES then
                return finish(result)
            end
        elseif result.status == 202 then
            misses = 0
        else
            return finish(result)
        end
        UIManager:scheduleIn(Ai.FOLLOW, function()
            follow(id)
        end)
    end
    UIManager:nextTick(function()
        if not alive then
            return
        end
        -- A server that can't answer before the work ends (PHP in Apache) keeps this request open until then.
        local result = Api.request({ method = "POST", route = route, body = body, headers = { ["X-Foliore-Background"] = "1" },
            timeout = { 20, 300 } })
        local job = result.json and type(result.json.background) == "table" and result.json.background.id
        if (result.status == 202 or result.status == 200) and type(job) == "string" then
            UIManager:scheduleIn(result.status == 202 and Ai.FOLLOW or 0, function()
                follow(job)
            end)
        else
            finish(result)
        end
    end)
    return function()
        alive = false
    end
end

--- Starts the processes the server could not start itself (kick: id → count), without waiting for them.
function Ai.kick(kick)
    for id, count in pairs(type(kick) == "table" and kick or {}) do
        for _ = 1, math.min(tonumber(count) or 0, 3) do
            Ai.background("ai/conversation-run", { id = id }, function(result)
                if result.error then
                    logger.warn("Foliore: a conversation's work did not start", result.error)
                end
            end)
        end
    end
end

--- A request about the conversations: done(result) on the next tick.
function Ai.call(route, body, done)
    UIManager:nextTick(function()
        local result = Api.request({ method = body and "POST" or "GET", route = route, body = body, timeout = { 10, 30 } })
        if result.json and result.json.kick then
            Ai.kick(result.json.kick)
        end
        done(result)
    end)
end

--- The conversations the Kindle can show, newest first: about the library, and about books it has.
function Ai.shown(conversations)
    local list = {}
    for _, conversation in ipairs(type(conversations) == "table" and conversations or {}) do
        if conversation.kind == "library" or (conversation.kind == "reader" and type(conversation.bookIds) == "table"
            and conversation.bookIds[1] and Store.book(conversation.bookIds[1])) then
            list[#list + 1] = conversation
        end
    end
    return list
end

--- The conversations, kept for the ✦'s menu to show at once; done(list) with what came.
function Ai.list(done)
    Ai.call("ai/conversations", nil, function(result)
        if result.status == 200 and result.json and type(result.json.conversations) == "table" then
            local list = Ai.shown(result.json.conversations)
            Store.set("conversations", list)
            Store.save()
            done(list)
        else
            done(nil, result.error)
        end
    end)
end

--- The conversations last seen, without asking.
function Ai.kept()
    return Store.get("conversations") or {}
end

return Ai
