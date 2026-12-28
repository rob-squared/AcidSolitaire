/* AcidSolitaire for 68k Macintosh: start-up, menus, the event loop and dialogs.
   Needs System 7 or later with Color QuickDraw (any 68020/030/040 colour Mac); made for Mac OS 8.1. */
#include <string.h>
#include "app.h"

#ifndef suspendResumeMessage
#define suspendResumeMessage 0x01
#endif
#ifndef resumeFlag
#define resumeFlag 1
#endif

enum { M_APPLE = 128, M_FILE, M_EDIT, M_GAME, M_OPTIONS, M_BACK = 200, M_BG = 201 };
enum { I_ABOUT = 1 };
enum { I_NEW = 1, I_RESTART, I_NUMBER, I_F_SEP1, I_STATS, I_RESETSTATS, I_F_SEP2, I_EXPORT, I_IMPORT, I_F_SEP3, I_QUIT };
enum { I_UNDO = 1, I_REDO, I_E_SEP, I_CUT, I_COPY, I_PASTE, I_CLEAR };
enum { I_SOL = 1, I_FREE, I_SPIDER, I_G_SEP1, I_HINT, I_FIND, I_G_SEP2, I_HELP };
enum { I_DRAW1 = 1, I_DRAW3, I_O_SEP1, I_SUIT1, I_SUIT2, I_SUIT4, I_O_SEP2, I_AUTO, I_CLICK, I_ANIM, I_SOUND,
       I_O_SEP3, I_CARDBACK, I_BACKGROUND, I_SIMPLE, I_RANDOMBG };

static int gQuit;
static int gInBackground;

static void InitToolbox(void)
{
#if !ACID_CARBON
    /* A roomier stack than the classic default, before the heap grows to fill the partition. */
    SetApplLimit((Ptr)((long)LMGetApplLimit() - 32L * 1024));
    InitGraf(&qd.thePort);
    InitFonts();
    InitWindows();
    InitMenus();
    TEInit();
    InitDialogs(NULL);
    MaxApplZone();
    MoreMasters(); MoreMasters(); MoreMasters();
#endif
    InitCursor();
    FlushEvents(everyEvent, 0);
}

static void Fatal(short alertID)
{
    InitCursor();
    StopAlert(alertID, NULL);
    ExitToShell();
}

/* ---------------------------------------------------------------- Apple events */
static pascal OSErr AEQuit(const AppleEvent *e, AppleEvent *r, long refcon)
{
    (void)e; (void)r; (void)refcon;
    gQuit = 1;
    return noErr;
}

static pascal OSErr AENothing(const AppleEvent *e, AppleEvent *r, long refcon)
{
    (void)e; (void)r; (void)refcon;
    return noErr;
}

static void InstallAppleEvents(void)
{
    long resp;
    if (Gestalt(gestaltAppleEventsAttr, &resp) != noErr) return;
    AEInstallEventHandler(kCoreEventClass, kAEOpenApplication, AcidAEUPP(AENothing), 0, false);
    AEInstallEventHandler(kCoreEventClass, kAEOpenDocuments, AcidAEUPP(AENothing), 0, false);
    AEInstallEventHandler(kCoreEventClass, kAEPrintDocuments, AcidAEUPP(AENothing), 0, false);
    AEInstallEventHandler(kCoreEventClass, kAEQuitApplication, AcidAEUPP(AEQuit), 0, false);
}

