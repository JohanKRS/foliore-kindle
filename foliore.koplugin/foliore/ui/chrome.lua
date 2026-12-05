--[[--
The bars the screens share: the library's header (the name, the search, ✦ and
Organize), the header of a book's page (Back and ✦), and the bottom bar
(Library, the book in the middle, the account), as on the phone and the
upright tablet.
]]
local Covers = require("foliore/ui/covers")
local I18n = require("foliore/i18n")
local Paths = require("foliore/paths")
local RenderImage = require("ui/renderimage")
local Store = require("foliore/store")
local Theme = require("foliore/theme")

local S = Theme.S

local Chrome = {}

Chrome.HEADER = 64
Chrome.BAR = 70

--- The library's header. opts: search (the text searched), onSearch, onAI, onOrganize.
function Chrome.header(screen, bb, opts)
    local p = Theme.palette()
    local w = bb:getWidth()
    Theme.rect(bb, 0, 0, w, S(Chrome.HEADER), p.bg)
    Theme.text(bb, S(36), S(45), "Foliore", Theme.face(Theme.SERIF, 36), p.ink)

    local px, py, pw, ph = S(160), S(10), w - S(160) - S(136), S(44)
    Theme.border(bb, px, py, pw, ph, math.max(1, S(1)), p.field, math.floor(ph / 2))
    Theme.paintIcon(bb, "search", px + S(16), py + S(11), S(22), p.hex.muted)
    local face = Theme.face(Theme.SANS, 15)
    local text_x = px + S(48)
    screen:tap(px, py, pw, ph, opts.onSearch)
    if opts.search and opts.search ~= "" then
        Theme.text(bb, text_x, py + S(28), opts.search, face, p.ink, pw - S(96))
        local size = S(22)
        local cx = px + pw - S(14) - size
        Theme.paintIcon(bb, "close", cx, py + S(11), size, p.hex.muted)
        screen:tap(cx - S(10), py, size + S(24), ph, opts.onClear)
    else
        Theme.text(bb, text_x, py + S(28), I18n.t("search.placeholder"), face, p.muted, pw - S(60))
    end

    local icon = S(26)
    local ax = w - S(36) - icon - S(52)
    Theme.paintIcon(bb, "auto-awesome", ax, S(19), icon, p.hex.brass)
    screen:tap(ax - S(10), 0, icon + S(20), S(Chrome.HEADER), opts.onAI)
    local ox = w - S(36) - icon
    Theme.paintIcon(bb, "tune", ox, S(19), icon, p.hex.ink)
    screen:tap(ox - S(10), 0, icon + S(26), S(Chrome.HEADER), opts.onOrganize)

    Theme.rule(bb, S(Chrome.HEADER))
end

--- A page's header: ← Back on the left, ✦ on the right.
function Chrome.backHeader(screen, bb, opts)
    local p = Theme.palette()
    local w = bb:getWidth()
    Theme.rect(bb, 0, 0, w, S(Chrome.HEADER), p.bg)
    local icon = S(26)
    Theme.paintIcon(bb, "back", S(40), S(19), icon, p.hex.ink)
    local face = Theme.face(Theme.SANS, 17)
    local tw = Theme.text(bb, S(40) + icon + S(12), S(38), I18n.t("book.back"), face, p.ink)
    screen:tap(0, 0, S(40) + icon + S(12) + tw + S(20), S(Chrome.HEADER), opts.onBack)
    if opts.onAI then
        local ax = w - S(40) - icon
        Theme.paintIcon(bb, "auto-awesome", ax, S(19), icon, p.hex.brass)
        screen:tap(ax - S(16), 0, icon + S(32), S(Chrome.HEADER), opts.onAI)
    end
    Theme.rule(bb, S(Chrome.HEADER))
end

local avatar_bb, avatar_version

local function avatar(size)
    local version = Store.get("account") and Store.get("account").avatar
    if not version then
        return nil
    end
    if avatar_bb and avatar_version == version .. size then
        return avatar_bb
    end
    local path = Paths.cache("avatar.jpg")
    if not Paths.exists(path) then
        return nil
    end
    local ok, image = pcall(RenderImage.renderImageFile, RenderImage, path, false, size, size)
    if not ok or not image then
        return nil
    end
    if avatar_bb then
        avatar_bb:free()
    end
    avatar_bb, avatar_version = image, version .. size
    return image
end

