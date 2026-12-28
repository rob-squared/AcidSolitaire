/* AcidSolitaire for 68k Macintosh: menus, dialogs, version, Finder bundle and memory size.
   The pictures, sounds, facts and help text are in Assets.r (made by tools/make_assets.py). */
#include "Multiverse.r"

/* ---------------------------------------------------------------- menus
   The enable mask has one bit per item: bit 0 is item 1 (separators are cleared). */
resource 'MBAR' (128) { { 128, 129, 130, 131, 132 } };

resource 'MENU' (128) {
    128, textMenuProc, 0x7FFFFFFD, enabled, apple,
    {
        "About AcidSolitaire\0xC9", noIcon, noKey, noMark, plain;
        "-", noIcon, noKey, noMark, plain;
    }
};

resource 'MENU' (129) {
    129, textMenuProc, 0x7FFFFDB7, enabled, "File",
    {
        "New Game", noIcon, "N", noMark, plain;
        "Restart Game", noIcon, "R", noMark, plain;
        "Play Game Number\0xC9", noIcon, "G", noMark, plain;
        "-", noIcon, noKey, noMark, plain;
        "Statistics\0xC9", noIcon, "I", noMark, plain;
        "Reset Statistics\0xC9", noIcon, noKey, noMark, plain;
        "-", noIcon, noKey, noMark, plain;
        "Export Backup\0xC9", noIcon, "E", noMark, plain;
        "Import Backup\0xC9", noIcon, noKey, noMark, plain;
        "-", noIcon, noKey, noMark, plain;
        "Quit", noIcon, "Q", noMark, plain;
    }
};

resource 'MENU' (130) {
    130, textMenuProc, 0x7FFFFFFB, enabled, "Edit",
    {
        "Undo", noIcon, "Z", noMark, plain;
        "Redo", noIcon, "Y", noMark, plain;
        "-", noIcon, noKey, noMark, plain;
        "Cut", noIcon, "X", noMark, plain;
        "Copy", noIcon, "C", noMark, plain;
        "Paste", noIcon, "V", noMark, plain;
        "Clear", noIcon, noKey, noMark, plain;
    }
};

resource 'MENU' (131) {
    131, textMenuProc, 0x7FFFFFB7, enabled, "Game",
    {
        "AcidSolitaire", noIcon, "1", noMark, plain;
        "AcidFreecell", noIcon, "2", noMark, plain;
        "AcidSpider", noIcon, "3", noMark, plain;
        "-", noIcon, noKey, noMark, plain;
        "Hint", noIcon, "H", noMark, plain;
        "Find Card\0xC9", noIcon, "F", noMark, plain;
        "-", noIcon, noKey, noMark, plain;
        "How to Play\0xC9", noIcon, "/", noMark, plain;
    }
};

resource 'MENU' (132) {
    132, textMenuProc, 0x7FFFF7BB, enabled, "Options",
    {
        "Solitaire: Draw One Card", noIcon, noKey, noMark, plain;
        "Solitaire: Draw Three Cards", noIcon, noKey, noMark, plain;
        "-", noIcon, noKey, noMark, plain;
        "Spider: One Suit", noIcon, noKey, noMark, plain;
        "Spider: Two Suits", noIcon, noKey, noMark, plain;
        "Spider: Four Suits", noIcon, noKey, noMark, plain;
        "-", noIcon, noKey, noMark, plain;
        "Auto Move to Top Stacks", noIcon, noKey, noMark, plain;
        "Click to Move", noIcon, noKey, noMark, plain;
        "Animate Cards", noIcon, noKey, noMark, plain;
        "Sound", noIcon, noKey, noMark, plain;
        "-", noIcon, noKey, noMark, plain;
        "Card Back", noIcon, "\0x1B", "\0xC8", plain;
        "Background", noIcon, "\0x1B", "\0xC9", plain;
        "Simple Card Faces", noIcon, noKey, noMark, plain;
        "New Background After Each Win", noIcon, noKey, noMark, plain;
    }
};

