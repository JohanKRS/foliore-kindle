--[[--
Foliore as KOReader sees it: a plugin, loaded with the reader. The screens
themselves (sign-in, library, book's page) open instead of KOReader's file
browser, through patches/2-foliore.lua; in the reader the plugin keeps the
place read and the time in step with the server (foliore/reader/reading.lua).
]]
local WidgetContainer = require("ui/widget/container/widgetcontainer")
local logger = require("logger")

local Foliore = WidgetContainer:extend{
    name = "foliore",
    is_doc_only = true,
}

function Foliore:init()
end

--- Runs a step of the reading, never letting an error of Foliore's stop the reader.
function Foliore:each(method)
    if not self.reading then
        return
    end
    local ok, err = pcall(self.reading[method], self.reading)
    if not ok then
        logger.warn("Foliore: reading", method, "failed", err)
    end
end

function Foliore:onReaderReady()
    local ok, reading = pcall(function()
        return require("foliore/reader/reading").open(self.ui)
    end)
    if ok then
        self.reading = reading
    else
        logger.warn("Foliore: the reading could not start", reading)
    end
end

function Foliore:onPageUpdate()
    self:each("moved")
end

function Foliore:onPosUpdate()
    self:each("moved")
end

function Foliore:onCloseDocument()
    self:each("close")
    self.reading = nil
end

function Foliore:onSuspend()
    self:each("suspend")
end

function Foliore:onResume()
    self:each("resume")
end

function Foliore:onNetworkConnected()
    self:each("online")
end

return Foliore