/* ---------------------------------------------------------------- menus */
static void SetupMenus(void)
{
    Handle mbar = GetNewMBar(128);
    SetMenuBar(mbar);
#if ACID_CARBON
    {
        long resp = 0;
        MenuHandle file = GetMenuHandle(M_FILE);
        /* On Mac OS X, Quit lives in the application menu (it sends the quit Apple event). */
        if (Gestalt(gestaltMenuMgrAttr, &resp) == noErr && (resp & gestaltMenuMgrAquaLayoutMask)) {
            DeleteMenuItem(file, I_QUIT);
            DeleteMenuItem(file, I_F_SEP3);
        }
        /* Command-H is Hide there, so Hint becomes Shift-Command-H. */
        SetMenuItemModifiers(GetMenuHandle(M_GAME), I_HINT, kMenuShiftModifier);
    }
#else
    AppendResMenu(GetMenuHandle(M_APPLE), 'DRVR');
#endif
    InsertMenu(GetMenu(M_BACK), -1);
    InsertMenu(GetMenu(M_BG), -1);
    DrawMenuBar();
}

static void Enable(MenuHandle m, short item, int on)
{
    if (on) AcidEnableItem(m, item); else AcidDisableItem(m, item);
}

void UpdateMenus(void)
{
    MenuHandle file = GetMenuHandle(M_FILE), edit = GetMenuHandle(M_EDIT), game = GetMenuHandle(M_GAME);
    MenuHandle opt = GetMenuHandle(M_OPTIONS), back = GetMenuHandle(M_BACK), bg = GetMenuHandle(M_BG);
    WindowPtr front = FrontWindow();
    int da = !ACID_CARBON && front && AcidWindowKind(front) < 0;   /* a desk accessory */
    short i;
    (void)file;
    Enable(edit, I_UNDO, da || GameCanUndo());
    Enable(edit, I_REDO, !da && GameCanRedo());
    for (i = I_CUT; i <= I_CLEAR; i++) Enable(edit, i, da);
    AcidCheckItem(game, I_SOL, gBoard.kind == KIND_SOLITAIRE);
    AcidCheckItem(game, I_FREE, gBoard.kind == KIND_FREECELL);
    AcidCheckItem(game, I_SPIDER, gBoard.kind == KIND_SPIDER);
    Enable(game, I_HINT, !gBoard.finished);
    AcidCheckItem(opt, I_DRAW1, gSet.drawCount == 1);
    AcidCheckItem(opt, I_DRAW3, gSet.drawCount == 3);
    AcidCheckItem(opt, I_SUIT1, gSet.spiderSuits == 1);
    AcidCheckItem(opt, I_SUIT2, gSet.spiderSuits == 2);
    AcidCheckItem(opt, I_SUIT4, gSet.spiderSuits == 4);
    AcidCheckItem(opt, I_AUTO, gSet.autoMove);
    AcidCheckItem(opt, I_CLICK, gSet.tapToMove);
    AcidCheckItem(opt, I_ANIM, gSet.animate);
    AcidCheckItem(opt, I_SOUND, gSet.sound);
    AcidCheckItem(opt, I_RANDOMBG, gSet.randomBg);
    AcidCheckItem(opt, I_SIMPLE, gSet.simpleCards);
    for (i = 0; i < 5; i++) { AcidCheckItem(back, i + 1, gSet.cardBack == i); AcidCheckItem(bg, i + 1, gSet.background == i); }
}

