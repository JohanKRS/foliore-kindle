-- Run blocking network and filesystem work in a child. Only the parent
-- changes application state. Read the pipe as soon as the reply is ready,
-- including replies larger than the pipe buffer.
local ffi = require("ffi")
local ffiUtil = require("ffi/util")
local Json = require("foliore/json")
local UIManager = require("ui/uimanager")
local Trapper = require("ui/trapper")
local socket = require("socket")

local Network = {}
local active, generation = {}, 0
local owners = setmetatable({}, { __mode = "k" })

function Network.defer(fn, delay)
    local epoch = generation
    UIManager:scheduleIn(delay or 0, function()
        if generation ~= epoch then return end
        Trapper:wrap(function()
            owners[coroutine.running()] = epoch
            fn()
        end)
    end)
end

function Network.cancel()
    generation = generation + 1
    for job in pairs(active) do
        if not job.stopped then
            job.stopped = "cancelled"
            ffiUtil.terminateSubProcess(job.pid)
        end
    end
end

function Network.run(task, timeout, cancelled)
    local caller = assert(coroutine.running(), "network request outside its worker")
    if owners[caller] ~= generation then return { error = "cancelled" } end
    local pid, fd = ffiUtil.runInSubProcess(function(_, output)
        local ok, answer = pcall(task)
        ffiUtil.writeToFD(output, Json.encode(ok and answer or { error = "network" }), true)
    end, true)
    if not pid then return { error = "network" } end
    local job, deadline = { pid = pid }, socket.gettime() + timeout
    active[job] = true
    local chunks, buffer = {}, ffi.new("char[65536]")
    local function poll()
        local abort = cancelled and cancelled()
        if not job.stopped and (abort or socket.gettime() >= deadline) then
            job.stopped = abort and "cancelled" or "network"
            ffiUtil.terminateSubProcess(pid)
        end
        local done = ffiUtil.isSubProcessDone(pid)
        local available = ffiUtil.getNonBlockingReadSize(fd) or 0
        if done then
            chunks[#chunks + 1] = ffiUtil.readAllFromFD(fd) or ""
            active[job] = nil
            local result = not job.stopped and Json.decode(table.concat(chunks))
            local ok, err = coroutine.resume(caller, result or { error = job.stopped or "network" })
            if not ok then require("logger").warn("Foliore: worker callback failed", err) end
        else
            if available > 0 then
                local n = tonumber(ffi.C.read(fd, buffer, math.min(available, 65536)))
                if n > 0 then chunks[#chunks + 1] = ffi.string(buffer, n) end
            end
            UIManager:scheduleIn(available > 0 and 0 or 0.08, poll)
        end
    end
    UIManager:scheduleIn(0.02, poll)
    return coroutine.yield()
end

return Network
