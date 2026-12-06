--[[--
How the screen refreshes, as the Kindle's own screens do (on the Colorsoft
above all, whose colours leave more behind than ink): a whole screen that
comes or goes flashes once (GCC16 on colour panels); a window that closes,
and what scrolls, refresh with the page turn's REAGL waveform (GLRC16 on
colour panels, GLR16 on B&W — low ghosting without a full flash); UI chrome
(scrollbar, menus, selections) uses non-flashing GL16; and every few scrolls
one flash clears what is left.
]]
return {
    SCREEN = "flashui",
    WINDOW = "partial",
    SCROLL = "partial",
    FLASH = "flashui",
    FLASH_EVERY = 6,
}