static void DoMenu(long choice)
{
    short menu = (short)(choice >> 16), item = (short)(choice & 0xFFFF);
    HiliteMenu(0);   /* before any dialog opens */
    switch (menu) {
    case M_APPLE:
        if (item == I_ABOUT) ShowAbout();
#if !ACID_CARBON
        else {
            Str255 name;
            GetMenuItemText(GetMenuHandle(M_APPLE), item, name);
            OpenDeskAcc(name);
        }
#endif
        break;
    case M_FILE:
        switch (item) {
        case I_NEW: CmdNewGame(); break;
        case I_RESTART: CmdRestart(); break;
        case I_NUMBER: CmdPlayNumber(); break;
        case I_STATS: CmdStats(); break;
        case I_RESETSTATS: CmdResetStats(); break;
        case I_EXPORT: CmdExportBackup(); break;
        case I_IMPORT: CmdImportBackup(); break;
        case I_QUIT: gQuit = 1; break;
        }
        break;
    case M_EDIT: {
#if !ACID_CARBON
        static const short sysEdit[] = { 0, 0, 0, 0, 2, 3, 4, 5 };
        if (item >= I_UNDO && item <= I_CLEAR && (item == I_UNDO || item >= I_CUT) && SystemEdit(sysEdit[item == I_UNDO ? 0 : item] ))
            break;
#endif
        if (item == I_UNDO) CmdUndo();
        else if (item == I_REDO) CmdRedo();
        break;
    }
    case M_GAME:
        switch (item) {
        case I_SOL: CmdSwitch(KIND_SOLITAIRE); break;
        case I_FREE: CmdSwitch(KIND_FREECELL); break;
        case I_SPIDER: CmdSwitch(KIND_SPIDER); break;
        case I_HINT: CmdHint(); break;
        case I_FIND: CmdFind(); break;
        case I_HELP: HelpOpen(); break;
        }
        break;
    case M_OPTIONS:
        switch (item) {
        case I_DRAW1: CmdSetDraw(1); break;
        case I_DRAW3: CmdSetDraw(3); break;
        case I_SUIT1: CmdSetSpiderSuits(1); break;
        case I_SUIT2: CmdSetSpiderSuits(2); break;
        case I_SUIT4: CmdSetSpiderSuits(4); break;
        case I_AUTO: CmdToggle(&gSet.autoMove); break;
        case I_CLICK: CmdToggle(&gSet.tapToMove); break;
        case I_ANIM: CmdToggle(&gSet.animate); break;
        case I_SOUND: CmdToggle(&gSet.sound); break;
        case I_RANDOMBG: CmdToggle(&gSet.randomBg); break;
        case I_SIMPLE: CmdToggleSimple(); break;
        }
        break;
    case M_BACK: CmdSetCardBack(item - 1); break;
    case M_BG: CmdSetBackground(item - 1); break;
    }
}

/* ---------------------------------------------------------------- dialogs */
/* Puts the game back on screen at once after a dialog closes (no waiting for the update event,
   which a following alert would hold up). */
void GameRefreshWindow(void)
{
    GrafPtr old;
    if (!gWin) return;
    GetPort(&old);
    AcidSetPortWindow(gWin);
    PresentAll();
    AcidValidWindow(gWin);
    SetPort(old);
}

int ConfirmAlert(short alertID)
{
    int ok;
    InitCursor();
    ok = CautionAlert(alertID, NULL) == 1;
    GameRefreshWindow();
    return ok;
}

int AskText(short dialogID, Str255 text)
{
    DialogPtr d = GetNewDialog(dialogID, NULL, (WindowPtr)-1);
    short item = 0, type;
    Handle h;
    Rect r;
    if (!d) return 0;
    SetDialogDefaultItem(d, 1);
    SetDialogCancelItem(d, 2);
    GetDialogItem(d, 4, &type, &h, &r);
    SetDialogItemText(h, text);
    SelectDialogItemText(d, 4, 0, 32767);
    ShowWindow(AcidDialogWindow(d));
    do ModalDialog(NULL, &item); while (item != 1 && item != 2);
    GetDialogItemText(h, text);
    DisposeDialog(d);
    GameRefreshWindow();
    return item == 1;
}

void ShowAbout(void)
{
    DialogPtr d = GetNewDialog(130, NULL, (WindowPtr)-1);
    short item = 0;
    if (!d) return;
    SetDialogDefaultItem(d, 1);
    ShowWindow(AcidDialogWindow(d));
    do ModalDialog(NULL, &item); while (item != 1);
    DisposeDialog(d);
    GameRefreshWindow();
}

