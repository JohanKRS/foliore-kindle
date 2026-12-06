--[[--
How the screen refreshes, as the Kindle's own screens do (on the Colorsoft
above all, whose colours leave more behind than ink): a whole screen that
comes or goes flashes once (GCC16 when it shows covers on the colour screen);
a window that closes refreshes with the page turn's waveform (GLRC16 over
covers on the colour screen); what scrolls, and the library's grid when it
changes, refreshes without a flash, as KOReader's own lists of covers do (GL16
on the colour screen: the page turn's waveform, there a full GLRC16 update,
blinks on every scroll), and every few scrolls one flash clears what is left.
]]
return {
    SCREEN = "flashui",
    WINDOW = "partial",
    SCROLL = "ui",
    FLASH = "flashui",
    FLASH_EVERY = 6,
}
