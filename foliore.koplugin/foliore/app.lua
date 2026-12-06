--[[--
Foliore's screens and how one leads to the other: the sign-in until the device
is connected, then the library, a book's page over it, and the reader. Leaving
the reader comes back to where the book was opened from, as it was (the
library's place and search, the page's place).
]]
local Notification = require("ui/widget/notification")
local Paths = require("foliore/paths")
local Settings = require("foliore/settings")
local Store = require("foliore/store")
local Sync = require("foliore/sync")
local Updater = require("foliore/updater")
local UIManager = require("ui/uimanager")
local Refresh = require("foliore/ui/refresh")
local I18n = require("foliore/i18n")

local App = {
    library = nil,
    book = nil,
    signin = nil,
    -- What to come back to: the library's scroll and search, the book's page that was open.
    state = { offset = 0, query = "", book = nil, book_offset = 0 },
}

local function closeAll()
    for _, key in ipairs({ "account", "aimenu", "organize", "chat", "conversations", "settings", "stats", "book", "series", "library",
        "signin" }) do
        local screen = App[key]
        if screen then
            if key == "library" then
                App.state.offset, App.state.query = screen.offset, screen.query
            elseif key == "book" then
                App.state.book_offset = screen.offset
            end
            App[key] = nil
            if screen.close and (key == "chat" or key == "conversations" or key == "aimenu" or key == "organize") then
                -- Its own close also puts the keyboard away.
                screen.onClose = nil
                screen:close()
            else
                UIManager:close(screen)
            end
        end
    end
end

Sync.listen(function(event)
    if event.phase == "session_locked" then
        App.locking = true
        local reader = require("apps/reader/readerui").instance
        if reader and reader.document then reader:onClose() end
        closeAll()
        App.state = { offset = 0, query = "", book = nil, book_offset = 0 }
        App.talk = nil
        App.locking = false
    elseif event.phase == "signed_out" then
        App.showSignIn(event.error)
    end
end)

function App.showSignIn(err)
    if App.signin then
        if err then
            App.signin.error = I18n.error(err)
            App.signin:refresh("ui")
        end
        return
    end
    local SignIn = require("foliore/ui/signin")
    App.signin = SignIn:new{
        error = err and I18n.error(err),
        onSignedIn = function(answer, server, address)
            Store.set("account", answer.account)
            Store.set("server", server)
            if not Store.save() or not Settings.signIn(answer, server, address) then
                App.signin.error = I18n.error("storage")
                App.signin:refresh("ui")
                return
            end
            if App.signin then
                UIManager:close(App.signin)
                App.signin = nil
            end
            App.showLibrary()
            Sync.start()
        end,
    }
    App.signin:show("full")
end

function App.showLibrary()
    if App.library then
        return App.library
    end
    local Library = require("foliore/ui/library")
    App.library = Library:new{
        offset = App.state.offset,
        query = App.state.query,
        onOpen = function(book) App.openBook(book) end,
        onRead = function(book) App.read(book) end,
        onAccount = function() App.showAccount() end,
        onAI = function(anchor) App.showAiMenu(anchor, App.library) end,
        onOrganize = function() App.showOrganize() end,
        onOptions = function(options) App.organized(options) end,
        onSeries = function(name) App.showSeries(name) end,
    }
    App.library:show("full")
    return App.library
end

--- Organize's window, under its button; a second tap on the button closes it.
function App.showOrganize()
    if App.organize then
        App.organize:close()
        return
    end
    local library = App.library
    if not library then
        return
    end
    local Organize = require("foliore/ui/organize")
    local region = library:headerButtonRegion("organize")
    library.organize_open = true
    library:refresh("ui", region)
    App.organize = Organize.Menu:new{
        options = library.options,
        onChange = function(options) App.organized(options) end,
        onClose = function()
            App.organize = nil
            library.organize_open = nil
            library:refresh("ui", region)
        end,
    }
    App.organize:show()
end

--- Organize's choices, in the library and in a series' screen open over it.
function App.organized(options)
    for _, screen in ipairs({ App.library, App.series }) do
        if screen then
            screen:organize(options)
        end
    end
end