/* ---------------------------------------------------------------- events */
static void DoMouseDown(EventRecord *ev)
{
    WindowPtr w;
    short part = FindWindow(ev->where, &w);
    switch (part) {
    case inMenuBar:
        UpdateMenus();
        DoMenu(MenuSelect(ev->where));
        break;
#if !ACID_CARBON
    case inSysWindow:
        SystemClick(ev, w);
        break;
#endif
    case inDrag: {
        Rect screen;
        AcidScreenBounds(&screen);
        DragWindow(w, ev->where, &screen);
        break;
    }
    case inGoAway:
        if (TrackGoAway(w, ev->where)) {
            if (w == gWin) gQuit = 1;
            else if (HelpIsWindow(w)) HelpClose();
        }
        break;
    case inContent:
        if (w != FrontWindow()) { SelectWindow(w); break; }
        {
            Point p = ev->where;
            AcidSetPortWindow(w);
            GlobalToLocal(&p);
            if (w == gWin) GameMouseDown(p, ev);
            else if (HelpIsWindow(w)) HelpClick(p, ev);
        }
        break;
    }
}

static void DoEvent(EventRecord *ev)
{
    switch (ev->what) {
    case mouseDown:
        DoMouseDown(ev);
        break;
    case keyDown:
    case autoKey: {
        char c = (char)(ev->message & charCodeMask);
        if (ev->modifiers & cmdKey) {
#if ACID_CARBON
            if (ev->what == keyDown) { UpdateMenus(); DoMenu(MenuEvent(ev)); }   /* honours Shift-Command keys */
#else
            if (ev->what == keyDown) { UpdateMenus(); DoMenu(MenuKey(c)); }
#endif
        } else if (HelpIsWindow(FrontWindow())) HelpKey(c);
        else if (FrontWindow() == gWin) GameKey(c);
        break;
    }
    case updateEvt: {
        WindowPtr w = (WindowPtr)ev->message;
        BeginUpdate(w);
        if (w == gWin) GameUpdateWindow();
        else if (HelpIsWindow(w)) HelpUpdate();
        EndUpdate(w);
        break;
    }
    case activateEvt:
        if (HelpIsWindow((WindowPtr)ev->message)) HelpActivate((ev->modifiers & activeFlag) != 0);
        break;
    case osEvt:
        if (((ev->message >> 24) & 0xFF) == suspendResumeMessage) {
            if (ev->message & resumeFlag) { gInBackground = 0; InitCursor(); GameResume(); }
            else { gInBackground = 1; GamePause(); }
        }
        break;
    case kHighLevelEvent:
        AEProcessAppleEvent(ev);
        break;
    }
}

int main(void)
{
    long qdv = 0;
    Rect r;
    short sw, sh, top, mbar;
    Rect screen;
    InitToolbox();
    if (Gestalt(gestaltQuickdrawVersion, &qdv) != noErr || qdv < gestalt32BitQD) Fatal(134);
    InstallAppleEvents();
    SetupMenus();
    LoadPrefs();

    AcidScreenBounds(&screen);
    sw = screen.right - screen.left;
    sh = screen.bottom - screen.top;
    mbar = GetMBarHeight();
    top = (sh - WIN_H) / 2 + 10;
    if (top < mbar + 20) top = mbar + 20;
    SetRect(&r, (sw - WIN_W) / 2, top, (sw - WIN_W) / 2 + WIN_W, top + WIN_H);
    gWin = NewCWindow(NULL, &r, "\pAcidSolitaire", false, noGrowDocProc, (WindowPtr)-1, true, 0);
    if (!gWin || !GfxInit()) Fatal(133);
    SoundInit();
    GameInit();
    ShowWindow(gWin);
    AcidSetPortWindow(gWin);

    while (!gQuit) {
        EventRecord ev;
        long sleep = gInBackground ? 60 : GameSleepTicks();
        if (WaitNextEvent(everyEvent, &ev, sleep, NULL)) DoEvent(&ev);
        if (!gQuit) GameIdle();
    }
    GameQuit();
    SoundQuit();
    return 0;
}
