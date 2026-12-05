--[[--
How the screen refreshes, as the Kindle's own screens do (on the Colorsoft
above all, whose colours leave more behind than ink): a whole screen that
comes or goes flashes once; a window that closes, and what scrolls, refresh
with the page turn's waveform (no flash, and little left behind); and every
few scrolls of a screen one flash clears what is left.
]]
return {
    SCREEN = "flashui",
    WINDOW = "partial",
    SCROLL = "partial",
    FLASH = "flashpartial",
    FLASH_EVERY = 6,
}