--- The account's picture, or its initial in a circle, at (x, y) of side size.
function Chrome.avatar(bb, x, y, size)
    local p = Theme.palette()
    local image = avatar(size)
    if image then
        bb:blitFrom(image, x, y, 0, 0, size, size)
        Theme.circleMask(bb, x, y, size, p.bg)
        return
    end
    Theme.circle(bb, x + math.floor(size / 2), y + math.floor(size / 2), math.floor(size / 2), p.brass)
    local account = Store.get("account")
    local name = account and account.username or ""
    local initial = name:match("^[%z\1-\127\194-\244][\128-\191]*") or ""
    initial = initial:upper()
    local face = Theme.face(Theme.SANS_BOLD, size * 0.5 * 632 / bb:getWidth())
    local iw = Theme.textWidth(initial, face)
    Theme.text(bb, x + math.floor((size - iw) / 2), y + math.floor(size / 2 + Theme.ascent(face) * 0.36), initial, face, p.bg)
end

--[[--
The bottom bar. opts: active ("library" or "book"), book (the one in the
middle), label (its word: Continue or Read), onLibrary, onBook, onAccount.
]]
function Chrome.bottomBar(screen, bb, opts)
    local p = Theme.palette()
    local w, h = bb:getWidth(), bb:getHeight()
    local top = h - S(Chrome.BAR)
    local line = math.max(1, S(1))
    Theme.rect(bb, 0, top, w, h - top, p.bg)
    Theme.rect(bb, 0, top, w, line, p.ink)
    local third = math.floor(w / 3)
    local label_y = h - S(14)
    local face = Theme.face(Theme.SANS, 13.5)
    local bold = Theme.face(Theme.SANS_BOLD, 13.5)

    -- Library
    local active = opts.active == "library"
    local icon = S(27)
    local cx = math.floor(third / 2)
    Theme.paintIcon(bb, "library", cx - math.floor(icon / 2), top + S(17), icon, active and p.hex.brass or p.hex.ink)
    local lf = active and bold or face
    local label = I18n.t("nav.library")
    Theme.text(bb, cx - math.floor(Theme.textWidth(label, lf) / 2), label_y, label, lf, active and p.brass_ink or p.ink)
    screen:tap(0, top, third, h - top, opts.onLibrary)

    -- The book in the middle, raised in a tab above the bar.
    cx = math.floor(w / 2)
    local book = opts.book
    if book then
        local tab_w, tab_h = S(48), S(27)
        local tx, ty = cx - math.floor(tab_w / 2), top - tab_h
        -- A ring of the page's colour around the tab keeps it clear over a dark cover.
        Theme.roundRect(bb, tx - line, ty - line, tab_w + 2 * line, tab_h + S(12), p.bg, S(7))
        Theme.border(bb, tx, ty, tab_w, tab_h + S(12), line, p.ink, S(6))
        Theme.rect(bb, tx, top, tab_w, S(14), p.bg)
        Theme.rect(bb, tx + line, ty + line, tab_w - 2 * line, tab_h, p.bg)
        local cw = S(36)
        local ch = math.floor(cw * Covers.ratio(book.id, false) + 0.5)
        local cy = ty + S(5)
        Covers.paint(bb, book, tx + S(6), cy, cw, ch, false, S(2))
        local fraction = book.reading and book.reading.fraction
        if fraction and fraction > 0 and not (book.reading.finishedAt or book.reading.abandonedAt) then
            Chrome.progress(bb, tx + S(6), cy + ch - S(3), cw, S(3), fraction)
        end
        active = opts.active == "book"
        lf = active and bold or face
        label = opts.label or I18n.t("nav.continue")
        Theme.text(bb, cx - math.floor(Theme.textWidth(label, lf) / 2), label_y, label, lf, active and p.brass_ink or p.ink)
        screen:tap(third, ty, w - 2 * third, h - ty, opts.onBook)
    end

    -- The account
    cx = w - math.floor(third / 2)
    local size = S(28)
    Chrome.avatar(bb, cx - math.floor(size / 2), top + S(13), size)
    local account = Store.get("account")
    label = account and account.username or ""
    Theme.text(bb, cx - math.floor(math.min(Theme.textWidth(label, face), third - S(20)) / 2), label_y, label, face, p.ink, third - S(20))
    screen:tap(w - third, top, third, h - top, opts.onAccount)
end

--- A reading progress bar over the foot of a cover: read part in brass, the rest lightened.
function Chrome.progress(bb, x, y, w, h, fraction)
    local p = Theme.palette()
    local done = math.floor(w * math.max(0, math.min(1, fraction)) + 0.5)
    bb:lightenRect(x + done, y, w - done, h, 0.55)
    Theme.rect(bb, x, y, done, h, p.brass)
end

return Chrome
