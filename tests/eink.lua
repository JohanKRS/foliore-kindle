-- Kindle Colorsoft e-ink pipeline setup and disjoint Library cover/scrollbar refresh regions.
package.path = "foliore.koplugin/?.lua;" .. package.path

local function loadEink(device)
    package.loaded["foliore/ui/eink"] = nil
    package.loaded["device"] = device
    package.loaded["logger"] = { info = function() end, warn = function() end, dbg = function() end }
    return require("foliore/ui/eink")
end

-- 1. Unpatched KOReader (v2026.07.2) on Kindle Colorsoft.
do
    local calls, ioctls = {}, {}
    local proto = {
        isKindle = function() return true end,
        isMTK = function() return true end,
        hasColorScreen = function() return true end,
        canHWDither = function() return true end,
        hasKaleidoWfm = function() return false end,
    }
    local dev = setmetatable({}, { __index = proto })
    local color_enabled = true
    local screen = {
        device = dev,
        fd = 42,
        marker = 0,
        waveform_ui = 257,
        waveform_flashui = 257,
        waveform_full = 2,
        waveform_reagl = 4,
        waveform_partial = 4,
        waveform_fast = 1,
        waveform_a2 = 6,
        getWidth = function() return 1264 end,
        getHeight = function() return 1680 end,
        isColorEnabled = function() return color_enabled end,
        mech_refresh = function(fb, is_flashing, waveform_mode, x, y, w, h, dither)
            fb.marker = fb.marker + 1
            calls[#calls + 1] = {
                flashing = is_flashing,
                wfm = waveform_mode,
                dither = dither,
                hw_dither = fb.device:canHWDither(),
                x = x, y = y, w = w, h = h,
            }
            if w == -1 then
                error("boom")
            end
            return "ok"
        end,
    }
    dev.screen = screen

    local Eink = loadEink(dev)
    Eink.ioctl = function(fd, req, buf)
        ioctls[#ioctls + 1] = { fd = fd, req = req, marker = tonumber(buf[0]) }
        return 0
    end

    assert(Eink.setup() == true)
    assert(Eink.setup() == false, "setup must be idempotent")
    assert(screen.waveform_color == 14)
    assert(screen.waveform_color_reagl == 15)
    assert(screen.waveform_ui == 3, "non-flashing UI must use GL16, not AUTO")
    assert(screen.waveform_flashui == 257, "flashui must keep AUTO for flashing transitions")
    assert(dev:hasKaleidoWfm() == true)

    -- Dithered partial scroll -> GLR16 passed through with canHWDither suppressed (no Y4 double-dither).
    assert(screen:mech_refresh(false, 4, 0, 129, 1220, 1411, true) == "ok")
    assert(calls[#calls].wfm == 4 and calls[#calls].dither == true and calls[#calls].hw_dither == false)
    assert(dev:canHWDither() == true, "canHWDither must be restored after refresh")

    -- Non-flashing UI refresh on scrollbar/settings -> stays GL16, never promoted.
    screen:mech_refresh(false, screen.waveform_ui, 1236, 129, 28, 1411, true)
    assert(calls[#calls].wfm == 3 and calls[#calls].hw_dither == false)
    screen:mech_refresh(false, screen.waveform_ui, 0, 0, 1264, 1680, false)
    assert(calls[#calls].wfm == 3 and calls[#calls].hw_dither == true)

    -- Large (>= 25%) dithered flashui -> promoted to waveform_full (which mxc_update turns into GCC16).
    screen:mech_refresh(true, screen.waveform_flashui, 0, 129, 1220, 1411, true)
    assert(calls[#calls].wfm == screen.waveform_full and calls[#calls].hw_dither == false)

    -- Small (< 25%) dithered flashui -> stays flashui.
    screen:mech_refresh(true, screen.waveform_flashui, 0, 0, 200, 200, true)
    assert(calls[#calls].wfm == screen.waveform_flashui)

    -- Non-dithered full-screen flashui -> stays flashui.
    screen:mech_refresh(true, screen.waveform_flashui, 0, 0, 1264, 1680, false)
    assert(calls[#calls].wfm == screen.waveform_flashui)

    -- Error inside orig_mech_refresh still restores canHWDither.
    assert(not pcall(screen.mech_refresh, screen, false, 4, 0, 0, -1, 100, true))
    assert(dev:canHWDither() == true, "canHWDither must be restored on error")

    -- When colour rendering is disabled, canHWDither stays enabled.
    color_enabled = false
    screen:mech_refresh(false, 4, 0, 0, 1264, 1680, true)
    assert(calls[#calls].hw_dither == true)
    color_enabled = true

    -- Fast & A2 updates wait for MXCFB_WAIT_FOR_MDP_COMPLETION.
    assert(#ioctls == 0)
    screen:mech_refresh(false, screen.waveform_fast, 10, 10, 100, 50, false)
    assert(#ioctls == 1 and ioctls[1].fd == 42 and ioctls[1].req == 0x4004464D and ioctls[1].marker == screen.marker)
    screen:mech_refresh(false, screen.waveform_a2, 10, 10, 100, 50, false)
    assert(#ioctls == 2 and ioctls[2].marker == screen.marker)

    -- If KOReader already provides mech_wait_update_mdp, skip our fallback ioctl.
    screen.mech_wait_update_mdp = function() return 0 end
    screen:mech_refresh(false, screen.waveform_fast, 10, 10, 100, 50, false)
    assert(#ioctls == 2)
end

-- 2. Already-patched KOReader (v2026.10+) -> no-op.
do
    local orig = function() end
    local screen = { waveform_color = 14, waveform_ui = 3, mech_refresh = orig }
    local dev = {
        isKindle = function() return true end,
        isMTK = function() return true end,
        hasColorScreen = function() return true end,
        hasKaleidoWfm = function() return true end,
        screen = screen,
    }
    local Eink = loadEink(dev)
    assert(Eink.setup() == false)
    assert(screen.mech_refresh == orig)
end

-- 3. B&W Kindle -> no-op.
do
    local orig = function() end
    local screen = { waveform_ui = 257, mech_refresh = orig }
    local dev = {
        isKindle = function() return true end,
        isMTK = function() return true end,
        hasColorScreen = function() return false end,
        screen = screen,
    }
    local Eink = loadEink(dev)
    assert(Eink.setup() == false)
    assert(screen.waveform_ui == 257 and screen.waveform_color == nil and screen.mech_refresh == orig)
end

-- 4. Library:refreshScroll keeps cover grid (GLRC16/GCC16) strictly disjoint from scrollbar (GL16)
--    even after 8px EPDC dither alignment on both Colorsoft (1264px) and Paperwhite (1236px).
for _, width in ipairs({ 1264, 1236 }) do
    local height = width == 1264 and 1680 or 1648
    local refreshes = {}
    local Geom = {}
    Geom.__index = Geom
    function Geom:new(o) return setmetatable(o or {}, self) end
    function Geom:openIntersectWith(b)
        return self.x <= b.x + b.w and b.x <= self.x + self.w
           and self.y <= b.y + b.h and b.y <= self.y + self.h
    end
    for _, name in ipairs({ "foliore/ui/library", "foliore/ui/base", "foliore/ui/chrome", "foliore/ui/covers",
        "foliore/ui/organize", "foliore/theme" }) do
        package.loaded[name] = nil
    end
    package.loaded["device"] = {
        screen = { getWidth = function() return width end, getHeight = function() return height end },
        isTouchDevice = function() return true end,
        hasKeys = function() return false end,
        hasColorScreen = function() return width == 1264 end,
    }
    package.loaded["ui/geometry"] = Geom
    package.loaded["ui/gesturerange"] = { new = function(_, o) return o end }
    package.loaded["ui/widget/container/inputcontainer"] = {
        extend = function(self, o)
            o = o or {}
            o.__index = o
            return setmetatable(o, { __index = self })
        end,
    }
    package.loaded["ui/widget/notification"] = {}
    package.loaded["ui/uimanager"] = {
        setDirty = function(_, _, mode, region) refreshes[#refreshes + 1] = { mode = mode, region = region } end,
    }
    package.loaded["ui/time"] = { to_ms = function() return 0 end }
    package.loaded["foliore/theme"] = {
        S = function(n) return math.floor(n * width / 632 + 0.5) end,
    }
    package.loaded["foliore/ui/chrome"] = { HEADER = 64, BAR = 70, MARGIN = 28 }
    package.loaded["foliore/ui/covers"] = {}
    package.loaded["foliore/ui/organize"] = {}
    package.loaded["foliore/store"] = {}
    package.loaded["foliore/sync"] = {}
    package.loaded["foliore/updater"] = {}
    package.loaded["foliore/i18n"] = { t = function(k) return k end }
    package.loaded["logger"] = { err = function() end }

    local Library = require("foliore/ui/library")
    local S = package.loaded["foliore/theme"].S
    local lib = setmetatable({
        dimen = Geom:new{ x = 0, y = 0, w = width, h = height },
        content = height * 3,
        scroll = { top = S(64) + 1, height = height - S(70) - (S(64) + 1), content = height * 3 },
    }, { __index = Library })

    lib:refreshScroll("partial", lib.scroll)
    assert(#refreshes == 2)
    local covers, bar = refreshes[1], refreshes[2]
    assert(covers.mode == "partial" and bar.mode == "ui")
    assert(not covers.region:openIntersectWith(bar.region), "covers and bar must not merge in UIManager")
    -- Covers end at width - S(28); covers region must include all covers.
    assert(covers.region.x == 0 and covers.region.w >= width - S(28))
    -- Even after 8px EPDC dither alignment, covers right edge must stay <= bar left edge.
    local covers_aligned_right = math.ceil((covers.region.x + covers.region.w) / 8) * 8
    local bar_aligned_left = math.floor(bar.region.x / 8) * 8
    assert(covers_aligned_right <= bar_aligned_left,
        string.format("8px-aligned overlap at width %d: %d > %d", width, covers_aligned_right, bar_aligned_left))
    -- Scrollbar thumb itself sits strictly inside barRegion.
    local track = lib:barTrack()
    assert(track.x >= bar.region.x and track.x + track.w <= bar.region.x + bar.region.w)

    -- When everything fits (no scrollbar), falls back to full viewport width.
    refreshes = {}
    lib.content = lib.scroll.height
    lib.scroll.content = lib.scroll.height
    lib:refreshScroll("partial", lib.scroll)
    assert(#refreshes == 1 and refreshes[1].mode == "partial" and refreshes[1].region.w == width)
end

print("Colorsoft e-ink pipeline and disjoint scrollbar refresh passed.")
