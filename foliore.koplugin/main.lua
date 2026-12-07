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
    local asked, failure = pcall(self.startChat, self)
    if not asked then
        logger.warn("Foliore: the conversation about the book could not start", failure)
    end
    -- A word's definitions in Foliore's window, the book's language first (reader/dictionary.lua).
    local looked, problem = pcall(function()
        require("foliore/reader/dictionary").install(self)
    end)
    if not looked then
        logger.warn("Foliore: the dictionary's window could not be set", problem)
    end
end

--[[--
A passage selected opens Foliore's menu for it, instead of KOReader's
(reader/selection.lua): Ask the AI (with the AI's key for the reader), and,
for a few words (an expression), the dictionary. A word alone held goes to
the dictionary at once, as in KOReader. And the conversation opens at once
when the book was opened to have it (from the ✦'s menu or Conversations).
]]
function Foliore:startChat()
    local Ai = require("foliore/ai")
    local highlight = self.ui.highlight
    if highlight then
        local own = highlight.onShowHighlightMenu
        highlight.onShowHighlightMenu = function(this, index)
            -- index: a highlight made before, which KOReader's own menu edits.
            if index or not self.reading then
                return own(this, index)
            end
            local ok, err = pcall(self.showSelection, self)
            if not ok then
                logger.warn("Foliore: the menu for the passage could not open", err)
                return own(this, index)
            end
            return true
        end
    end
    local talk = require("foliore/app").takeTalk(self.reading.id)
    if talk and Ai.reader() then
        require("ui/uimanager"):nextTick(function()
            if self.reading then
                self:showChat(talk.conversation)
            end
        end)
    end
end

-- Up to this many words, a passage selected can be looked up in the dictionary.
local EXPRESSION = 3

--- The menu for the passage selected, under it (nothing to offer: the passage goes).
function Foliore:showSelection()
    local highlight = self.ui.highlight
    local selected = highlight.selected_text
    if not selected or not selected.text then
        return
    end
    local I18n = require("foliore/i18n")
    local items = {}
    if require("foliore/ai").reader() then
        items[#items + 1] = { icon = "auto-awesome", label = I18n.t("chat.ask"), action = function()
            highlight:onClose()
            self:askAbout(selected)
        end }
    end
    local dictionary = self.ui.dictionary
    local _, words = selected.text:gsub("%S+", "")
    if words <= EXPRESSION and dictionary and dictionary.enabled_dict_names and #dictionary.enabled_dict_names > 0 then
        items[#items + 1] = { icon = "dictionary", label = I18n.t("reader.dictionary"), action = function()
            -- The passage stays marked while the definition shows; the dictionary lets it go.
            highlight:lookupDict()
            highlight:onClose(true)
        end }
    end
    if #items == 0 then
        highlight:clear()
        return
    end
    self:closeSelection()
    self.selection = require("foliore/reader/selection"):new{
        boxes = selected.sboxes or {},
        items = items,
        onDismiss = function()
            highlight:clear()
        end,
    }
    self.selection:show()
end

--- The conversation about the book, over the page.
function Foliore:showChat(conversation_id)
    if not self.reading or not require("foliore/ai").reader() then
        return
    end
    self:closeControls()
    if self.chat then
        self.chat:changed()
        return
    end
    local Store = require("foliore/store")
    self.talk = self.talk or {}
    local ok, chat = pcall(require("foliore/reader/bookchat").open, {
        ui = self.ui,
        locator = self.reading.locator,
        book = Store.book(self.reading.id) or { id = self.reading.id },
        state = self.talk,
        conversation_id = conversation_id,
        onGo = function(passage)
            self:goToPassage(passage)
        end,
        onClose = function()
            self.chat = nil
        end,
    })
    if ok then
        self.chat = chat
    else
        logger.warn("Foliore: the conversation about the book could not open", chat)
    end
end

--- "Ask the AI" on a passage: it goes above the box, and the conversation opens.
function Foliore:askAbout(selected)
    self.talk = self.talk or {}
    local ok, quote = pcall(require("foliore/reader/bookchat").quote, self.talk, self.ui, self.reading.locator, selected)
    if not ok then
        logger.warn("Foliore: the passage could not be asked about", quote)
        return
    end
    if quote then
        self.talk.quote = quote
    end
    if self.chat then
        self.chat:setHint(require("foliore/i18n").t("chat.passagePlaceholder"))
        self.chat:changed(true)
        self.chat.input:onShowKeyboard()
        return
    end
    self:showChat()
end

--[[--
A passage the AI pointed to: the conversation closes, the book goes there and
the passage is marked until the page turns.
]]
function Foliore:goToPassage(passage)
    if self.chat then
        self.chat:close()
    end
    local locator = self.reading and self.reading.locator
    local href = locator and locator.sections[(passage.section or -1) + 1]
    if not href then
        return
    end
    local Locator = require("foliore/reader/locator")
    local page = locator:page({ href = href, textOffset = passage.offset, quote = Locator.cut(passage.quote, 100) })
    if not page then
        return
    end
    local Event = require("ui/event")
    self.ui.link:addCurrentLocationToStack()
    self.ui:handleEvent(Event:new("GotoPage", page))
    local marked = pcall(self.mark, self, passage.quote)
    if marked then
        self.marked_page = self.ui.document:getCurrentPage()
    end
    require("ui/uimanager"):setDirty(self.ui.dialog, "ui")
end

--- Marks a passage from the page shown: its first words, through its last ones.
function Foliore:mark(quote)
    local document = self.ui.document
    local words = {}
    for word in quote:gmatch("%S+") do
        words[#words + 1] = word
    end
    if #words == 0 then
        return
    end
    local function find(list)
        local hits = document:findText(table.concat(list, " "), 0, 0, true, nil, false, 5)
        return type(hits) == "table" and hits or {}
    end
    local first = find({ unpack(words, 1, math.min(6, #words)) })[1]
    if not first then
        error("the passage is not on the page")
    end
    local stop = first["end"]
    if #words > 6 then
        for _, hit in ipairs(find({ unpack(words, math.max(7, #words - 5), #words) })) do
            if document:compareXPointers(first.start, hit.start) == 1 then
                stop = hit["end"]
                break
            end
        end
    end
    document:getTextFromXPointers(first.start, stop, true)
end

--- The reading line, the bars a tap opens, and the reading's light or dark.
function Foliore:startChrome()
    local Theme = require("foliore/theme")
    local Typography = require("foliore/reader/typography")
    Theme.setReading(true)
    Typography.night(self.ui, Typography.prefs().dark)
    local Footer = require("foliore/reader/footer")
    local Screen = require("device").screen
    self.footer = Footer.attach(self.ui, self.reading.locator)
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
            -- A tap on the reading line swaps the book's progress and the chapter's (as the Tт window does).
            id = "foliore_line_tap",
            ges = "tap",
            screen_zone = { ratio_x = 0, ratio_y = 1 - Footer.height() / Screen:getHeight(), ratio_w = 1,
                ratio_h = Footer.height() / Screen:getHeight() },
            overrides = { "tap_forward", "tap_backward" },
            handler = function()
                return self:swapLineScope()
            end,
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

--- The reading line counts the chapter's progress instead of the book's, or back (nothing shown: the page turns).
function Foliore:swapLineScope()
    local Footer = require("foliore/reader/footer")
    if not Footer.showing() then
        return false
    end
    local Typography = require("foliore/reader/typography")
    Typography.set("line_scope", Typography.prefs().line_scope == "chapter" and "book" or "chapter")
    local Screen = require("device").screen
    local h = Footer.height()
    require("ui/uimanager"):setDirty(self.ui, "ui", require("ui/geometry"):new{
        x = 0, y = Screen:getHeight() - h, w = Screen:getWidth(), h = h })
    return true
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
        onLight = function()
            if self.closing ~= "light" then
                self:showLight()
            end
        end,
        onChat = function()
            self:showChat()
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

local TOP_PANELS = {
    options = true,
    light = true,
    ["foliore/reader/find"] = true,
}

--- Shows on the bars which window is open, by its button.
function Foliore:pressed(kind, on)
    local controls = self.controls
    if not controls then
        return
    end
    local prev = controls.open
    if on then
        controls.open = kind
    elseif controls.open == kind then
        controls.open = nil
    else
        return
    end
    local prev_top = prev ~= nil and TOP_PANELS[prev] == true
    local next_top = controls.open ~= nil and TOP_PANELS[controls.open] == true
    if prev_top or next_top then
        controls:refreshTop()
    end
    if (prev ~= nil and not prev_top) or (controls.open ~= nil and not next_top) then
        controls:refreshBottom()
    end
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

--- The light's window, under its button in the top bar.
function Foliore:showLight()
    if self.light then
        return
    end
    local Light = require("foliore/reader/light")
    self.light = Light:new{
        onOutside = function(ges)
            self:passOn(ges, "light")
        end,
        onClose = function()
            self.light = nil
            self:pressed("light", false)
        end,
    }
    self:pressed("light", true)
    self.light:show()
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

--- The book moved under the menu for a passage selected (another place, the type): the menu goes.
function Foliore:closeSelection()
    if self.selection then
        self.selection:close()
        self.selection = nil
    end
end

function Foliore:onPageUpdate(page)
    self:closeSelection()
    if self.lookup then
        self.lookup:close()
    end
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
    self:closeSelection()
    self:each("moved")
end

function Foliore:onCloseDocument()
    self:each("close")
    self:closeSelection()
    if self.talk and self.talk.cancel then
        self.talk.cancel()
    end
    if self.chat then
        self.chat.onClose = nil
        pcall(self.chat.close, self.chat)
    end
    self.chat, self.talk = nil, nil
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
