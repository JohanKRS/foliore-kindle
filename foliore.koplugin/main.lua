--[[--
Foliore as KOReader sees it: a plugin, loaded with the reader. The screens
themselves (sign-in, library, book's page) open instead of KOReader's file
browser, through patches/2-foliore.lua; in the reader the plugin keeps the
place read and the time in step with the server.
]]
local WidgetContainer = require("ui/widget/container/widgetcontainer")

local Foliore = WidgetContainer:extend{
    name = "foliore",
    is_doc_only = false,
}

function Foliore:init()
end

return Foliore
