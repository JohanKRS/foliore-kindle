--[[--
Kindle Colorsoft / Scribe Colorsoft e-ink display pipeline setup.

Foliore bundles KOReader v2026.07.2, which predates KOReader's October 2026
Kindle Kaleido 3 fixes (koreader/koreader#16226, koreader-base#2557 & #2562):
  1. Enable Kaleido colour waveforms (GCC16 = 14 for flashing clears, GLRC16 = 15
     for REAGL page turns) instead of grayscale GC16 / GLR16.
  2. Switch non-flashing UI refreshes from AUTO (which maps antialiased pixels
     to flashing GC16_PARTIAL on Kindle colour panels) to non-flashing GL16 (3),
     preventing the scrollbar, settings chips, menus and sliders from flashing.
  3. Skip redundant MTK Y4 hardware dithering while colour rendering is enabled
     (the Colorsoft CFA pipeline already dithers and packs per-pixel colour-info
     bits; MDP Y4 dithering adds noise on Colorsoft and turns Scribe Colorsoft gray),
     and drop the dither hint on non-flashing updates that are not REAGL.
  4. Promote large (>= 25% screen) dithered flashui refreshes to full -> GCC16,
     so screen transitions and periodic cover refreshes clear colour ghosting.
  5. Wait for MDP framebuffer read completion after fast/a2 highlights so
     inverted icons/keys are not reverted before the driver finishes reading them.

When running on a newer KOReader that already configures Screen.waveform_color
and Device:hasKaleidoWfm(), setup() is a no-op.
]]
local Device = require("device")
local ffi = require("ffi")
local logger = require("logger")

local Eink = {}

-- From Amazon's Colorsoft / Scribe Colorsoft kernel headers (<linux/hwtcon_ioctl_cmd.h>, FW 5.19.6).
local MTK_WAVEFORM_MODE_GL16 = 3
local MTK_WAVEFORM_MODE_GCC16 = 14
local MTK_WAVEFORM_MODE_GLRC16 = 15
local MXCFB_WAIT_FOR_MDP_COMPLETION = 0x4004464D
local KINDLE_CFA_UI_MIN_AREA = 0.25

local installed = false
-- The colour screen's own waveforms are in use (set up here, or by a newer KOReader).
local active = false
local marker_buf

--- Waits until the driver has read the screen's memory for the update with marker
--- (on the colour screen it reads it a while after the update is sent).
local function waitRead(fb, marker)
    if not marker or marker == 0 then
        return
    end
    if fb.mech_wait_update_mdp then
        fb:mech_wait_update_mdp(marker)
    elseif fb.fd then
        marker_buf = marker_buf or ffi.new("uint32_t[1]")
        marker_buf[0] = marker
        ;(Eink.ioctl or ffi.C.ioctl)(fb.fd, MXCFB_WAIT_FOR_MDP_COMPLETION, marker_buf)
    end
end

function Eink.setup()
    if installed then
        return false
    end
    if not (Device:isKindle() and Device:isMTK() and Device:hasColorScreen()) then
        return false
    end
    local Screen = Device.screen
    if not Screen or not Screen.mech_refresh then
        return false
    end
    -- Already handled by KOReader itself (v2026.10+).
    if Screen.waveform_color and Device.hasKaleidoWfm and Device:hasKaleidoWfm() then
        installed, active = true, true
        return false
    end

    pcall(require, "ffi/posix_h")

    -- Screen first: mxc_update only reads these once hasKaleidoWfm() is true.
    Screen.waveform_color = MTK_WAVEFORM_MODE_GCC16
    Screen.waveform_color_reagl = MTK_WAVEFORM_MODE_GLRC16
    -- Keep waveform_flashui pointing at AUTO so flashing transitions still flash.
    Screen.waveform_ui = MTK_WAVEFORM_MODE_GL16
    Device.hasKaleidoWfm = function()
        return true
    end

    local orig_mech_refresh = Screen.mech_refresh
    local no = function() return false end

    Screen.mech_refresh = function(fb, is_flashing, waveform_mode, x, y, w, h, dither)
        local color_on = fb.isColorEnabled and fb:isColorEnabled()
        -- Large dithered flashui updates use full -> GCC16 to clear colour ghosting cleanly.
        if dither and is_flashing and color_on and fb.waveform_color
          and waveform_mode == fb.waveform_flashui
          and w and h and w * h >= KINDLE_CFA_UI_MIN_AREA * fb:getWidth() * fb:getHeight() then
            waveform_mode = fb.waveform_full
        end
        -- As KOReader's own refresh_mtk: on colour panels, dithering a partial update that is not
        -- REAGL (a GL16 "ui" one) only adds artifacts.
        if dither and not is_flashing and waveform_mode ~= fb.waveform_reagl then
            dither = nil
        end

        local prev_marker = fb.marker
        local ret
        if dither and color_on and fb.device then
            -- Hide canHWDither during refresh_mtk so MTK_EPDC_FLAG_USE_DITHERING_Y4 is not set,
            -- while keeping the dither hint for mxc_update's GLRC16 / GCC16 promotion.
            local dev = fb.device
            local prev = rawget(dev, "canHWDither")
            dev.canHWDither = no
            local ok, res = pcall(orig_mech_refresh, fb, is_flashing, waveform_mode, x, y, w, h, dither)
            dev.canHWDither = prev
            if not ok then
                error(res)
            end
            ret = res
        else
            ret = orig_mech_refresh(fb, is_flashing, waveform_mode, x, y, w, h, dither)
        end

        if not fb.mech_wait_update_mdp and fb.fd
          and (waveform_mode == fb.waveform_fast or waveform_mode == fb.waveform_a2)
          and fb.marker ~= prev_marker then
            waitRead(fb, fb.marker)
        end
        return ret
    end

    installed, active = true, true
    logger.info("Foliore: enabled Kindle Colorsoft Kaleido waveforms (GL16/GLRC16/GCC16)")
    return true
end

--- Whether the colour screen's own waveforms are in use (set up here, or by a newer KOReader).
function Eink.active()
    return active
end

--[[--
Refreshes a part of the screen just painted in one burst, each pixel once: the
places of covers with the colour page turn's waveform (GLRC16), a stronger
refresh than the "ui" one, as the Kindle's own library gives its covers, and
the rest (rectangles that overlap none of them) with the "ui" one (GL16). All
are sent together, without waiting for the one before (KOReader would wait for
each REAGL one to end, one after the other); then only the driver's reading of
the screen for the last one is waited for, so nothing paints over them before
it. Does nothing (false) without the colour screen's waveforms.
]]
function Eink.refresh(covers, rest)
    local Screen = Device.screen
    if not active or not Screen or #covers + #(rest or {}) == 0 then
        return false
    end
    local before = Screen.marker
    local wait = Screen.mech_wait_update_complete
    Screen.mech_wait_update_complete = nil
    local ok, err = pcall(function()
        for _, r in ipairs(covers) do
            Screen:refreshPartial(r.x, r.y, r.w, r.h, true)
        end
        for _, r in ipairs(rest or {}) do
            Screen:refreshUI(r.x, r.y, r.w, r.h)
        end
    end)
    Screen.mech_wait_update_complete = wait
    if not ok then
        logger.warn("Foliore: refresh failed", err)
        return false
    end
    if Screen.marker ~= before then
        waitRead(Screen, Screen.marker)
    end
    return true
end

return Eink