resource 'MENU' (200) {
    200, textMenuProc, allEnabled, enabled, "Card Back",
    {
        "Blue", noIcon, noKey, noMark, plain;
        "Saturn", noIcon, noKey, noMark, plain;
        "Starfield", noIcon, noKey, noMark, plain;
        "Crab", noIcon, noKey, noMark, plain;
        "Pickle", noIcon, noKey, noMark, plain;
    }
};

resource 'MENU' (201) {
    201, textMenuProc, allEnabled, enabled, "Background",
    {
        "Galaxy", noIcon, noKey, noMark, plain;
        "Ocean", noIcon, noKey, noMark, plain;
        "Beach", noIcon, noKey, noMark, plain;
        "Felt", noIcon, noKey, noMark, plain;
        "Marbles", noIcon, noKey, noMark, plain;
    }
};

/* ---------------------------------------------------------------- alerts */
resource 'ALRT' (129) { { 0, 0, 120, 380 }, 129, { OK, visible, sound1; OK, visible, sound1; OK, visible, sound1; OK, visible, sound1 }, alertPositionMainScreen };
resource 'DITL' (129) { {
    { 88, 290, 108, 368 }, Button { enabled, "New Game" };
    { 88, 200, 108, 278 }, Button { enabled, "Cancel" };
    { 12, 72, 76, 368 }, StaticText { disabled, "This game is still in progress. Start a new game anyway? The current game will count as a loss." };
} };

resource 'ALRT' (130) { { 0, 0, 110, 380 }, 130, { OK, visible, sound1; OK, visible, sound1; OK, visible, sound1; OK, visible, sound1 }, alertPositionMainScreen };
resource 'DITL' (130) { {
    { 78, 290, 98, 368 }, Button { enabled, "Restart" };
    { 78, 200, 98, 278 }, Button { enabled, "Cancel" };
    { 12, 72, 66, 368 }, StaticText { disabled, "Start this game again from the beginning? It won't count as a loss." };
} };

resource 'ALRT' (132) { { 0, 0, 110, 380 }, 132, { OK, visible, sound1; OK, visible, sound1; OK, visible, sound1; OK, visible, sound1 }, alertPositionMainScreen };
resource 'DITL' (132) { {
    { 78, 290, 98, 368 }, Button { enabled, "Reset" };
    { 78, 200, 98, 278 }, Button { enabled, "Cancel" };
    { 12, 72, 66, 368 }, StaticText { disabled, "Reset the statistics for this game? This can't be undone." };
} };

resource 'ALRT' (133) { { 0, 0, 110, 380 }, 133, { OK, visible, sound1; OK, visible, sound1; OK, visible, sound1; OK, visible, sound1 }, alertPositionMainScreen };
resource 'DITL' (133) { {
    { 78, 290, 98, 368 }, Button { enabled, "Quit" };
    { 12, 72, 66, 368 }, StaticText { disabled, "AcidSolitaire doesn't have enough memory. Quit some other programs, or give it more memory in its Get Info window, then try again." };
} };

resource 'ALRT' (134) { { 0, 0, 110, 380 }, 134, { OK, visible, sound1; OK, visible, sound1; OK, visible, sound1; OK, visible, sound1 }, alertPositionMainScreen };
resource 'DITL' (134) { {
    { 78, 290, 98, 368 }, Button { enabled, "Quit" };
    { 12, 72, 66, 368 }, StaticText { disabled, "AcidSolitaire needs a Macintosh with colour (System 7 or later with 32-bit Color QuickDraw)." };
} };

resource 'ALRT' (135) { { 0, 0, 110, 380 }, 135, { OK, visible, silent; OK, visible, silent; OK, visible, silent; OK, visible, silent }, alertPositionMainScreen };
resource 'DITL' (135) { {
    { 78, 290, 98, 368 }, Button { enabled, "OK" };
    { 12, 72, 66, 368 }, StaticText { disabled, "^0" };
} };

