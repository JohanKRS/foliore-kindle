--[[--
The app's words, in the language the account chose in Foliore (the server
says which); before signing in, in the Kindle's language.
]]
local Settings = require("foliore/settings")

local I18n = {}

local STRINGS = {
    en = {
        ["search.placeholder"] = "Search title, author or series",
        ["nav.library"] = "Library",
        ["nav.continue"] = "Continue",
        ["nav.read"] = "Read",
        ["account.sync"] = "Sync now",
        ["account.wifi"] = "Wi-Fi",
        ["account.light"] = "Light",
        ["account.warmth"] = "Warm light",
        ["account.stats"] = "Statistics",
        ["account.settings"] = "Settings",
        ["settings.title"] = "Settings",
        ["settings.account"] = "Account",
        ["settings.server"] = "Server",
        ["settings.user"] = "User",
        ["settings.library"] = "Library on the Kindle",
        ["settings.books"] = "Books",
        ["settings.synced"] = "Synced",
        ["settings.never"] = "Never",
        ["settings.justNow"] = "Just now",
        ["settings.minuteAgo"] = "1 minute ago",
        ["settings.minutesAgo"] = "%{n} minutes ago",
        ["settings.hourAgo"] = "1 hour ago",
        ["settings.hoursAgo"] = "%{n} hours ago",
        ["settings.dayAgo"] = "Yesterday",
        ["settings.daysAgo"] = "%{n} days ago",
        ["settings.sleep"] = "Sleep screen",
        ["settings.sleepCover"] = "Book cover",
        ["settings.sleepProgress"] = "Cover and progress",
        ["settings.theme"] = "App theme",
        ["settings.themeLight"] = "Light",
        ["settings.themeDark"] = "Dark",
        ["settings.about"] = "About",
        ["settings.version"] = "Version",
        ["settings.leave"] = "Back to the Kindle",
        ["book.back"] = "Back",
        ["book.finished"] = "Read",
        ["book.abandoned"] = "Abandoned",
        ["book.notHere"] = "This book is still on its way to this device.",
        ["reader.movedHere"] = "Picked up where you left off",
        ["reader.moveBack"] = "Undo",
        ["reader.page"] = "Page %{page} of %{pages}",
        ["reader.percent"] = "%{percent}%",
        ["reader.fontSize"] = "Text size",
        ["reader.font"] = "Font",
        ["reader.fontSerif"] = "Serif",
        ["reader.fontSans"] = "Sans serif",
        ["reader.fontMono"] = "Monospace",
        ["reader.lineHeight"] = "Line spacing",
        ["reader.spacingTight"] = "Tight",
        ["reader.spacingNormal"] = "Normal",
        ["reader.spacingWide"] = "Wide",
        ["reader.margins"] = "Margins",
        ["reader.marginsNarrow"] = "Narrow",
        ["reader.marginsMedium"] = "Medium",
        ["reader.marginsWide"] = "Wide",
        ["reader.theme"] = "Theme",
        ["reader.themeLight"] = "Light",
        ["reader.themeDark"] = "Dark",
        ["reader.justify"] = "Justify text",
        ["reader.line"] = "Position",
        ["reader.lineChapter"] = "Chapter",
        ["reader.linePages"] = "Pages",
        ["reader.linePercent"] = "%",
        ["reader.lineBar"] = "Bar",
        ["reader.contents"] = "Contents",
        ["reader.noContents"] = "This book has no contents.",
        ["reader.bookmarks"] = "Bookmarks",
        ["reader.addBookmark"] = "Bookmark this point",
        ["reader.noBookmarks"] = "No bookmarks yet.",
        ["reader.search"] = "Search book",
        ["reader.searchHint"] = "Word or phrase",
        ["reader.noResults"] = "No results.",
        ["book.markRead"] = "Mark as read",
        ["book.markUnread"] = "Mark as unread",
        ["book.markAbandoned"] = "Mark as abandoned",
        ["book.unknownAuthor"] = "Unknown author",
        ["series"] = "%{name} #%{index}",
        ["signin.address"] = "Address",
        ["signin.addressHint"] = "books.example.com",
        ["signin.code"] = "Code",
        ["signin.codeWhere"] = "On the web, in Settings › Devices.",
        ["signin.connect"] = "Connect",
        ["signin.connecting"] = "Connecting…",
        ["signin.withPassword"] = "Sign in with user name and password",
        ["signin.withCode"] = "Sign in with a code",
        ["signin.username"] = "User name",
        ["signin.password"] = "Password",
        ["signin.type"] = "Type",
        ["error.wrong_device_code"] = "This code isn't valid. Make a new one on the web, in Settings › Devices.",
        ["error.wrong_password"] = "Wrong user name or password.",
        ["error.too_many_attempts"] = "Too many attempts. Wait a little and try again.",
        ["error.sign_in_on_web_first"] = "Sign in on the web first.",
        ["error.network"] = "The server can't be reached. Check the address and the Wi-Fi.",
        ["error.not_foliore"] = "There is no Foliore at this address.",
        ["error.device_sign_in_required"] = "Type the code, or your user name and password.",
        ["error.unknown"] = "Something went wrong. Try again.",
        ["sync.first"] = "Bringing your library",
        ["sync.covers"] = "%{done} of %{total} covers",
        ["sync.books"] = "%{done} of %{total} books",
        ["sync.done"] = "Your library is here.",
        ["sync.offline"] = "Offline. The library is as it was at the last sync.",
        ["library.empty"] = "No books yet.",
        ["library.noMatch"] = "No book matches.",
        ["stats.title"] = "Statistics",
        ["stats.figure.books.one"] = "book",
        ["stats.figure.books.other"] = "books",
        ["stats.figure.read.one"] = "read",
        ["stats.figure.read.other"] = "read",
        ["stats.figure.reading.one"] = "reading",
        ["stats.figure.reading.other"] = "reading",
        ["stats.figure.abandoned.one"] = "abandoned",
        ["stats.figure.abandoned.other"] = "abandoned",
        ["stats.figure.authors.one"] = "author",
        ["stats.figure.authors.other"] = "authors",
        ["stats.figure.series.one"] = "series",
        ["stats.figure.series.other"] = "series",
        ["stats.figure.hours.one"] = "hour reading",
        ["stats.figure.hours.other"] = "hours reading",
        ["stats.readingNow"] = "Reading now",
        ["stats.abandoned"] = "Abandoned",
        ["stats.abandonedOn"] = "Abandoned on %{date}",
        ["stats.abandonedCount.one"] = "%{count} abandoned",
        ["stats.abandonedCount.other"] = "%{count} abandoned",
        ["stats.percent"] = "%{percent}%",
        ["stats.perMonth"] = "a month",
        ["stats.busiestMonth"] = "busiest month",
        ["stats.days.one"] = "%{count} day",
        ["stats.days.other"] = "%{count} days",
        ["stats.perBook"] = "per book, on average",
        ["stats.readIn"] = "Read in %{year}",
        ["stats.booksRead.one"] = "book read",
        ["stats.booksRead.other"] = "books read",
        ["stats.finishedOn"] = "Finished on %{date}",
        ["stats.readFor"] = "%{time} of reading",
        ["stats.rhythm"] = "Reading rhythm",
        ["stats.currentStreak"] = "Current streak",
        ["stats.longestStreak"] = "Longest streak",
        ["stats.lastWeek"] = "Last 7 days",
        ["stats.thisYear"] = "In %{year}",
        ["stats.less"] = "Less",
        ["stats.more"] = "More",
        ["stats.hours"] = "Time of day",
        ["stats.weekdays"] = "Day of the week",
        ["stats.ratings"] = "Ratings",
        ["stats.rated.one"] = "%{count} book rated",
        ["stats.rated.other"] = "%{count} books rated",
        ["stats.favourites"] = "Five stars",
        ["stats.authors"] = "Authors",
        ["stats.bookCount.one"] = "%{count} book",
        ["stats.bookCount.other"] = "%{count} books",
        ["stats.readCount.one"] = "%{count} read",
        ["stats.readCount.other"] = "%{count} read",
        ["stats.series"] = "Series",
        ["stats.ofRead"] = "%{read} of %{count} read",
        ["stats.showAll"] = "Show all %{count}",
        ["stats.showFewer"] = "Show fewer",
        ["stats.other"] = "Other",
        ["stats.languages"] = "Languages",
        ["stats.genres"] = "Genres",
        ["stats.published"] = "Year of publication",
        ["stats.emptyTitle"] = "Nothing to count yet",
        ["chat.libraryOpen"] = "Talk about your library",
        ["chat.bookOpen"] = "Chat about the book",
        ["chat.all"] = "All conversations",
        ["chat.allTitle"] = "Conversations",
        ["chat.none"] = "No conversations yet",
        ["chat.libraryKind"] = "Library",
        ["chat.libraryTitle"] = "Your library",
        ["chat.libraryPlaceholder"] = "Ask about your library…",
        ["chat.bookTitle"] = "Conversation",
        ["chat.bookPlaceholder"] = "Ask about the book…",
        ["chat.passagePlaceholder"] = "Ask about this passage…",
        ["chat.limitRead"] = "Up to where I am",
        ["chat.limitAll"] = "Whole book",
        ["chat.startTaste"] = "What do my favourite books have in common?",
        ["chat.startNext"] = "What should I read next?",
        ["chat.thinking"] = "Thinking…",
        ["chat.looked.one"] = "Read the details of %{count} book",
        ["chat.looked.other"] = "Read the details of %{count} books",
        ["chat.searchedRead"] = "Searched for %{query} up to where you are",
        ["chat.searchedAll"] = "Searched the whole book for %{query}",
        ["chat.searchingRead"] = "Searching for %{query} up to where you are",
        ["chat.searchingAll"] = "Searching the whole book for %{query}",
        ["chat.matches.one"] = "%{count} passage",
        ["chat.matches.other"] = "%{count} passages",
        ["chat.read"] = "Read %{title}",
        ["chat.reading"] = "Reading %{title}",
        ["chat.contents"] = "Looked at the contents",
        ["chat.contentsRunning"] = "Looking at the contents",
        ["chat.goTo"] = "Go to the passage",
        ["chat.changes.one"] = "%{count} change to apply on the web",
        ["chat.changes.other"] = "%{count} changes to apply on the web",
        ["chat.finished"] = "Read",
        ["chat.failed"] = "The AI didn't answer. Try again.",
        ["chat.offline"] = "No connection. Try again with the Wi-Fi on.",
        ["chat.ask"] = "Ask the AI",
        ["chat.you"] = "You:",
        ["chat.today"] = "Today",
        ["chat.yesterday"] = "Yesterday",
    },
    ["pt-BR"] = {
        ["search.placeholder"] = "Buscar título, autor ou série",
        ["nav.library"] = "Biblioteca",
        ["nav.continue"] = "Continuar",
        ["nav.read"] = "Ler",
        ["account.sync"] = "Sincronizar agora",
        ["account.wifi"] = "Wi-Fi",
        ["account.light"] = "Luz",
        ["account.warmth"] = "Luz quente",
        ["account.stats"] = "Estatísticas",
        ["account.settings"] = "Configurações",
        ["settings.title"] = "Configurações",
        ["settings.account"] = "Conta",
        ["settings.server"] = "Servidor",
        ["settings.user"] = "Usuário",
        ["settings.library"] = "Biblioteca no Kindle",
        ["settings.books"] = "Livros",
        ["settings.synced"] = "Sincronizado",
        ["settings.never"] = "Nunca",
        ["settings.justNow"] = "Agora mesmo",
        ["settings.minuteAgo"] = "há 1 minuto",
        ["settings.minutesAgo"] = "há %{n} minutos",
        ["settings.hourAgo"] = "há 1 hora",
        ["settings.hoursAgo"] = "há %{n} horas",
        ["settings.dayAgo"] = "Ontem",
        ["settings.daysAgo"] = "há %{n} dias",
        ["settings.sleep"] = "Tela de descanso",
        ["settings.sleepCover"] = "Capa do livro",
        ["settings.sleepProgress"] = "Capa e progresso",
        ["settings.theme"] = "Tema do app",
        ["settings.themeLight"] = "Claro",
        ["settings.themeDark"] = "Escuro",
        ["settings.about"] = "Sobre",
        ["settings.version"] = "Versão",
        ["settings.leave"] = "Voltar ao Kindle",
        ["book.back"] = "Voltar",
        ["book.finished"] = "Lido",
        ["book.abandoned"] = "Abandonado",
        ["book.notHere"] = "Este livro ainda está chegando a este aparelho.",
        ["reader.movedHere"] = "Continuando de onde você parou",
        ["reader.moveBack"] = "Desfazer",
        ["reader.page"] = "Página %{page} de %{pages}",
        ["reader.percent"] = "%{percent}%",
        ["reader.fontSize"] = "Tamanho do texto",
        ["reader.font"] = "Fonte",
        ["reader.fontSerif"] = "Serifada",
        ["reader.fontSans"] = "Sem serifa",
        ["reader.fontMono"] = "Monoespaçada",
        ["reader.lineHeight"] = "Espaçamento entre linhas",
        ["reader.spacingTight"] = "Justo",
        ["reader.spacingNormal"] = "Normal",
        ["reader.spacingWide"] = "Amplo",
        ["reader.margins"] = "Margens",
        ["reader.marginsNarrow"] = "Estreitas",
        ["reader.marginsMedium"] = "Médias",
        ["reader.marginsWide"] = "Largas",
        ["reader.theme"] = "Tema",
        ["reader.themeLight"] = "Claro",
        ["reader.themeDark"] = "Escuro",
        ["reader.justify"] = "Justificar texto",
        ["reader.line"] = "Posição",
        ["reader.lineChapter"] = "Capítulo",
        ["reader.linePages"] = "Páginas",
        ["reader.linePercent"] = "%",
        ["reader.lineBar"] = "Barra",
        ["reader.contents"] = "Sumário",
        ["reader.noContents"] = "Este livro não tem sumário.",
        ["reader.bookmarks"] = "Marcadores",
        ["reader.addBookmark"] = "Marcar este ponto",
        ["reader.noBookmarks"] = "Nenhum marcador salvo.",
        ["reader.search"] = "Buscar no livro",
        ["reader.searchHint"] = "Palavra ou trecho",
        ["reader.noResults"] = "Nenhum resultado.",
        ["book.markRead"] = "Marcar como lido",
        ["book.markUnread"] = "Marcar como não lido",
        ["book.markAbandoned"] = "Marcar como abandonado",
        ["book.unknownAuthor"] = "Autor desconhecido",
        ["series"] = "%{name} nº %{index}",
        ["signin.address"] = "Endereço",
        ["signin.addressHint"] = "livros.exemplo.com",
        ["signin.code"] = "Código",
        ["signin.codeWhere"] = "No site, em Configurações › Aparelhos.",
        ["signin.connect"] = "Conectar",
        ["signin.connecting"] = "Conectando…",
        ["signin.withPassword"] = "Entrar com usuário e senha",
        ["signin.withCode"] = "Entrar com um código",
        ["signin.username"] = "Usuário",
        ["signin.password"] = "Senha",
        ["signin.type"] = "Digitar",
        ["error.wrong_device_code"] = "Esse código não vale. Gere outro no site, em Configurações › Aparelhos.",
        ["error.wrong_password"] = "Usuário ou senha errados.",
        ["error.too_many_attempts"] = "Muitas tentativas. Espere um pouco e tente de novo.",
        ["error.sign_in_on_web_first"] = "Entre primeiro pelo site.",
        ["error.network"] = "Não deu para chegar ao servidor. Confira o endereço e o Wi-Fi.",
        ["error.not_foliore"] = "Não há um Foliore nesse endereço.",
        ["error.device_sign_in_required"] = "Digite o código, ou o usuário e a senha.",
        ["error.unknown"] = "Algo deu errado. Tente de novo.",
        ["sync.first"] = "Trazendo sua biblioteca",
        ["sync.covers"] = "%{done} de %{total} capas",
        ["sync.books"] = "%{done} de %{total} livros",
        ["sync.done"] = "Sua biblioteca chegou.",
        ["sync.offline"] = "Sem conexão. A biblioteca está como na última sincronização.",
        ["library.empty"] = "Nenhum livro ainda.",
        ["library.noMatch"] = "Nenhum livro encontrado.",
        ["stats.title"] = "Estatísticas",
        ["stats.figure.books.one"] = "livro",
        ["stats.figure.books.other"] = "livros",
        ["stats.figure.read.one"] = "lido",
        ["stats.figure.read.other"] = "lidos",
        ["stats.figure.reading.one"] = "lendo",
        ["stats.figure.reading.other"] = "lendo",
        ["stats.figure.abandoned.one"] = "abandonado",
        ["stats.figure.abandoned.other"] = "abandonados",
        ["stats.figure.authors.one"] = "autor",
        ["stats.figure.authors.other"] = "autores",
        ["stats.figure.series.one"] = "série",
        ["stats.figure.series.other"] = "séries",
        ["stats.figure.hours.one"] = "hora de leitura",
        ["stats.figure.hours.other"] = "horas de leitura",
        ["stats.readingNow"] = "Lendo agora",
        ["stats.abandoned"] = "Abandonados",
        ["stats.abandonedOn"] = "Abandonado em %{date}",
        ["stats.abandonedCount.one"] = "%{count} abandonado",
        ["stats.abandonedCount.other"] = "%{count} abandonados",
        ["stats.percent"] = "%{percent}%",
        ["stats.perMonth"] = "por mês",
        ["stats.busiestMonth"] = "mês com mais livros",
        ["stats.days.one"] = "%{count} dia",
        ["stats.days.other"] = "%{count} dias",
        ["stats.perBook"] = "por livro, em média",
        ["stats.readIn"] = "Lidos em %{year}",
        ["stats.booksRead.one"] = "livro lido",
        ["stats.booksRead.other"] = "livros lidos",
        ["stats.finishedOn"] = "Terminado em %{date}",
        ["stats.readFor"] = "%{time} de leitura",
        ["stats.rhythm"] = "Ritmo de leitura",
        ["stats.currentStreak"] = "Sequência atual",
        ["stats.longestStreak"] = "Maior sequência",
        ["stats.lastWeek"] = "Últimos 7 dias",
        ["stats.thisYear"] = "Em %{year}",
        ["stats.less"] = "Menos",
        ["stats.more"] = "Mais",
        ["stats.hours"] = "Horário",
        ["stats.weekdays"] = "Dia da semana",
        ["stats.ratings"] = "Notas",
        ["stats.rated.one"] = "%{count} livro com nota",
        ["stats.rated.other"] = "%{count} livros com nota",
        ["stats.favourites"] = "Cinco estrelas",
        ["stats.authors"] = "Autores",
        ["stats.bookCount.one"] = "%{count} livro",
        ["stats.bookCount.other"] = "%{count} livros",
        ["stats.readCount.one"] = "%{count} lido",
        ["stats.readCount.other"] = "%{count} lidos",
        ["stats.series"] = "Séries",
        ["stats.ofRead"] = "%{read} de %{count} lidos",
        ["stats.showAll"] = "Mostrar todas (%{count})",
        ["stats.showFewer"] = "Mostrar menos",
        ["stats.other"] = "Outros",
        ["stats.languages"] = "Idiomas",
        ["stats.genres"] = "Gêneros",
        ["stats.published"] = "Ano de publicação",
        ["stats.emptyTitle"] = "Ainda não há o que contar",
        ["chat.libraryOpen"] = "Conversar sobre a biblioteca",
        ["chat.bookOpen"] = "Conversar sobre o livro",
        ["chat.all"] = "Todas as conversas",
        ["chat.allTitle"] = "Conversas",
        ["chat.none"] = "Nenhuma conversa ainda",
        ["chat.libraryKind"] = "Biblioteca",
        ["chat.libraryTitle"] = "Sua biblioteca",
        ["chat.libraryPlaceholder"] = "Pergunte sobre a biblioteca…",
        ["chat.bookTitle"] = "Conversa",
        ["chat.bookPlaceholder"] = "Pergunte sobre o livro…",
        ["chat.passagePlaceholder"] = "Pergunte sobre o trecho…",
        ["chat.limitRead"] = "Até onde li",
        ["chat.limitAll"] = "Livro todo",
        ["chat.startTaste"] = "O que meus livros favoritos têm em comum?",
        ["chat.startNext"] = "O que eu deveria ler agora?",
        ["chat.thinking"] = "Pensando…",
        ["chat.looked.one"] = "Li os detalhes de %{count} livro",
        ["chat.looked.other"] = "Li os detalhes de %{count} livros",
        ["chat.searchedRead"] = "Buscou %{query} até onde você leu",
        ["chat.searchedAll"] = "Buscou %{query} no livro todo",
        ["chat.searchingRead"] = "Buscando %{query} até onde você leu",
        ["chat.searchingAll"] = "Buscando %{query} no livro todo",
        ["chat.matches.one"] = "%{count} trecho",
        ["chat.matches.other"] = "%{count} trechos",
        ["chat.read"] = "Leu %{title}",
        ["chat.reading"] = "Lendo %{title}",
        ["chat.contents"] = "Viu o índice",
        ["chat.contentsRunning"] = "Vendo o índice",
        ["chat.goTo"] = "Ir ao trecho",
        ["chat.changes.one"] = "%{count} alteração para aplicar na web",
        ["chat.changes.other"] = "%{count} alterações para aplicar na web",
        ["chat.finished"] = "Lido",
        ["chat.failed"] = "A IA não respondeu. Tente de novo.",
        ["chat.offline"] = "Sem conexão. Tente de novo com o Wi-Fi ligado.",
        ["chat.ask"] = "Perguntar à IA",
        ["chat.you"] = "Você:",
        ["chat.today"] = "Hoje",
        ["chat.yesterday"] = "Ontem",
    },
}

