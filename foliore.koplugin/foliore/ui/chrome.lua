--[[--
The bars the screens share: the library's header (the name, the search, ✦ and
Organize), the header of a book's page (Back and ✦), and the bottom bar
(Library, the book in the middle, the account), as on the phone and the
upright tablet.
]]
local Covers = require("foliore/ui/covers")
local Device = require("device")
local Geom = require("ui/geometry")
local I18n = require("foliore/i18n")
local Paths = require("foliore/paths")
local RenderImage = require("ui/renderimage")
local Store = require("foliore/store")
local Theme = require("foliore/theme")

local S = Theme.S

local Chrome = {}

Chrome.HEADER = 64
Chrome.BAR = 70
-- The library's margin at the sides, the header's and the grid's.
Chrome.MARGIN = 28
-- How much higher than on the phone the book in the bottom bar stands, with the words centred in the bar.
Chrome.LIFT = 4

--- The library's header. opts: search (the text searched), onSearch, onAI, onOrganize, organize_open.
function Chrome.header(screen, bb, opts)
    local p = Theme.palette()
    local w = bb:getWidth()
    Theme.rect(bb, 0, 0, w, S(Chrome.HEADER), p.bg)
    Theme.text(bb, S(Chrome.MARGIN), S(45), "Foliore", Theme.face(Theme.SERIF, 36), p.ink)

    -- The search in the page's middle, as wide on either side as the name leaves it.
    local px, py, pw, ph = Chrome.searchBox(w)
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
    local ax = w - S(Chrome.MARGIN) - icon - S(52)
    Chrome.ai(screen, bb, ax, icon, opts)
    local ox = w - S(Chrome.MARGIN) - icon
    -- While its window is open the button only changes its colour, as on the web.
    Theme.paintIcon(bb, "tune", ox, S(19), icon, opts.organize_open and p.hex.brass or p.hex.ink)
    screen:tap(ox - S(10), 0, icon + S(26), S(Chrome.HEADER), opts.onOrganize)

    Theme.rule(bb, S(Chrome.HEADER))
end

--- The header's search box (x, y, w, h), centred on a screen w wide.
function Chrome.searchBox(w)
    return S(160), S(10), w - 2 * S(160), S(44)
end

--- A page's header: ← Back on the left (or ← and the page's name, opts.label), ✦ on the right.
function Chrome.backHeader(screen, bb, opts)
    local p = Theme.palette()
    local w = bb:getWidth()
    Theme.rect(bb, 0, 0, w, S(Chrome.HEADER), p.bg)
    local icon = S(26)
    Theme.paintIcon(bb, "back", S(40), S(19), icon, p.hex.ink)
    local face = Theme.face(opts.label and Theme.SANS_BOLD or Theme.SANS, 17)
    local tw = Theme.text(bb, S(40) + icon + S(12), S(38), opts.label or I18n.t("book.back"), face, p.ink,
        w - S(40) - icon - S(12) - S(100))
    screen:tap(0, 0, S(40) + icon + S(12) + tw + S(20), S(Chrome.HEADER), opts.onBack)
    Chrome.ai(screen, bb, w - S(40) - icon, icon, opts)
    Theme.rule(bb, S(Chrome.HEADER))
end

--[[--
The ✦ in a header, at x (icon px square), only when the account has an AI key:
opts.onAI(anchor) opens its menu under it; while it is open the ✦ deepens
its colour, with no background, as on the web.
]]
function Chrome.ai(screen, bb, x, icon, opts)
    if not opts.onAI or not require("foliore/ai").keyed() then
        return
    end
    local p = Theme.palette()
    local cx, cy = x + math.floor(icon / 2), S(19) + math.floor(icon / 2)
    Theme.paintIcon(bb, "auto-awesome", x, S(19), icon, opts.ai_open and p.hex.brass_ink or p.hex.brass)
    local anchor = Geom:new{ x = cx - S(23), y = cy - S(23), w = S(46), h = S(46) }
    screen:tap(x - S(12), 0, icon + S(24), S(Chrome.HEADER), function()
        opts.onAI(anchor)
    end)
