-- Kindle Colorsoft e-ink pipeline setup.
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

    -- Non-flashing UI refresh (a scroll of covers, the scrollbar, settings) -> stays GL16, never promoted,
    -- and not dithered (as KOReader's own refresh_mtk on colour panels).
    screen:mech_refresh(false, screen.waveform_ui, 0, 129, 1264, 1411, true)
    assert(calls[#calls].wfm == 3 and calls[#calls].dither == nil)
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

    -- One burst: every cover place with the page turn's waveform, dithered (so GLRC16), then the rest
    -- with "ui" (GL16), none waiting for the one before; then one wait for the driver to read the last.
    local waits = 0
    screen.mech_wait_update_complete = function() waits = waits + 1 end
    local wait_fn = screen.mech_wait_update_complete
    screen.refreshPartial = function(fb, x, y, w, h, d)
        assert(fb.mech_wait_update_complete == nil, "no wait between the covers")
        return fb:mech_refresh(false, fb.waveform_partial, x, y, w, h, d)
    end
    screen.refreshUI = function(fb, x, y, w, h, d)
        assert(fb.mech_wait_update_complete == nil, "no wait in the burst")
        return fb:mech_refresh(false, fb.waveform_ui, x, y, w, h, d)
    end
    assert(Eink.active() == true)
    local n, before_ioctls = #calls, #ioctls
    assert(Eink.refresh({ { x = 50, y = 160, w = 364, h = 540 }, { x = 450, y = 160, w = 364, h = 540 } },
        { { x = 0, y = 160, w = 50, h = 540 }, { x = 0, y = 700, w = 1264, h = 100 } }) == true)
    assert(#calls == n + 4 and calls[n + 1].wfm == 4 and calls[n + 1].dither == true and calls[n + 2].x == 450)
    assert(calls[n + 1].hw_dither == false, "no Y4 dithering on the covers")
    assert(calls[n + 3].wfm == 3 and calls[n + 3].dither == nil and calls[n + 4].y == 700, "the rest with GL16")
    assert(screen.mech_wait_update_complete == wait_fn and waits == 0)
    assert(#ioctls == before_ioctls + 1 and ioctls[#ioctls].marker == screen.marker)
    assert(Eink.refresh({}, {}) == false)

    -- If KOReader already provides mech_wait_update_mdp, skip our fallback ioctl.
    local mdp = {}
    screen.mech_wait_update_mdp = function(_, marker) mdp[#mdp + 1] = marker return 0 end
    screen:mech_refresh(false, screen.waveform_fast, 10, 10, 100, 50, false)
    assert(#ioctls == 3)
    Eink.refresh({ { x = 50, y = 160, w = 364, h = 540 } }, {})
    assert(#ioctls == 3 and mdp[#mdp] == screen.marker)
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
    assert(Eink.active() == false)
    assert(Eink.refresh({ { x = 0, y = 0, w = 10, h = 10 } }, {}) == false)
end

print("Colorsoft e-ink pipeline passed.")