resource 'ALRT' (136) { { 0, 0, 120, 380 }, 136, { OK, visible, sound1; OK, visible, sound1; OK, visible, sound1; OK, visible, sound1 }, alertPositionMainScreen };
resource 'DITL' (136) { {
    { 88, 290, 108, 368 }, Button { enabled, "Restore" };
    { 88, 200, 108, 278 }, Button { enabled, "Cancel" };
    { 12, 72, 76, 368 }, StaticText { disabled, "Restore this backup? It replaces your settings, statistics and the games in progress that it includes." };
} };

/* ---------------------------------------------------------------- dialogs */
resource 'DLOG' (130) { { 0, 0, 196, 340 }, dBoxProc, invisible, noGoAway, 0, 130, "", alertPositionMainScreen };
resource 'DITL' (130) { {
    { 162, 250, 182, 320 }, Button { enabled, "OK" };
    { 14, 20, 34, 320 }, StaticText { disabled, "AcidSolitaire Collection" };
    { 36, 20, 52, 320 }, StaticText { disabled, "AcidSolitaire, AcidFreecell and AcidSpider" };
    { 58, 20, 74, 320 }, StaticText { disabled, "Version 1.2 for 68k Macintosh" };
    { 80, 20, 96, 320 }, StaticText { disabled, "\0xA9 2009\0xD02026 robsquared" };
    { 104, 20, 152, 320 }, StaticText { disabled, "Privacy: sites.google.com/rob-squared.com/acidsolitaire/home" };
} };

resource 'DLOG' (131) { { 0, 0, 126, 320 }, movableDBoxProc, invisible, noGoAway, 0, 131, "Play Game Number", alertPositionMainScreen };
resource 'DITL' (131) { {
    { 92, 230, 112, 300 }, Button { enabled, "Play" };
    { 92, 146, 112, 216 }, Button { enabled, "Cancel" };
    { 12, 20, 44, 300 }, StaticText { disabled, "Which game number? Each number deals the same cards on every version." };
    { 56, 22, 72, 298 }, EditText { enabled, "" };
} };

resource 'DLOG' (132) { { 0, 0, 120, 320 }, movableDBoxProc, invisible, noGoAway, 0, 132, "Find Card", alertPositionMainScreen };
resource 'DITL' (132) { {
    { 86, 230, 106, 300 }, Button { enabled, "Find" };
    { 86, 146, 106, 216 }, Button { enabled, "Cancel" };
    { 12, 20, 44, 300 }, StaticText { disabled, "Which card? Type its rank and suit, like QH, 10S, AC or 7D." };
    { 52, 22, 68, 298 }, EditText { enabled, "" };
} };

/* ---------------------------------------------------------------- Finder */
type 'ACDS' { pstring; };
resource 'ACDS' (0, "Owner resource") { "AcidSolitaire 1.2" };

resource 'FREF' (128) { 'APPL', 0, "" };
resource 'FREF' (129) { 'pref', 1, "" };
resource 'BNDL' (128) {
    'ACDS', 0,
    {
        'ICN#', { 0, 128; 1, 128 };
        'FREF', { 0, 128; 1, 129 };
    }
};

resource 'vers' (1) {
    0x01, 0x20, release, 0x00, verUS, "1.2", "1.2 (68k), \0xA9 2009\0xD02026 robsquared"
};

resource 'SIZE' (-1) {
    reserved, acceptSuspendResumeEvents, reserved, canBackground, doesActivateOnFGSwitch,
    backgroundAndForeground, dontGetFrontClicks, ignoreChildDiedEvents, is32BitCompatible,
    isHighLevelEventAware, onlyLocalHLEvents, notStationeryAware, dontUseTextEditServices,
    notDisplayManagerAware, reserved, reserved,
    4096 * 1024,   /* preferred */
    3072 * 1024    /* minimum */
};


