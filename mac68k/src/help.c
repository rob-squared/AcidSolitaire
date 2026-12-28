/* The How to Play window: the shared help text (help.json) in a scrolling TextEdit view. */

#include "app.h"

static WindowPtr sHelp;
static TEHandle sTE;
static ControlHandle sBar;
#define HELP_W 460
#define HELP_H 340
#define BAR_W 16

int HelpIsWindow(WindowPtr w) { return sHelp && w == sHelp; }

static short LineHeight(void) { return (**sTE).lineHeight; }

static short VisibleLines(void)
{
    Rect v = (**sTE).viewRect;
    return (short)((v.bottom - v.top) / LineHeight());
}

static void SetScrollMax(void)
{
    short max = (**sTE).nLines - VisibleLines();
    if (max < 0) max = 0;
    SetControlMaximum(sBar, max);
}

/* Scrolls the text so the first visible line is the scroll bar's value. */
static void SyncText(void)
{
    short want = -GetControlValue(sBar) * LineHeight();
    short now = (**sTE).destRect.top - (**sTE).viewRect.top;
    if (want != now) TEScroll(0, (short)(want - now), sTE);
}

static void ScrollBy(short lines)
{
    SetControlValue(sBar, GetControlValue(sBar) + lines);
    SyncText();
}

static pascal void ScrollAction(ControlHandle c, short part)
{
    short page = VisibleLines() - 1;
    (void)c;
    switch (part) {
    case inUpButton: ScrollBy(-1); break;
    case inDownButton: ScrollBy(1); break;
    case inPageUp: ScrollBy((short)-page); break;
    case inPageDown: ScrollBy(page); break;
    }
}

void HelpOpen(void)
{
    Rect r, view, screen;
    Handle text;
    if (sHelp) { SelectWindow(sHelp); return; }
    AcidScreenBounds(&screen);
    SetRect(&r, 0, 0, HELP_W, HELP_H);
    OffsetRect(&r, (screen.right - HELP_W) / 2, GetMBarHeight() + 40);
    sHelp = NewCWindow(NULL, &r, "\pHow to Play", true, noGrowDocProc, (WindowPtr)-1, true, 0);
    if (!sHelp) return;
    AcidSetPortWindow(sHelp);
    TextFont(kFontIDGeneva);
    TextSize(10);
    SetRect(&view, 8, 6, HELP_W - BAR_W - 6, HELP_H - 6);
    sTE = TENew(&view, &view);
    text = GetResource('TEXT', 128);
    if (text) {
#if ACID_CARBON
        /* On Mac OS X, Command-H is Hide, so Hint is Shift-Command-H. */
        Munger(text, 0, "Hint (Command-H)", 16, "Hint (Shift-Command-H)", 22);
#endif
        HLock(text);
        TESetText(*text, GetHandleSize(text), sTE);
        HUnlock(text);
        ReleaseResource(text);
    }
    TECalText(sTE);
    SetRect(&r, HELP_W - BAR_W + 1, -1, HELP_W + 1, HELP_H + 1);
    sBar = NewControl(sHelp, &r, "\p", true, 0, 0, 0, scrollBarProc, 0);
    SetScrollMax();
}

void HelpClose(void)
{
    if (!sHelp) return;
    TEDispose(sTE);
    DisposeWindow(sHelp);
    sHelp = NULL; sTE = NULL; sBar = NULL;
}

void HelpUpdate(void)
{
    Rect r;
    AcidSetPortWindow(sHelp);
    AcidWindowBounds(sHelp, &r);
    EraseRect(&r);
    TEUpdate(&r, sTE);
    DrawControls(sHelp);
}

void HelpActivate(int active)
{
    if (!sBar) return;
    HiliteControl(sBar, active ? 0 : 255);
}

void HelpClick(Point where, EventRecord *ev)
{
    ControlHandle c;
    short part;
    (void)ev;
    AcidSetPortWindow(sHelp);
    part = FindControl(where, sHelp, &c);
    if (!part || c != sBar) return;
    if (part == inThumb) {
        TrackControl(c, where, NULL);
        SyncText();
    } else {
        {
            static ControlActionUPP upp;
            if (!upp) upp = AcidControlUPP(ScrollAction);
            TrackControl(c, where, upp);
        }
    }
}

void HelpKey(char c)
{
    short page = VisibleLines() - 1;
    AcidSetPortWindow(sHelp);
    switch (c) {
    case 0x1E: ScrollBy(-1); break;                    /* up arrow */
    case 0x1F: ScrollBy(1); break;                     /* down arrow */
    case 0x0B: ScrollBy((short)-page); break;          /* page up */
    case 0x0C: case ' ': ScrollBy(page); break;        /* page down */
    case 0x01: ScrollBy(-32000); break;                /* home */
    case 0x04: ScrollBy(32000); break;                 /* end */
    case 0x1B: HelpClose(); break;                     /* escape */
    }
}
