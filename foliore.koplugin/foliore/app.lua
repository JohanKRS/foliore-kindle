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
local UIManager = require("ui/uimanager")
local I18n = require("foliore/i18n")

local App = {
    library = nil,
    book = nil,
    signin = nil,
    -- What to come back to: the library's scroll and search, the book's page that was open.
    state = { offset = 0, query = "", book = nil, book_offset = 0 },
}

local function closeAll()
    for _, key in ipairs({ "settings", "stats", "book", "library", "signin" }) do
        local screen = App[key]
        if screen then
            if key == "library" then
                App.state.offset, App.state.query = screen.offset, screen.query
            elseif key == "book" then
                App.state.book_offset = screen.offset
            end
            UIManager:close(screen)
            App[key] = nil
        end
    end
end

Sync.listen(function(event)
    if event.phase == "signed_out" then
        closeAll()
        App.state = { offset = 0, query = "", book = nil, book_offset = 0 }
        App.showSignIn()
    end
end)

function App.showSignIn()
    local SignIn = require("foliore/ui/signin")
    App.signin = SignIn:new{
        onSignedIn = function(answer)
            Store.set("account", answer.account)
            Store.save()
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
    }
    App.library:show("full")
    return App.library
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
        onRead = function(b) App.read(b) end,
        onAccount = function() App.showAccount() end,
    }
    App.state.book_offset = 0
    App.book:show("ui")
end

function App.closeBook()
    if App.book then
        UIManager:close(App.book, "ui")
        App.book = nil
    end
    -- What changed on the page (a mark, a rating) shows in the grid too.
    if App.library then
        App.library:layout()
    end
    App.state.book = nil
    App.state.book_offset = 0
end

--- Opens a book in the reader; Foliore's screens close, to give it the memory.
function App.read(book)
    if not Store.readable(book.id) then
        Notification:notify(I18n.t("book.notHere"), Notification.SOURCE_ALWAYS_SHOW)
        return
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
        onSync = function() Sync.start() end,
        onStats = function() App.showStats() end,
        onSettings = function() App.showSettings() end,
        onClose = function() App.account = nil end,
    }
    App.account:show()
end

--- Closes the pages over the library (statistics, settings, a book's page): the library as it was left.
function App.backToLibrary()
    for _, key in ipairs({ "settings", "stats" }) do
        if App[key] then
            UIManager:close(App[key], "ui")
            App[key] = nil
        end
    end
    if App.book then
        App.closeBook()
    end
    App.showLibrary()
end

--- The library showing what a search finds (a series, from the statistics).
function App.searchLibrary(query)
    App.backToLibrary()
    if App.library then
        App.library:setQuery(query)
    end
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
        onSeries = function(name) App.searchLibrary(name) end,
        onLibrary = function() App.backToLibrary() end,
        onRead = function(book) App.read(book) end,
        onAccount = function() App.showAccount() end,
    }
    App.stats:show("ui")
end

function App.showSettings()
    if App.settings then
        return
    end
    local Settings_ = require("foliore/ui/settings")
    App.settings = Settings_:new{
        onBack = function()
            if App.settings then
                UIManager:close(App.settings, "ui")
                App.settings = nil
            end
        end,
    }
    App.settings:show("ui")
end

--[[--
Where KOReader would show its file browser: at the start, and when a book
closes. The sign-in, or the library (and the book's page it was left on); a
quiet sync with it.
]]
function App.showHome()
    if not Settings.signedIn() then
        if not App.signin then
            App.showSignIn()
        end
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

return App
