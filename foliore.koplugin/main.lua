--[[--
Foliore as KOReader sees it: a plugin, loaded with the reader. The screens
themselves (sign-in, library, book's page) open instead of KOReader's file
browser, through patches/2-foliore.lua. In the reader, for a book of
Foliore's, the plugin sets the book as chosen (foliore/reader/typography.lua),
draws the reading line and the bars, and keeps the place read and the time in
step with the server (foliore/reader/reading.lua).
]]
local WidgetContainer = require("ui/widget/container/widgetcontainer")
local logger = require("logger")

local Foliore = WidgetContainer:extend{
    name = "foliore",
    is_doc_only = true,
}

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

local function isFoliore(document)
    return require("foliore/reader/reading").idOf(document and document.file) ~= nil
end

--[[--
Made with the reader, after the book's settings are opened and before they
are read: a book of Foliore's is set as chosen. (Not on DocSettingsLoad,
which KOReader's own docsettingtweak plugin keeps to itself.)
]]
function Foliore:init()
    if self.ui and self.ui.doc_settings and isFoliore(self.ui.document) then
        local ok, err = pcall(function()
            require("foliore/reader/typography").prepare(self.ui.doc_settings)
        end)
        if not ok then
            logger.warn("Foliore: the book could not be set as chosen", err)
        end
    end
end

function Foliore:onReaderReady()
    local ok, reading = pcall(function()
        return require("foliore/reader/reading").open(self.ui)
    end)
    if not ok then
        logger.warn("Foliore: the reading could not start", reading)
        return
    end
    self.reading = reading
    if not reading then
        return
    end
    local started, err = pcall(self.startChrome, self)
    if not started then
        logger.warn("Foliore: the reader's bars could not start", err)
    end
end

--- The reading line, the bars a tap opens, and the reading's light or dark.
function Foliore:startChrome()
    local Theme = require("foliore/theme")
    local Typography = require("foliore/reader/typography")
    Theme.setReading(true)
    Typography.night(self.ui, Typography.prefs().dark)
    self.footer = require("foliore/reader/footer").attach(self.ui, self.reading.locator)
    local open = function()
        self:showControls()
        return true
    end
    -- The ids of KOReader's own menu zones (its menus are off): links and highlights still come first.
    self.ui:registerTouchZones({
        {
            id = "readermenu_tap",
            ges = "tap",
            screen_zone = { ratio_x = 0.25, ratio_y = 0.25, ratio_w = 0.5, ratio_h = 0.5 },
            overrides = { "tap_forward", "tap_backward" },
            handler = open,
        },
        {
            id = "readermenu_ext_tap",
            ges = "tap",
            screen_zone = { ratio_x = 0, ratio_y = 0, ratio_w = 1, ratio_h = 0.08 },
            overrides = { "readermenu_tap", "tap_forward", "tap_backward" },
            handler = open,
        },
        {
            id = "readermenu_swipe",
            ges = "swipe",
            screen_zone = { ratio_x = 0, ratio_y = 0, ratio_w = 1, ratio_h = 0.12 },
            overrides = { "rolling_swipe", "paging_swipe" },
            handler = function(ges)
                if ges.direction == "south" then
                    return open()
                end
            end,
        },
    })
end

function Foliore:showControls()
    if self.controls then
        return
    end
    local Controls = require("foliore/reader/controls")
    local props = self.ui.doc_props or {}
    local Store = require("foliore/store")
    local book = Store.book(self.reading.id)
    self.controls = Controls:new{
        ui = self.ui,
        locator = self.reading.locator,
        title = book and book.title or props.display_title or props.title,
        onBack = function()
            self:closeControls()
            self.ui:onHome()
        end,
        onOptions = function()
            if self.closing ~= "options" then
                self:showOptions()
            end
        end,
        onSearch = function()
            if self.closing == "foliore/reader/find" then
                return
            end
            self.find_state = self.find_state or {}
            self:showPanel("foliore/reader/find", { state = self.find_state, onGo = function()
                self.marked_page = self.ui.document:getCurrentPage()
            end })
        end,
        onContents = function()
            if self.closing == "foliore/reader/contents" then
                return
            end
            self:showPanel("foliore/reader/contents", {})
        end,
        onBookmarks = function()
            if self.closing == "foliore/reader/marks" then
                return
            end
            self:showPanel("foliore/reader/marks", { id = self.reading.id, locator = self.reading.locator })
        end,
        onClose = function()
            self.controls = nil
        end,
    }
    self.controls:show()
end

--- A window over the page (the contents, the bookmarks, the search), above the bars.
function Foliore:showPanel(module, props)
    if self.panel then
        self.panel:close()
    end
    props.ui = self.ui
    props.onClose = function()
        self.panel = nil
        self:pressed(module, false)
    end
    props.onOutside = function(ges)
        self:passOn(ges, module)
    end
    local ok, panel = pcall(function()
        return require(module):new(props)
    end)
    if not ok then
        logger.warn("Foliore: the window could not open", module, panel)
        return
    end
    self.panel = panel
    self:pressed(module, true)
    panel:show()
end

--- Shows on the bars which window is open, by its button.
function Foliore:pressed(kind, on)
    local controls = self.controls
    if not controls then
        return
    end
    if on then
        controls.open = kind
    elseif controls.open == kind then
        controls.open = nil
    else
        return
    end
    controls:refreshTop()
    controls:refreshBottom()
end

function Foliore:showOptions()
    if self.options then
        return
    end
    local Options = require("foliore/reader/options")
    self.options = Options:new{
        ui = self.ui,
        onOutside = function(ges)
            self:passOn(ges, "options")
        end,
        onClose = function()
            self.options = nil
            self:pressed("options", false)
        end,
    }
    self:pressed("options", true)
    self.options:show()
end

--[[--
A tap on the bars that closed a window over the page goes on to the bars (to
turn the page, go back, open another window), unless it was on the button that
opened that window, which then only closes it.
]]
function Foliore:passOn(ges, kind)
    local controls = self.controls
    if not controls or not controls:onBars(ges.pos) then
        return
    end
    self.closing = kind
    local ok, err = pcall(controls.onTapControls, controls, nil, ges)
    self.closing = nil
    if not ok then
        logger.warn("Foliore: the tap on the bars failed", err)
    end
end

function Foliore:closeControls()
    if self.panel then
        self.panel:close()
    end
    if self.options then
        self.options:close()
    end
    if self.controls then
        self.controls:close()
    end
end

function Foliore:onPageUpdate(page)
    self:each("moved")
    -- The words a search went to stay marked until the page turns.
    if self.marked_page and page ~= self.marked_page then
        self.marked_page = nil
        pcall(function()
            self.ui.document:clearSelection()
        end)
    end
end

function Foliore:onPosUpdate()
    self:each("moved")
end

function Foliore:onCloseDocument()
    self:each("close")
    if self.reading then
        pcall(function()
            self:closeControls()
            if self.footer then
                self.footer:detach()
            end
            require("foliore/reader/typography").night(self.ui, false)
        end)
        require("foliore/theme").setReading(false)
    end
    self.footer = nil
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