--- A series' screen (a stack tapped, a series in the statistics): its books in their order.
function App.showSeries(name)
    if App.series then
        UIManager:close(App.series, Refresh.SCREEN)
        App.series = nil
    end
    local Library = require("foliore/ui/library")
    local Organize = require("foliore/ui/organize")
    App.series = Library:new{
        of_series = name,
        options = App.library and App.library.options or Organize.options(),
        onOpen = function(book) App.openBook(book) end,
        onRead = function(book) App.read(book) end,
        onAccount = function() App.showAccount() end,
        onBack = function() App.closeSeries() end,
        onLibrary = function() App.backToLibrary() end,
        onOptions = function(options) App.organized(options) end,
        onSeries = function(other) App.showSeries(other) end,
    }
    App.series:show(Refresh.SCREEN)
end

function App.closeSeries()
    if App.series then
        UIManager:close(App.series, Refresh.SCREEN)
        App.series = nil
    end
end

--- A book's page, over the library.
function App.openBook(book)
    local Book = require("foliore/ui/book")
    if App.book then
        UIManager:close(App.book)
    end
    local offset = App.state.book == book.id and App.state.book_offset or 0
    App.state.book = book.id
    App.book = Book:new{
        id = book.id,
        fallback = book,
        offset = offset,
        onBack = function() App.closeBook() end,
        onRead = function(b, from_start) App.read(b, from_start) end,
        onAccount = function() App.showAccount() end,
        onAI = function(anchor) App.showAiMenu(anchor, App.book, book) end,
    }
    App.state.book_offset = 0
    App.book:show(Refresh.SCREEN)
end

function App.closeBook()
    local dirty = App.book and App.book.dirty
    if App.book then
        UIManager:close(App.book, Refresh.SCREEN)
        App.book = nil
    end
    -- What changed on the page (a mark, a rating) shows in the grid too.
    if dirty then
        for _, screen in ipairs({ App.library, App.series }) do
            screen:layout()
        end
    end
    App.state.book = nil
    App.state.book_offset = 0
end

--[[--
The ✦'s menu, under the ✦ of the screen it opens on (the library, or a book's
page, which can also open the conversation about its book).
]]
function App.showAiMenu(anchor, screen, book)
    if App.aimenu then
        return
    end
    local AiMenu = require("foliore/ui/aimenu")
    local region = (screen and screen.headerButtonRegion and screen:headerButtonRegion("ai")) or anchor
    if screen then
        screen.ai_open = true
        screen:refresh("ui", region)
    end
    App.aimenu = AiMenu:new{
        anchor = anchor,
        book = book,
        onLibrary = function() App.showLibraryChat() end,
        onBook = function() App.readAndTalk(book) end,
        onConversation = function(conversation) App.openConversation(conversation) end,
        onAll = function() App.showConversations() end,
        onClose = function()
            App.aimenu = nil
            if screen then
                screen.ai_open = nil
                screen:refresh("ui", region)
            end
        end,
    }
    App.aimenu:show()
end

--- The conversation about the library: the one named, or the newest.
function App.showLibraryChat(id)
    if App.chat then
        App.chat.onClose = nil
        App.chat:close()
        App.chat = nil
    end
    App.chat = require("foliore/ui/librarychat").open{
        id = id,
        onOpen = function(book) App.openBook(book) end,
        onClose = function() App.chat = nil end,
    }
end

--- All the conversations, newest first.
function App.showConversations()
    if App.conversations then
        return
    end
    local Conversations = require("foliore/ui/conversations")
    App.conversations = Conversations:new{
        onOpen = function(conversation) App.openConversation(conversation) end,
        onClose = function() App.conversations = nil end,
    }
    App.conversations:show()
end

--- A conversation where it was had: the library's over the screens, a book's in the reader.
function App.openConversation(conversation)
    if conversation.kind == "library" then
        App.showLibraryChat(conversation.id)
        return
    end
    local book = Store.book(conversation.bookIds and conversation.bookIds[1])
    if book then
        App.readAndTalk(book, conversation.id)
    end
end

--- Opens a book in the reader with its conversation open (the plugin takes it once the book is ready).
function App.readAndTalk(book, conversation_id)
    if not book or not Store.readable(book.id) then
        Notification:notify(I18n.t("book.notHere"), Notification.SOURCE_ALWAYS_SHOW)
        return
    end
    App.talk = { book = book.id, conversation = conversation_id }
    App.read(book)
end

