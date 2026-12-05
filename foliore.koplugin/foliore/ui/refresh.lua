--[[--
How the screen refreshes, as the Kindle's own screens do (on the Colorsoft
above all, whose colours leave more behind than ink): a whole screen that
comes or goes flashes once; a window that closes refreshes with the page
turn's waveform (no flash, little left behind); what scrolls refreshes as the
Kindle's library does, without a flash (the page turn's waveform, on the
colour screen, darkens a whole page of covers before it shows the next), and
every few scrolls of a screen one flash clears what is left.
]]
return {
    SCREEN = "flashui",
    WINDOW = "partial",
    SCROLL = "ui",
    FLASH = "flashui",
    FLASH_EVERY = 6,
}