end

local avatar_bb, avatar_version

function Chrome.forgetAvatar()
    if avatar_bb then avatar_bb:free() end
    avatar_bb, avatar_version = nil, nil
end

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
The bottom bar. opts: active ("library", "book" or "account"), book (the one in the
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
    -- Icon and word centred in the bar, every word on one line; the book in the middle rises with them.
    local label_y = top + S(52)
    local face = Theme.face(Theme.SANS, 13.5)

    -- Library
    local active = opts.active == "library"
    local icon = S(27)
    local cx = math.floor(third / 2)
    Theme.paintIcon(bb, "library", cx - math.floor(icon / 2), top + S(13), icon, active and p.hex.brass or p.hex.ink)
    -- The active one is marked by its colour alone, in the same weight as the others.
    local lf = face
    local label = I18n.t("nav.library")
    Theme.text(bb, cx - math.floor(Theme.textWidth(label, lf) / 2), label_y, label, lf, active and p.brass_ink or p.ink)
    screen:tap(0, top, third, h - top, opts.onLibrary)

    -- The book in the middle, standing over the bar, and the bar rising around it (as on the phone).
    cx = math.floor(w / 2)
    local book = opts.book
    if book then
        Chrome.rise(bb, cx, top, line, Chrome.LIFT)
        -- 36 by 52, as on the phone: the cover fills it, cut to the middle (as object-fit: cover).
        local cw, ch = S(36), S(52)
        local cx0, cy = cx - math.floor(cw / 2), top - S(15 + Chrome.LIFT)
        local ratio = Covers.ratio(book.id, false)
        local iw, ih = cw, math.floor(cw * ratio + 0.5)
        if ih < ch then
            iw, ih = math.floor(ch / ratio + 0.5), ch
        end
        local image = Covers.get(book.id, iw, ih, false)
        if image then
            bb:blitFrom(image, cx0, cy, math.floor((image:getWidth() - cw) / 2), math.floor((image:getHeight() - ch) / 2), cw, ch)
            Covers.corners(bb, cx0, cy, cw, ch, S(3), p.bg)
        else
            Covers.paint(bb, book, cx0, cy, cw, ch, false, S(3))
        end
        -- How far it was read, as under the covers of the library (a book read again too).
        local fraction = require("foliore/ui/library").progress(book)
        if fraction then
            Chrome.progress(bb, cx0, cy + ch - S(3), cw, S(3), fraction)
        end
        active = opts.active == "book"
        label = opts.label or I18n.t("nav.continue")
        Theme.text(bb, cx - math.floor(Theme.textWidth(label, lf) / 2), label_y, label, lf, active and p.brass_ink or p.ink)
        screen:tap(third, top - S(20 + Chrome.LIFT), w - 2 * third, h - top + S(20 + Chrome.LIFT), opts.onBook)
    end

    -- The account
    cx = w - math.floor(third / 2)
    local size = S(28)
    Chrome.avatar(bb, cx - math.floor(size / 2), top + S(12), size)
    local account = Store.get("account")
    label = account and account.username or ""
    active = opts.active == "account"
    Theme.text(bb, cx - math.floor(math.min(Theme.textWidth(label, lf), third - S(20)) / 2), label_y, label, lf,
        active and p.brass_ink or p.ink, third - S(20))
    screen:tap(w - third, top, third, h - top, opts.onAccount)
end

--[[--
The bar's rise around the book in the middle, as the web draws it on the
phone: 58 wide and 20 over the bar's line, round at the top and curving into
the bar at its foot, filled with the bar's colour; the line goes up and over
it, unbroken. cx: its middle; top: the bar's line (line pixels thick).
]]
function Chrome.rise(bb, cx, top, line, lift)
    lift = lift or 0
    local p = Theme.palette()
    local tall = 21 + lift
    local w, h = S(58), S(tall)
    local x, y = cx - math.floor(w / 2), top + line - h
    local key = "rise-" .. p.hex.bg:sub(2) .. p.hex.ink:sub(2) .. "-" .. line .. "-" .. lift
    local shape = Theme.svg(key, function()
        -- The line's width in the drawing's units (58 across), so that it matches the bar's.
        local t = line * 58 / w
        local half = t / 2
        local xl, xr, yb, yt = 6 + half, 52 - half, tall - half, half
        local path = string.format(
            "M0 %.3f H%.3f A6 6 0 0 0 %.3f %.3f V%.3f A6.5 6.5 0 0 1 %.3f %.3f H%.3f A6.5 6.5 0 0 1 %.3f %.3f V%.3f A6 6 0 0 0 %.3f %.3f H58",
            yb, xl - 6, xl, yb - 6, yt + 6.5, xl + 6.5, yt, xr - 6.5, xr, yt + 6.5, yb - 6, xr + 6, yb)
        local fill = string.format("M0 %.1fh.5A5.5 5.5 0 0 0 6 %.1fV7a7 7 0 0 1 7-7h32a7 7 0 0 1 7 7v%.1fa5.5 5.5 0 0 0 5.5 5.5h.5v1H0z",
            tall - 1, tall - 6.5, tall - 13.5)
        return '<svg xmlns="http://www.w3.org/2000/svg" viewBox="0 0 58 ' .. tall .. '" width="' .. w .. '" height="' .. h .. '">'
            .. '<path fill="' .. p.hex.bg .. '" d="' .. fill .. '"/>'
            .. '<path fill="none" stroke="' .. p.hex.ink .. '" stroke-width="' .. string.format("%.3f", t) .. '" d="' .. path .. '"/>'
            .. "</svg>"
    end, w, h)
    if shape then
        -- The bar's own line stops under the rise; the drawing carries it over.
        Theme.rect(bb, x, top, w, line, p.bg)
        bb:alphablitFrom(shape, x, y, 0, 0, w, h)
    end
end

--- A reading progress bar over the foot of a cover: read part in brass, the rest lightened.
function Chrome.progress(bb, x, y, w, h, fraction)
    local p = Theme.palette()
    local done = math.floor(w * math.max(0, math.min(1, fraction)) + 0.5)
    bb:lightenRect(x + done, y, w - done, h, 0.55)
    Theme.rect(bb, x, y, done, h, p.brass)
end

--- The battery's level now, 0 to 100 (nil where there is none).
function Chrome.batteryLevel()
    if not Device:hasBattery() then
        return nil
    end
    local pd = Device:getPowerDevice()
    local ok, level = pcall(pd.getCapacity, pd)
    if not ok or type(level) ~= "number" then
        return nil
    end
    return math.max(0, math.min(100, math.floor(level + 0.5)))
end

--- The battery, ending at right on the line at cy: "78%" and its outline,
--- with a bolt while it charges. Returns where it starts.
function Chrome.battery(bb, right, cy)
    local level = Chrome.batteryLevel()
    if not level then
        return right
    end
    local pd = Device:getPowerDevice()
    local charging = select(2, pcall(pd.isCharging, pd)) == true
    local p = Theme.palette()
    local w, h, nub, line = S(25), S(13), S(2), math.max(1, S(1.5))
    local x, y = right - nub - w, cy - math.floor(h / 2)
    Theme.border(bb, x, y, w, h, line, p.ink, S(3))
    Theme.rect(bb, x + w, cy - S(3), nub, S(6), p.ink)
    local pad = line + math.max(1, S(1.5))
    Theme.rect(bb, x + pad, y + pad, math.floor((w - 2 * pad) * level / 100 + 0.5), h - 2 * pad, p.ink)
    local face = Theme.face(Theme.SANS, 15)
    local text = I18n.t("reader.percent", { percent = level })
    local tx = x - S(8) - Theme.textWidth(text, face)
    Theme.text(bb, tx, cy + S(5), text, face, p.muted)
    if charging then
        local icon = S(18)
        tx = tx - S(2) - icon
        Theme.paintIcon(bb, "charging", tx, cy - math.floor(icon / 2), icon, p.hex.muted)
    end
    return tx
end

return Chrome