--- Whether the reader, as the book opens, shows its conversation (asked once).
function App.takeTalk(id)
    local wanted = App.talk and App.talk.book == id and App.talk
    App.talk = nil
    return wanted
end

--[[--
Opens a book in the reader; Foliore's screens close, to give it the memory.
from_start: at its first page, not where it was left (Read again, for a book
read to its end).
]]
function App.read(book, from_start)
    if not Store.readable(book.id) then
        Notification:notify(I18n.t("book.notHere"), Notification.SOURCE_ALWAYS_SHOW)
        return
    end
    if from_start then
        Store.have(book.id).start = true
        Store.save()
    end
    local ReaderUI = require("apps/reader/readerui")
    -- Seamless: no "Opening file" box with the file's path; the reader is on the stack before the screens go.
    ReaderUI:showReader(Paths.book(book.id), nil, true)
    closeAll()
    require("foliore/ui/covers").forget()
end

--- The account's window, over its tab.
function App.showAccount()
    if App.account then
        return
    end
    local Account = require("foliore/ui/account")
    App.account = Account:new{
        onSync = function() require("foliore/wifi").syncNow() end,
        onStats = function() App.showStats() end,
        onSettings = function() App.showSettings() end,
        onClose = function() App.account = nil end,
    }
    App.account:show()
end

--- Closes the pages over the library (statistics, settings, a book's page): the library as it was left.
function App.backToLibrary()
    for _, key in ipairs({ "settings", "stats", "series" }) do
        if App[key] then
            UIManager:close(App[key], Refresh.SCREEN)
            App[key] = nil
        end
    end
    if App.book then
        App.closeBook()
    end
    App.showLibrary()
end

function App.showStats()
    if App.stats then
        -- Already open: under a book's page opened from it, the page goes.
        if App.book then
            App.closeBook()
        end
        return
    end
    local Stats = require("foliore/ui/stats")
    App.stats = Stats:new{
        onOpen = function(book) App.openBook(book) end,
        onSeries = function(name) App.showSeries(name) end,
        onLibrary = function() App.backToLibrary() end,
        onRead = function(book) App.read(book) end,
        onAccount = function() App.showAccount() end,
    }
    App.stats:show(Refresh.SCREEN)
end

function App.showSettings()
    if App.settings then
        return
    end
    local Settings_ = require("foliore/ui/settings")
    App.settings = Settings_:new{
        onBack = function()
            if App.settings then
                UIManager:close(App.settings, Refresh.SCREEN)
                App.settings = nil
            end
        end,
    }
    App.settings:show(Refresh.SCREEN)
end

--[[--
Where KOReader would show its file browser: at the start, and when a book
closes. The sign-in, or the library (and the book's page it was left on); a
quiet sync with it.
]]
function App.showHome()
    if App.leaving or App.locking then return end
    Updater.started()
    if Sync.needsRemoval() and not Sync.clearAccount() then
        App.showSignIn("storage")
        return
    end
    if not Settings.signedIn() then
        App.showSignIn()
        return
    end
    App.showLibrary()
    if App.state.book and not App.book then
        local book = Store.book(App.state.book)
        if book then
            App.openBook(book)
        end
    end
    Sync.start({ quiet = true })
end

--- Leaves Foliore (and KOReader) with everything saved; restart starts KOReader again (on an update, its new version).
function App.leave(for_native_lock, restart)
    if App.leaving and not for_native_lock then return end
    App.leaving = true
    local reader = require("apps/reader/readerui").instance
    if reader and reader.document then reader:onClose() end
    Sync.cancel()
    require("foliore/battery").leave()
    local ok, saved = pcall(function()
        if G_reader_settings then
            G_reader_settings:flush()
        end
        return Sync.needsRemoval() or Store.save()
    end)
    local function quit()
        if restart then UIManager:restartKOReader() else UIManager:quit() end
    end
    if ok and saved or for_native_lock then
        quit()
        return
    end
    App.leaving = false
    Updater.applying = false
    local _ = require("gettext")
    UIManager:show(require("ui/widget/confirmbox"):new{
        text = I18n.t("settings.unsaved"),
        cancel_text = _("Retry"),
        cancel_callback = function() UIManager:nextTick(function() App.leave(false, restart) end) end,
        ok_text = I18n.t("settings.leaveUnsaved"),
        ok_callback = function() App.leaving = true; quit() end,
        dismissable = false,
    })
end

return App