--- The Kindle's own language (its locale file), for the screens before signing in.
local function kindleLanguage()
    local file = io.open("/var/local/system/locale", "r")
    if not file then
        return nil
    end
    local text = file:read("*a") or ""
    file:close()
    return text:match("LANG=([%a_%-]+)")
end

--- The language in use: the account's in Foliore, or the Kindle's.
function I18n.language()
    local chosen = Settings.get("language")
    if chosen and STRINGS[chosen] then
        return chosen
    end
    local device = kindleLanguage() or (G_reader_settings and G_reader_settings:readSetting("language")) or os.getenv("LANGUAGE") or ""
    device = device:gsub("_", "-")
    if STRINGS[device] then
        return device
    end
    if device:match("^pt") then
        return "pt-BR"
    end
    return "en"
end

--- Which form a count takes in a language: "one" or "other" (CLDR's rules, as Intl.PluralRules).
local function plural(lang, n)
    if lang == "ja" or lang == "zh-CN" then
        return "other"
    end
    if lang == "pt-BR" or lang == "fr" then
        return math.floor(n) <= 1 and n >= 0 and "one" or "other"
    end
    return n == 1 and "one" or "other"
end

--[[--
The text for key, with %{name} filled from vars. With vars.count, the form
for that count (key.one, key.other) where the key has forms.
]]
function I18n.t(key, vars)
    local lang = I18n.language()
    local strings = STRINGS[lang] or STRINGS.en
    if vars and type(vars.count) == "number" then
        local form = key .. "." .. plural(lang, vars.count)
        local other = key .. ".other"
        if strings[form] or STRINGS.en[form] or strings[other] then
            key = (strings[form] or STRINGS.en[form]) and form or other
        end
    end
    local text = strings[key] or STRINGS.en[key] or key
    if vars then
        text = text:gsub("%%{(%w+)}", function(name)
            local value = vars[name]
            return value ~= nil and tostring(value) or ""
        end)
    end
    return text
end

--- Months, days, hours and number signs in the interface's language.
function I18n.formats()
    return require("foliore/dates").format(I18n.language())
end

--- A number as the language writes it: 1234.5 → "1.234,5" in Portuguese (digits: decimals kept, at most).
function I18n.number(value, digits)
    local f = I18n.formats()
    local scale = 10 ^ (digits or 0)
    local rounded = math.floor(value * scale + 0.5) / scale
    local whole = math.floor(math.abs(rounded))
    local text = tostring(whole)
    if f.group ~= "" and (whole >= 10000 or (whole >= 1000 and f.group4)) then
        text = text:reverse():gsub("(%d%d%d)", "%1" .. f.group:reverse()):reverse()
        if text:sub(1, #f.group) == f.group then
            text = text:sub(#f.group + 1)
        end
    end
    local fraction = math.abs(rounded) - whole
    if digits and digits > 0 and fraction > 1e-9 then
        local decimals = string.format("%." .. digits .. "f", fraction):sub(3):gsub("0+$", "")
        text = text .. f.decimal .. decimals
    end
    return (rounded < 0 and "-" or "") .. text
end

--- A time spent: 3725 seconds → "1 h 2 min"; under a minute, "1 min".
function I18n.duration(seconds)
    local f = I18n.formats()
    local minutes = math.max(1, math.floor(seconds / 60 + 0.5))
    local hours = math.floor(minutes / 60)
    local rest = minutes % 60
    if hours == 0 then
        return string.format(f.minute, rest)
    end
    local text = string.format(f.hour, hours):gsub("%d+", I18n.number(hours), 1)
    if rest == 0 then
        return text
    end
    return text .. " " .. string.format(f.minute, rest)
end

--- The text for a server's error code.
function I18n.error(code)
    local key = "error." .. tostring(code or "unknown")
    local text = I18n.t(key)
    if text == key then
        return I18n.t("error.unknown")
    end
    return text
end

return I18n
