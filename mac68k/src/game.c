/* Game controller: turns clicks, drags and menu commands into board changes, sounds, stats and saves.
   Follows web/js/game.js (the shared behaviour of every version). */
#include <stdio.h>
#include <string.h>
#include "app.h"

WindowPtr gWin;
Board gBoard;
Layout gL;

/* ---------------------------------------------------------------- state */
#define UNDO_MAX 300
static Snap *sUndo, *sRedo;
static short sUndoStart, sUndoCount, sRedoCount;

static int sHintActive, sHintStock, sHintBlinkOn;
static short sHintPile, sHintIndex, sHintTarget;
static long sHintBlinkAt;

static unsigned char sFound[MAXCARDS];
static int sFoundActive;
static long sFoundUntil;

enum { MS_NORMAL, MS_ONE_LEFT, MS_NONE };
static short sMovesStatus;
enum { OV_NONE, OV_WIN, OV_NOMOVES, OV_STATS };
static short sOverlay;
static short sFact = -1;

static long sResumeAt;
static int sPaused;
static long sLastClock = -1;
static long sSaveAt;

static Board sBefore;
static Layout sOldL;
static unsigned char sHidden[MAXCARDS];

typedef struct { long when; short kind, arg; } Timer;
#define NTIMERS 16
static Timer sTimers[NTIMERS];
static short sNTimers;
enum { T_SOUND, T_AUTOSTEP };
static short sAutoFlips;

static unsigned long sSeed;

long Now(void) { return TickCount(); }

void CToPStr(const char *c, Str255 p)
{
    short n = (short)strlen(c);
    if (n > 255) n = 255;
    p[0] = (unsigned char)n;
    memcpy(p + 1, c, n);
}

/* ---------------------------------------------------------------- timers */
static void AddTimer(long delay, short kind, short arg)
{
    if (sNTimers >= NTIMERS) return;
    sTimers[sNTimers].when = Now() + delay;
    sTimers[sNTimers].kind = kind;
    sTimers[sNTimers].arg = arg;
    sNTimers++;
}

static void CancelTimers(short kind)
{
    short i, j = 0;
    for (i = 0; i < sNTimers; i++) if (sTimers[i].kind != kind) sTimers[j++] = sTimers[i];
    sNTimers = j;
}

/* Plays any sound whose time has come (also called between animation frames). */
static void RunSoundTimers(void)
{
    short i, j = 0;
    long now = Now();
    for (i = 0; i < sNTimers; i++) {
        if (sTimers[i].kind == T_SOUND && sTimers[i].when <= now) PlaySnd(sTimers[i].arg);
        else sTimers[j++] = sTimers[i];
    }
    sNTimers = j;
}

static void MoveSounds(int toFoundation, short liftDelay)
{
    if (liftDelay) AddTimer(liftDelay, T_SOUND, SND_DRAW); else PlaySnd(SND_DRAW);
    AddTimer(liftDelay + 8, T_SOUND, toFoundation ? SND_FOUNDATION : SND_LAND);
}

/* ---------------------------------------------------------------- helpers */
static long RandomGameNumber(void)
{
    sSeed = sSeed * 1103515245UL + 12345UL;
    return 1 + (long)((sSeed >> 8) % 999999UL);
}

static void Fresh(short kind, long number)
{
    Deal(&gBoard, kind, number ? number : RandomGameNumber(), gSet.drawCount, gSet.spiderSuits);
}

static void FlushTime(void)
{
    long now = Now(), d;
    if (sPaused) return;
    if (gBoard.finished) { sResumeAt = now; return; }
    d = now - sResumeAt;
    if (d > 120L * 60) d = 120L * 60;     /* ignore long idle gaps */
    if (d > 0) gBoard.elapsed += d;
    sResumeAt = now;
}

static void MarkDirty(void)
{
    if (!sSaveAt) sSaveAt = Now() + 10L * 60;
}

static void SaveCurrent(void)
{
    PackBoard(&gBoard, &gSaved[gBoard.kind]);
    gHasSaved[gBoard.kind] = 1;
}

static void ClearUndo(void) { sUndoStart = sUndoCount = sRedoCount = 0; }

static void PushUndo(const Board *b)
{
    short idx;
    if (!sUndo) return;
    idx = (short)((sUndoStart + sUndoCount) % UNDO_MAX);
    PackBoard(b, &sUndo[idx]);
    if (sUndoCount == UNDO_MAX) sUndoStart = (short)((sUndoStart + 1) % UNDO_MAX);
    else sUndoCount++;
}

int GameCanUndo(void) { return sUndoCount > 0; }
int GameCanRedo(void) { return sRedoCount > 0; }

static void RectUnion(Rect *a, const Rect *b)
{
    if (b->left >= b->right || b->top >= b->bottom) return;
    if (a->left >= a->right || a->top >= a->bottom) { *a = *b; return; }
    if (b->left < a->left) a->left = b->left;
    if (b->top < a->top) a->top = b->top;
    if (b->right > a->right) a->right = b->right;
    if (b->bottom > a->bottom) a->bottom = b->bottom;
}

static void CardRect(const Layout *L, short id, Rect *r)
{
    SetRect(r, L->x[id], L->y[id], L->x[id] + L->cw, L->y[id] + L->ch);
}

static void SlotRect(const Layout *L, short p, Rect *r)
{
    SetRect(r, L->slotX[p], L->slotY[p], L->slotX[p] + L->cw, L->slotY[p] + L->ch);
}

static void PileArea(const Board *b, const Layout *L, short p, Rect *r)
{
    short i;
    Rect c;
    SetRect(r, 0, 0, 0, 0);
    if (p < 0 || !L->hasSlot[p]) return;
    SlotRect(L, p, r);
    if (p == P_STOCK) r->left -= 25;
    if (p == P_WASTE) r->left -= L->cw;
    for (i = 0; i < b->len[p]; i++) { CardRect(L, b->cards[p][i], &c); RectUnion(r, &c); }
}

static short FoundationCards(const Board *b)
{
    short i, n = 0;
    for (i = 0; i < b->nFound; i++) n += b->len[P_F0 + i];
    return n;
}

/* ---------------------------------------------------------------- drawing */
static CGrafPtr sOldPort;
static GDHandle sOldDev;
static void QDBegin(void) { GetGWorld(&sOldPort, &sOldDev); SetGWorld((CGrafPtr)ComposeWorld(), NULL); }
static void QDEnd(void) { SetGWorld(sOldPort, sOldDev); }

static void SetRGB(unsigned short r, unsigned short g, unsigned short b)
{
    RGBColor c;
    c.red = r; c.green = g; c.blue = b;
    RGBForeColor(&c);
}

static void DrawCStr(const char *s)
{
    Str255 p;
    CToPStr(s, p);
    DrawString(p);
}

static short CStrWidth(const char *s)
{
    Str255 p;
    CToPStr(s, p);
    return StringWidth(p);
}

static void DrawCentered(const char *s, short y)
{
    MoveTo((WIN_W - CStrWidth(s)) / 2, y);
    DrawCStr(s);
}

static void GameLabel(char *buf)
{
    sprintf(buf, "%c%ld", kKindPrefix[gBoard.kind], gBoard.gameNumber);
}

static void DrawStatus(void)
{
    Rect r;
    char buf[80], num[24];
    long secs = gBoard.elapsed / 60;
    QDBegin();
    SetRect(&r, 0, BOARD_H, WIN_W, WIN_H);
    SetRGB(0x2222, 0x2222, 0x2222);
    PaintRect(&r);
    SetRGB(0x5555, 0x5555, 0x5555);
    MoveTo(0, BOARD_H); LineTo(WIN_W, BOARD_H);
    TextFont(kFontIDGeneva); TextSize(9); TextFace(0); TextMode(srcOr);
    SetRGB(0xFFFF, 0xFFFF, 0xFFFF);
    GameLabel(num);
    if (gBoard.kind == KIND_SOLITAIRE) sprintf(buf, "Game #%s   Draw %d", num, gBoard.drawCount);
    else if (gBoard.kind == KIND_SPIDER) sprintf(buf, "Game #%s   %d Suit%s", num, gBoard.spiderSuits, gBoard.spiderSuits > 1 ? "s" : "");
    else sprintf(buf, "Game #%s", num);
    MoveTo(6, BOARD_H + 12); DrawCStr(buf);
    sprintf(buf, "Moves: %ld", gBoard.moveCount);
    MoveTo(220, BOARD_H + 12); DrawCStr(buf);
    sprintf(buf, "Time: %ld:%02ld", secs / 60, secs % 60);
    MoveTo(310, BOARD_H + 12); DrawCStr(buf);
    buf[0] = 0;
    if (gBoard.finished) { SetRGB(0xFFFF, 0xFFFF, 0x0000); strcpy(buf, "You Win!"); }
    else if (sMovesStatus == MS_NONE) { SetRGB(0xFFFF, 0x6666, 0x6666); strcpy(buf, "No Moves Left"); }
    else if (sMovesStatus == MS_ONE_LEFT) { SetRGB(0xFFFF, 0xFFFF, 0x0000); strcpy(buf, "One Useful Move Left"); }
    if (buf[0]) { MoveTo(WIN_W - 6 - CStrWidth(buf), BOARD_H + 12); DrawCStr(buf); }
    QDEnd();
    sLastClock = secs;
}

static void PresentStatus(void)
{
    Rect r;
    if (sOverlay != OV_NONE) return;
    DrawStatus();
    SetRect(&r, 0, BOARD_H, WIN_W, WIN_H);
    Present(&r);
}

static void HintRects(Rect *run, Rect *target)
{
    short i;
    Rect c;
    SetRect(run, 0, 0, 0, 0);
    SetRect(target, 0, 0, 0, 0);
    if (!sHintActive) return;
    if (!sHintStock) {
        for (i = sHintIndex; i < gBoard.len[sHintPile]; i++) { CardRect(&gL, gBoard.cards[sHintPile][i], &c); RectUnion(run, &c); }
        InsetRect(run, -2, -2);
    }
    if (sHintStock) SlotRect(&gL, P_STOCK, target);
    else if (gBoard.len[sHintTarget]) CardRect(&gL, PileTop(&gBoard, sHintTarget), target);
    else SlotRect(&gL, sHintTarget, target);
    InsetRect(target, -2, -2);
}

static void ComposeOverlays(void)
{
    short i;
    if (sHintActive) {
        Rect run, target;
        HintRects(&run, &target);
        if (!sHintStock) ComposeFrame(&run, 3, COL_YELLOW);
        if (sHintBlinkOn) ComposeFrame(&target, 3, COL_YELLOW);
    }
    if (sFoundActive)
        for (i = 0; i < gBoard.nCards; i++)
            if (sFound[i]) {
                Rect c;
                short idx, p = FindCard(&gBoard, i, &idx);
                CardRect(&gL, i, &c);
                /* In a column, outline only the part of the card that shows. */
                if (IS_T(p) && idx < gBoard.len[p] - 1) {
                    short below = gBoard.cards[p][idx + 1];
                    if (gL.y[below] > c.top) c.bottom = gL.y[below] + 1;
                }
                if (p == P_STOCK || (p == P_WASTE && idx < gBoard.len[p] - 3)) continue;   /* hidden away */
                InsetRect(&c, -2, -2);
                ComposeFrame(&c, 3, COL_MAGENTA);
            }
}

static void LinesPanel(const char *title, const char **lines, short n, const char *footer)
{
    Rect r;
    short h = 46 + n * 16 + 24, w = 360, i, y;
    QDBegin();
    SetRect(&r, (WIN_W - w) / 2, (WIN_H - h) / 2, (WIN_W + w) / 2, (WIN_H + h) / 2);
    SetRGB(0x1111, 0x1111, 0x2222);
    PaintRoundRect(&r, 16, 16);
    SetRGB(0xFFFF, 0xFFFF, 0x0000);
    PenSize(2, 2);
    FrameRoundRect(&r, 16, 16);
    PenNormal();
    TextFont(kFontIDGeneva); TextSize(14); TextFace(bold); TextMode(srcOr);
    DrawCentered(title, r.top + 26);
    TextSize(10); TextFace(0);
    SetRGB(0xFFFF, 0xFFFF, 0xFFFF);
    y = r.top + 48;
    for (i = 0; i < n; i++, y += 16) DrawCentered(lines[i], y);
    SetRGB(0xAAAA, 0xAAAA, 0xAAAA);
    TextSize(9);
    DrawCentered(footer, r.bottom - 10);
    QDEnd();
}

static short StatLines(char lines[][64], int forWin)
{
    Stats *s = GetStats(gBoard.kind);
    long pct = s->played ? (s->won * 10000L + s->played / 2) / s->played : 0;
    short n = 0;
    char num[24];
    sprintf(lines[n++], "Total Won/Played: %ld/%ld", s->won, s->played);
    sprintf(lines[n++], "Win Percentage: %ld.%02ld%%", pct / 100, pct % 100);
    sprintf(lines[n++], "Today Won/Played: %ld/%ld", s->todayWon, s->todayPlayed);
    sprintf(lines[n++], "Current Win Streak: %ld", s->currentWinStreak);
    sprintf(lines[n++], "Best Win Streak: %ld", s->bestWinStreak);
    sprintf(lines[n++], "Worst Lose Streak: %ld", s->worstLoseStreak);
    sprintf(lines[n++], "Minutes Today: %ld", s->secondsToday / 60);
    sprintf(lines[n++], "Minutes Played: %ld", s->secondsPlayed / 60);
    sprintf(lines[n++], "Last Game Seconds: %ld", s->lastGameSeconds);
    sprintf(lines[n++], "Fastest Game Seconds: %ld", s->fastestGameSeconds);
    if (forWin) {
        sprintf(lines[n++], "Last Game Total Moves: %ld", gBoard.moveCount);
        sprintf(lines[n++], "This Game Hints Used: %ld", gBoard.hintsUsed);
    } else {
        sprintf(lines[n++], "Total Moves: %ld", s->totalMoves);
        sprintf(lines[n++], "Hints Used: %ld", s->hintsUsed);
    }
    GameLabel(num);
    sprintf(lines[n++], "Current Game #: %s", num);
    return n;
}

static void ComposeWinScreen(void)
{
    char lines[16][64];
    short n = StatLines(lines, 1), i, y;
    Rect tr;
    ComposeWinBackground();
    QDBegin();
    TextMode(srcOr);
    TextFont(kFontIDGeneva);
    TextSize(24); TextFace(bold);
    SetRGB(0xFFFF, 0xFFFF, 0x0000);
    DrawCentered("You Win!", 38);
    TextSize(14);
    SetRGB(0xFFFF, 0xFFFF, 0xFFFF);
    DrawCentered(kKindTitle[gBoard.kind], 62);
    TextSize(12); TextFace(0);
    y = 86;
    for (i = 0; i < n; i++, y += 16) DrawCentered(lines[i], y);
    /* A random fact, like the other versions. */
    {
        Str255 fact;
        Handle h = GetResource('STR#', 128);
        short count = 0;
        if (h) {   /* big-endian on disk; an Intel Mac may have flipped it to little-endian */
            const unsigned char *c = (const unsigned char *)*h;
            count = (short)((c[0] << 8) | c[1]);
            if (count <= 0 || count > 2000) count = (short)((c[1] << 8) | c[0]);
            if (count <= 0 || count > 2000) count = 0;
        }
        if (count > 0) {
            if (sFact < 0) { sSeed = sSeed * 1103515245UL + 12345UL; sFact = (short)(1 + (sSeed >> 8) % count); }
            GetIndString(fact, 128, sFact);
            SetRect(&tr, 40, y + 4, WIN_W - 40, WIN_H - 22);
            {
                RGBColor black = { 0, 0, 0 }, white = { 0xFFFF, 0xFFFF, 0xFFFF };
                Rect clear = tr;
                SetRGB(0x9999, 0xFFFF, 0xFFFF);
                RGBBackColor(&black);
                TextSize(10);
                TextMode(srcCopy);
                TETextBox((Ptr)(fact + 1), fact[0], &clear, teJustCenter);
                TextMode(srcOr);
                RGBBackColor(&white);
            }
        }
    }
    TextSize(9);
    SetRGB(0xAAAA, 0xAAAA, 0xAAAA);
    DrawCentered("Click to play a new game", WIN_H - 8);
    QDEnd();
}

static void ComposeAll(void)
{
    Rect all;
    SetRect(&all, 0, 0, WIN_W, WIN_H);
    if (sOverlay == OV_WIN) { ComposeWinScreen(); return; }
    ComposeFromBoard(&all);
    ComposeOverlays();
    DrawStatus();
    if (sOverlay == OV_NOMOVES) {
        char a[64], b[64];
        const char *lines[4];
        Stats *s = GetStats(gBoard.kind);
        long pct = s->played ? (s->won * 10000L + s->played / 2) / s->played : 0;
        sprintf(a, "Total Won/Played: %ld/%ld", s->won, s->played);
        sprintf(b, "Win Percentage: %ld.%02ld%%", pct / 100, pct % 100);
        lines[0] = kKindTitle[gBoard.kind]; lines[1] = "You Lose"; lines[2] = a; lines[3] = b;
        ComposeDim(&all);
        LinesPanel("No Moves Left", lines, 4, "Undo or Start a New Game - click to continue");
    } else if (sOverlay == OV_STATS) {
        char l[16][64];
        const char *lines[16];
        char title[64];
        short n = StatLines(l, 0), i;
        for (i = 0; i < n; i++) lines[i] = l[i];
        sprintf(title, "%s Statistics", kKindTitle[gBoard.kind]);
        ComposeDim(&all);
        LinesPanel(title, lines, n, "Click to close");
    }
}

void GameRedraw(void)
{
    ComputeLayout(&gBoard, &gL);
    RenderBoard(&gBoard, &gL, NULL);
    ComposeAll();
    PresentAll();
}

void GameUpdateWindow(void) { PresentAll(); }

/* Re-composes one area of the board (with outlines) and puts it on screen. */
static void RefreshArea(const Rect *r)
{
    Rect c = *r;
    InsetRect(&c, -1, -1);
    ComposeFromBoard(&c);
    ComposeOverlays();
    Present(&c);
}

/* Slides cards from their positions in `fromL` to where gL puts them (gBoard is already the new board).
   `area` is what changed underneath them. Leaves the board picture and the window up to date. */
static void AnimateCards(const Board *before, const Layout *fromL, const short *ids, short n, Rect *area, int fullFirst)
{
    short i, f, frames = 6;
    short fx[MAXCARDS], fy[MAXCARDS];
    Rect prev, cur, dirty, all;
    long start;
    int cleared = before->kind == KIND_SPIDER && FoundationCards(before) != FoundationCards(&gBoard);
    SetRect(&all, 0, 0, WIN_W, BOARD_H);
    if (!gSet.animate || n == 0 || sOverlay != OV_NONE) { GameRedraw(); return; }
    memset(sHidden, 0, sizeof sHidden);
    for (i = 0; i < n; i++) { sHidden[ids[i]] = 1; fx[i] = fromL->x[ids[i]]; fy[i] = fromL->y[ids[i]]; }
    RenderBoard(&gBoard, &gL, sHidden);
    if (fullFirst) *area = all;
    SetRect(&prev, 0, 0, 0, 0);
    for (i = 0; i < n; i++) { SetRect(&cur, fx[i], fy[i], fx[i] + gL.cw, fy[i] + gL.ch); RectUnion(&prev, &cur); }
    RectUnion(area, &prev);
    ComposeFromBoard(area);
    ComposeOverlays();
    for (i = 0; i < n; i++) ComposeCard(&gBoard, ids[i], fx[i], fy[i], area);
    Present(area);
    start = Now();
    for (f = 1; f <= frames; f++) {
        long t = (long)f * 256 / frames;
        short px[MAXCARDS], py[MAXCARDS];
        t = 256 - ((256 - t) * (256 - t) >> 8);          /* ease out */
        while (Now() < start + f) RunSoundTimers();
        SetRect(&cur, 0, 0, 0, 0);
        for (i = 0; i < n; i++) {
            short id = ids[i];
            Rect c;
            px[i] = f == frames ? gL.x[id] : (short)(fx[i] + (((long)(gL.x[id] - fx[i]) * t) >> 8));
            py[i] = f == frames ? gL.y[id] : (short)(fy[i] + (((long)(gL.y[id] - fy[i]) * t) >> 8));
            SetRect(&c, px[i], py[i], px[i] + gL.cw, py[i] + gL.ch);
            RectUnion(&cur, &c);
        }
        dirty = prev; RectUnion(&dirty, &cur);
        ComposeFromBoard(&dirty);
        ComposeOverlays();
        for (i = 0; i < n; i++) ComposeCard(&gBoard, ids[i], px[i], py[i], &dirty);
        Present(&dirty);
        prev = cur;
    }
    if (cleared) { GameRedraw(); return; }
    /* The cards are now on top of their piles: put them into the board picture. */
    RenderBoard(&gBoard, &gL, NULL);
    ComposeFromBoard(&prev);
    ComposeOverlays();
    Present(&prev);
}

static void AnimateMove(const Board *before, const Layout *beforeL, const GMove *m, int fullFirst)
{
    short ids[MAXCARDS], n = 0, i;
    Rect area, r;
    for (i = m->index; i < before->len[m->from]; i++) ids[n++] = before->cards[m->from][i];
    PileArea(before, beforeL, m->from, &area);
    PileArea(&gBoard, &gL, m->from, &r); RectUnion(&area, &r);
    PileArea(before, beforeL, m->to, &r); RectUnion(&area, &r);
    PileArea(&gBoard, &gL, m->to, &r); RectUnion(&area, &r);
    AnimateCards(before, beforeL, ids, n, &area, fullFirst);
}

/* ---------------------------------------------------------------- moves status, win */
static void UpdateMovesStatus(int playSound)
{
    short status = MS_NORMAL;
    if (!gBoard.finished && !IsWon(&gBoard)) {
        int n = UsefulMoveCount(&gBoard);
        status = n == 0 ? MS_NONE : n == 1 ? MS_ONE_LEFT : MS_NORMAL;
    }
    if (status == sMovesStatus) return;
    if (status == MS_NONE && playSound) {
        PlaySnd(SND_LOSE);
        sOverlay = OV_NOMOVES;
        ComposeAll();
        PresentAll();
    }
    sMovesStatus = status;
}

static void CheckWin(void)
{
    if (!IsWon(&gBoard) || gBoard.finished) return;
    FlushTime();
    gBoard.finished = 1;
    RecordWin(gBoard.kind, gBoard.gameNumber, gBoard.elapsed / 60, gBoard.moveCount, gBoard.hintsUsed);
    ClearUndo();
    PlaySnd(SND_WIN);
    sOverlay = OV_WIN;
    sFact = -1;
    ComposeAll();
    PresentAll();
    if (gSet.randomBg) {   /* hidden behind the win screen, like the other versions */
        short n;
        sSeed = sSeed * 1103515245UL + 12345UL;
        n = (short)((sSeed >> 8) % 4);
        if (n >= gSet.background) n++;
        gSet.background = n;
        GfxLoadBackground(n);
        RenderBoard(&gBoard, &gL, NULL);
    }
    SaveCurrent();
    MarkDirty();
}

/* ---------------------------------------------------------------- hints and highlights */
static int ClearHighlights(void)
{
    int had = sHintActive || sFoundActive;
    sHintActive = 0;
    sFoundActive = 0;
    return had;
}

static void ShowHighlights(void)
{
    Rect all;
    SetRect(&all, 0, 0, WIN_W, BOARD_H);
    ComposeFromBoard(&all);
    ComposeOverlays();
    Present(&all);
}

/* ---------------------------------------------------------------- automatic moves */
static void RunAutoMoves(void)
{
    GMove m;
    int first = gSet.autoMove && (NextAutoMove(&gBoard, &m) || WantsAutoFlip(&gBoard));
    sAutoFlips = 0;
    CancelTimers(T_AUTOSTEP);
    AddTimer(first ? 7 : 0, T_AUTOSTEP, 0);
}

static void AutoStep(void)
{
    GMove m;
    if (gSet.autoMove && NextAutoMove(&gBoard, &m)) {
        sBefore = gBoard;
        sOldL = gL;
        if (Apply(&gBoard, &m)) {
            int had = ClearHighlights();
            ComputeLayout(&gBoard, &gL);
            sAutoFlips = 0;
            PlaySnd(SND_FOUNDATION);
            AnimateMove(&sBefore, &sOldL, &m, had);
            PresentStatus();
            AddTimer(gSet.animate ? 1 : 7, T_AUTOSTEP, 0);
            return;
        }
    } else if (gSet.autoMove && WantsAutoFlip(&gBoard)) {
        /* AUTO-FINISH WITH DECK (Dec 2026): nothing can go up right now, so turn the next deck card over. */
        if (sAutoFlips < 2 * (gBoard.len[P_STOCK] + gBoard.len[P_WASTE]) + 2 && AutoFlip(&gBoard)) {
            sAutoFlips++;
            PlaySnd(SND_DRAW);
            ClearHighlights();
            GameRedraw();
            AddTimer(5, T_AUTOSTEP, 0);
            return;
        }
    }
    CheckWin();
    UpdateMovesStatus(1);
    PresentStatus();
    SaveCurrent();
    MarkDirty();
}

/* The board in gBoard is the result of a player action; `before` is what it replaced. */
static void Commit(const Board *before, const Layout *beforeL, short sound, const GMove *m, int slideStock)
{
    int had;
    CancelTimers(T_AUTOSTEP);
    had = ClearHighlights();
    if (sOverlay == OV_NOMOVES) { sOverlay = OV_NONE; had = 1; }
    PushUndo(before);
    sRedoCount = 0;
    FlushTime();
    if (!before->started && gBoard.started) RecordStart(gBoard.kind, gBoard.gameNumber);
    if (sound) PlaySnd(sound);
    ComputeLayout(&gBoard, &gL);
    if (m) AnimateMove(before, beforeL, m, had);
    else if (slideStock) {
        /* Deal from the deck: slide the newly turned cards from the deck. */
        short ids[MAXCARDS], n = 0, i;
        Rect area, r;
        if (gBoard.kind == KIND_SPIDER) {
            for (i = 0; i < gBoard.nTab; i++)
                if (gBoard.len[P_T0 + i] > before->len[P_T0 + i]) ids[n++] = PileTop(&gBoard, P_T0 + i);
            SetRect(&area, 0, 0, WIN_W, BOARD_H);
        } else {
            for (i = before->len[P_WASTE]; i < gBoard.len[P_WASTE]; i++) ids[n++] = gBoard.cards[P_WASTE][i];
            PileArea(before, beforeL, P_STOCK, &area);
            PileArea(before, beforeL, P_WASTE, &r); RectUnion(&area, &r);
            PileArea(&gBoard, &gL, P_WASTE, &r); RectUnion(&area, &r);
        }
        AnimateCards(before, beforeL, ids, n, &area, had);
    } else GameRedraw();
    PresentStatus();
    RunAutoMoves();
    SaveCurrent();
    MarkDirty();
}

/* ---------------------------------------------------------------- player actions */
static void DoTapStock(void)
{
    int r;
    sBefore = gBoard;
    sOldL = gL;
    r = TapStock(&gBoard);
    if (r == STOCK_BLOCKED) PlaySnd(SND_TICK);
    else if (r == STOCK_RECYCLED) Commit(&sBefore, &sOldL, SND_RECYCLE, NULL, 0);
    else if (r == STOCK_DEALT) Commit(&sBefore, &sOldL, SND_DRAW, NULL, 1);
}

static void DoClickCard(short pile, short index)
{
    GMove m;
    if (!gSet.tapToMove) return;
    if (!SmartMove(&gBoard, pile, index, &m)) return;
    sBefore = gBoard;
    sOldL = gL;
    Apply(&gBoard, &m);
    Commit(&sBefore, &sOldL, 0, &m, 0);
    MoveSounds(IS_F(m.to), 3);
}

static int HitTest(Point pt, short *pile, short *index)
{
    short t, i, p;
    Rect r;
    for (t = 0; t < gBoard.nTab; t++) {
        p = P_T0 + t;
        for (i = gBoard.len[p] - 1; i >= 0; i--) {
            CardRect(&gL, gBoard.cards[p][i], &r);
            if (PtInRect(pt, &r)) { *pile = p; *index = i; return 1; }
        }
    }
    if (gL.hasSlot[P_WASTE])
        for (i = gBoard.len[P_WASTE] - 1; i >= 0 && i >= gBoard.len[P_WASTE] - 3; i--) {
            CardRect(&gL, gBoard.cards[P_WASTE][i], &r);
            if (PtInRect(pt, &r)) { *pile = P_WASTE; *index = i; return 1; }
        }
    for (p = P_F0; p < NPILES; p++) {
        if (IS_T(p) || !gL.hasSlot[p]) continue;
        SlotRect(&gL, p, &r);
        if (PtInRect(pt, &r)) { *pile = p; *index = gBoard.len[p] - 1; return 1; }
    }
    if (gL.hasSlot[P_STOCK]) {
        SlotRect(&gL, P_STOCK, &r);
        r.left -= (StockStackCount(&gBoard) > 1 ? (StockStackCount(&gBoard) - 1) * 5 : 0);
        if (PtInRect(pt, &r)) { *pile = P_STOCK; *index = gBoard.len[P_STOCK] - 1; return 1; }
    }
    return 0;
}

/* Drop targets under the first dragged card, most overlap first. */
static short DropCandidates(const Rect *first, short source, short *out)
{
    short p, n = 0, i, j;
    long area[NPILES];
    for (p = P_F0; p < NPILES; p++) {
        Rect r, s;
        if (!gL.hasSlot[p] || p == source) continue;
        if (IS_F(p) && p - P_F0 >= gBoard.nFound) continue;
        if (gBoard.len[p]) CardRect(&gL, PileTop(&gBoard, p), &r); else SlotRect(&gL, p, &r);
        if (!SectRect(first, &r, &s)) continue;
        area[n] = (long)(s.right - s.left) * (s.bottom - s.top);
        out[n++] = p;
    }
    for (i = 1; i < n; i++)
        for (j = i; j > 0 && area[j] > area[j - 1]; j--) {
            long ta = area[j]; short tp = out[j];
            area[j] = area[j - 1]; out[j] = out[j - 1];
            area[j - 1] = ta; out[j - 1] = tp;
        }
    return n;
}

static void DismissOverlay(void)
{
    short was = sOverlay;
    sOverlay = OV_NONE;
    if (was == OV_WIN) {
        PlaySnd(SND_NEWGAME);
        CancelTimers(T_AUTOSTEP);
        ClearHighlights();
        Fresh(gBoard.kind, 0);
        ClearUndo();
        sResumeAt = Now();
        sMovesStatus = MS_NORMAL;
        UpdateMovesStatus(0);
        SaveCurrent();
        MarkDirty();
    }
    GameRedraw();
}

void GameMouseDown(Point pt, EventRecord *ev)
{
    short pile, index, ids[MAXCARDS], n = 0, i;
    Point start = pt, last = pt;
    int dragging = 0;
    Rect prev, first;
    (void)ev;
    if (sOverlay != OV_NONE) { DismissOverlay(); return; }
    if (pt.v >= BOARD_H) return;
    if (!HitTest(pt, &pile, &index)) return;
    if (pile == P_STOCK) { DoTapStock(); return; }
    if (index < 0 || gBoard.finished) return;
    if (!MovableRun(&gBoard, pile, index)) return;
    PlaySnd(SND_TICK);
    for (i = index; i < gBoard.len[pile]; i++) ids[n++] = gBoard.cards[pile][i];

    while (StillDown()) {
        Point p;
        GetMouse(&p);
        if (p.h == last.h && p.v == last.v) { RunSoundTimers(); continue; }
        last = p;
        if (!dragging) {
            if ((p.h - start.h) * (p.h - start.h) + (p.v - start.v) * (p.v - start.v) < 16) continue;
            dragging = 1;
            CancelTimers(T_AUTOSTEP);
            {
                int had = ClearHighlights();
                memset(sHidden, 0, sizeof sHidden);
                for (i = 0; i < n; i++) sHidden[ids[i]] = 1;
                RenderBoard(&gBoard, &gL, sHidden);
                SetRect(&prev, 0, 0, 0, 0);
                for (i = 0; i < n; i++) { Rect c; CardRect(&gL, ids[i], &c); RectUnion(&prev, &c); }
                if (had) SetRect(&prev, 0, 0, WIN_W, BOARD_H);   /* wipe the old outlines too */
            }
        }
        {
            short dx = p.h - start.h, dy = p.v - start.v;
            Rect cur = prev, dirty;
            SetRect(&cur, 0, 0, 0, 0);
            for (i = 0; i < n; i++) {
                Rect c;
                CardRect(&gL, ids[i], &c);
                OffsetRect(&c, dx, dy);
                RectUnion(&cur, &c);
            }
            dirty = prev; RectUnion(&dirty, &cur);
            ComposeFromBoard(&dirty);
            for (i = 0; i < n; i++) ComposeCard(&gBoard, ids[i], gL.x[ids[i]] + dx, gL.y[ids[i]] + dy, &dirty);
            Present(&dirty);
            prev = cur;
        }
    }
    if (!dragging) { DoClickCard(pile, index); return; }

    /* Dropped: try the piles under the first card, best overlap first. */
    {
        short dx = last.h - start.h, dy = last.v - start.v, cands[NPILES], nc, k;
        CardRect(&gL, ids[0], &first);
        OffsetRect(&first, dx, dy);
        nc = DropCandidates(&first, pile, cands);
        for (k = 0; k < nc; k++) {
            GMove m;
            m.from = (signed char)pile; m.index = index; m.to = (signed char)cands[k];
            if (!CanApply(&gBoard, &m)) continue;
            sBefore = gBoard;
            sOldL = gL;
            Apply(&gBoard, &m);
            {   /* a short snap from where the cards were dropped */
                Layout dropped = gL;
                for (i = 0; i < n; i++) { dropped.x[ids[i]] += dx; dropped.y[ids[i]] += dy; }
                Commit(&sBefore, &dropped, 0, &m, 0);
            }
            MoveSounds(IS_F(m.to), 0);
            return;
        }
        /* Nowhere to go: slide back. */
        {
            Layout from = gL;
            Rect area;
            for (i = 0; i < n; i++) { from.x[ids[i]] += dx; from.y[ids[i]] += dy; }
            area = prev;
            AnimateCards(&gBoard, &from, ids, n, &area, 0);
        }
    }
}

void GameKey(char c)
{
    (void)c;
    if (sOverlay != OV_NONE) DismissOverlay();
}

/* ---------------------------------------------------------------- commands */
static int NeedsConfirmation(void)
{
    return gBoard.started && !gBoard.finished && !IsWon(&gBoard) && sMovesStatus != MS_NONE;
}

static void AbandonIfNeeded(void)
{
    if (!gBoard.started || gBoard.finished) return;
    FlushTime();
    RecordLoss(gBoard.kind, gBoard.elapsed / 60, gBoard.moveCount, gBoard.hintsUsed);
}

static void StartGame(long number)
{
    AbandonIfNeeded();
    CancelTimers(T_AUTOSTEP);
    ClearHighlights();
    Fresh(gBoard.kind, number);
    sOverlay = OV_NONE;
    ClearUndo();
    sResumeAt = Now();
    PlaySnd(SND_NEWGAME);
    sMovesStatus = MS_NORMAL;
    UpdateMovesStatus(0);
    SaveCurrent();
    MarkDirty();
    GameRedraw();
}

void CmdNewGame(void)
{
    if (NeedsConfirmation() && !ConfirmAlert(129)) return;
    StartGame(0);
}

void CmdRestart(void)
{
    Board old;
    if (NeedsConfirmation() && !ConfirmAlert(130)) return;
    FlushTime();
    CancelTimers(T_AUTOSTEP);
    ClearHighlights();
    old = gBoard;
    Deal(&gBoard, old.kind, old.gameNumber, old.drawCount, old.spiderSuits);
    gBoard.started = old.started && !old.finished;
    gBoard.elapsed = old.finished ? 0 : old.elapsed;
    gBoard.hintsUsed = old.finished ? 0 : old.hintsUsed;
    sOverlay = OV_NONE;
    ClearUndo();
    PlaySnd(SND_NEWGAME);
    sMovesStatus = MS_NORMAL;
    UpdateMovesStatus(0);
    SaveCurrent();
    MarkDirty();
    GameRedraw();
}

void CmdPlayNumber(void)
{
    Str255 text;
    long n = 0;
    short i;
    int digits = 0;
    text[0] = 0;
    if (!AskText(131, text)) return;
    for (i = 1; i <= text[0]; i++)
        if (text[i] >= '0' && text[i] <= '9' && n < 100000000L) { n = n * 10 + (text[i] - '0'); digits = 1; }
    if (!digits || n < 1) { SysBeep(10); return; }
    if (NeedsConfirmation() && !ConfirmAlert(129)) return;
    StartGame(n);
}

void CmdSwitch(short kind)
{
    if (kind == gBoard.kind) return;
    FlushTime();
    SaveCurrent();
    gSet.lastKind = kind;
    CancelTimers(T_AUTOSTEP);
    ClearHighlights();
    if (!gHasSaved[kind] || !UnpackBoard(&gSaved[kind], &gBoard)) Fresh(kind, 0);
    ClearUndo();
    sOverlay = gBoard.finished ? OV_WIN : OV_NONE;
    sFact = -1;
    sResumeAt = Now();
    sMovesStatus = MS_NORMAL;
    UpdateMovesStatus(0);
    GfxUseKind(kind);
    {
        Str255 t;
        CToPStr(kKindTitle[kind], t);
        SetWTitle(gWin, t);
    }
    MarkDirty();
    GameRedraw();
}

static void CarryOver(Board *b, const Board *cur)
{
    b->elapsed = cur->elapsed;
    b->hintsUsed = cur->hintsUsed;
    b->started = cur->started;
}

void CmdUndo(void)
{
    Board cur;
    short idx;
    if (!sUndoCount) return;
    CancelTimers(T_AUTOSTEP);
    ClearHighlights();
    if (sOverlay == OV_NOMOVES) sOverlay = OV_NONE;
    FlushTime();
    cur = gBoard;
    if (sRedoCount < UNDO_MAX) PackBoard(&cur, &sRedo[sRedoCount++]);
    sUndoCount--;
    idx = (short)((sUndoStart + sUndoCount) % UNDO_MAX);
    if (!UnpackBoard(&sUndo[idx], &gBoard)) gBoard = cur;
    CarryOver(&gBoard, &cur);
    UpdateMovesStatus(0);
    SaveCurrent();
    MarkDirty();
    GameRedraw();
}

void CmdRedo(void)
{
    Board cur;
    if (!sRedoCount) return;
    CancelTimers(T_AUTOSTEP);
    ClearHighlights();
    FlushTime();
    cur = gBoard;
    sRedoCount--;
    if (!UnpackBoard(&sRedo[sRedoCount], &gBoard)) { gBoard = cur; return; }
    PushUndo(&cur);
    CarryOver(&gBoard, &cur);
    UpdateMovesStatus(1);
    SaveCurrent();
    MarkDirty();
    GameRedraw();
}

void CmdHint(void)
{
    GMove m;
    if (gBoard.finished || sOverlay != OV_NONE) return;
    ClearHighlights();
    gBoard.hintsUsed++;
    if (BestHint(&gBoard, &m)) {
        sHintStock = 0;
        sHintPile = m.from; sHintIndex = m.index; sHintTarget = m.to;
    } else if ((gBoard.kind == KIND_SOLITAIRE && (gBoard.len[P_STOCK] || gBoard.len[P_WASTE])) ||
               (gBoard.kind == KIND_SPIDER && gBoard.len[P_STOCK])) {
        sHintStock = 1;
    } else {
        ShowHighlights();
        return;
    }
    /* Like the original: the hint stays up until the next move, with its own sound. */
    sHintActive = 1;
    sHintBlinkOn = 1;
    sHintBlinkAt = Now() + 20;
    PlaySnd(SND_HINT);
    ShowHighlights();
}

void CmdFind(void)
{
    Str255 text;
    short rank = 0, suit = -1, i;
    char s[16];
    short n = 0;
    if (sOverlay != OV_NONE) return;
    text[0] = 0;
    if (!AskText(132, text)) return;
    for (i = 1; i <= text[0] && n < 15; i++) {
        char c = (char)text[i];
        if (c >= 'a' && c <= 'z') c = (char)(c - 32);
        if (c != ' ') s[n++] = c;
    }
    s[n] = 0;
    if (n >= 2) {
        char sc = s[n - 1];
        suit = sc == 'C' ? 0 : sc == 'D' ? 1 : sc == 'H' ? 2 : sc == 'S' ? 3 : -1;
        s[n - 1] = 0;
        if (!strcmp(s, "A")) rank = 1;
        else if (!strcmp(s, "J")) rank = 11;
        else if (!strcmp(s, "Q")) rank = 12;
        else if (!strcmp(s, "K")) rank = 13;
        else if (!strcmp(s, "T")) rank = 10;
        else { short k = 0, v = 0; while (s[k] >= '0' && s[k] <= '9') v = (short)(v * 10 + s[k++] - '0'); if (!s[k]) rank = v; }
    }
    if (suit < 0 || rank < 1 || rank > 13) { SysBeep(10); return; }
    ClearHighlights();
    memset(sFound, 0, sizeof sFound);
    for (i = 0; i < gBoard.nCards; i++) if (gBoard.rank[i] == rank && gBoard.suit[i] == suit) { sFound[i] = 1; sFoundActive = 1; }
    if (!sFoundActive) SysBeep(10);
    sFoundUntil = Now() + 150;
    ShowHighlights();
}

void CmdStats(void)
{
    sOverlay = OV_STATS;
    ComposeAll();
    PresentAll();
}

void CmdResetStats(void)
{
    if (!ConfirmAlert(132)) return;
    ResetStats(gBoard.kind);
    MarkDirty();
    if (sOverlay != OV_NONE) { ComposeAll(); PresentAll(); }
}

static void RedealIfUnstarted(void)
{
    if (gBoard.started || gBoard.finished) return;
    Deal(&gBoard, gBoard.kind, gBoard.gameNumber, gSet.drawCount, gSet.spiderSuits);
    ClearUndo();
    sMovesStatus = MS_NORMAL;
    UpdateMovesStatus(0);
    SaveCurrent();
    GameRedraw();
}

void CmdSetDraw(short n)
{
    gSet.drawCount = n;
    if (gBoard.kind == KIND_SOLITAIRE) RedealIfUnstarted();
    MarkDirty();
}

void CmdSetSpiderSuits(short n)
{
    gSet.spiderSuits = n;
    if (gBoard.kind == KIND_SPIDER) RedealIfUnstarted();
    MarkDirty();
}

void CmdSetCardBack(short n)
{
    gSet.cardBack = n;
    MarkDirty();
    GameRedraw();
}

void CmdSetBackground(short n)
{
    gSet.background = n;
    GfxLoadBackground(n);
    MarkDirty();
    GameRedraw();
}

void CmdToggleSimple(void)
{
    gSet.simpleCards = (unsigned char)!gSet.simpleCards;
    GfxUseKind(gBoard.kind);
    MarkDirty();
    GameRedraw();
}

void CmdToggle(unsigned char *flag)
{
    *flag = (unsigned char)!*flag;
    MarkDirty();
    if (flag == &gSet.autoMove && *flag) RunAutoMoves();
}

/* ---------------------------------------------------------------- backups */
void GameSyncSaved(void)
{
    FlushTime();
    SaveCurrent();
}

void GameReloadAfterRestore(void)
{
    Str255 t;
    CancelTimers(T_AUTOSTEP);
    ClearHighlights();
    if (!gHasSaved[gSet.lastKind] || !UnpackBoard(&gSaved[gSet.lastKind], &gBoard)) Fresh(gSet.lastKind, 0);
    ClearUndo();
    sOverlay = gBoard.finished ? OV_WIN : OV_NONE;
    sFact = -1;
    sResumeAt = Now();
    sMovesStatus = MS_NORMAL;
    UpdateMovesStatus(0);
    GfxLoadBackground(gSet.background);
    GfxUseKind(gBoard.kind);
    CToPStr(kKindTitle[gBoard.kind], t);
    SetWTitle(gWin, t);
    SaveCurrent();
    MarkDirty();
    GameRedraw();
}

/* ---------------------------------------------------------------- lifecycle */
void GameInit(void)
{
    unsigned long secs;
    GetDateTime(&secs);
    sSeed = secs ^ (unsigned long)TickCount();
    sUndo = (Snap *)NewPtr((long)UNDO_MAX * sizeof(Snap));
    sRedo = (Snap *)NewPtr((long)UNDO_MAX * sizeof(Snap));
    if (!sUndo || !sRedo) { sUndo = sRedo = NULL; }
    GfxLoadBackground(gSet.background);
    if (!gHasSaved[gSet.lastKind] || !UnpackBoard(&gSaved[gSet.lastKind], &gBoard)) Fresh(gSet.lastKind, 0);
    GfxUseKind(gBoard.kind);
    sOverlay = gBoard.finished ? OV_WIN : OV_NONE;
    sResumeAt = Now();
    sMovesStatus = MS_NORMAL;
    UpdateMovesStatus(0);
    {
        Str255 t;
        CToPStr(kKindTitle[gBoard.kind], t);
        SetWTitle(gWin, t);
    }
    ComputeLayout(&gBoard, &gL);
    RenderBoard(&gBoard, &gL, NULL);
    ComposeAll();
}

void GameIdle(void)
{
    long now = Now();
    short i;
    RunSoundTimers();
    for (i = 0; i < sNTimers; i++)
        if (sTimers[i].kind == T_AUTOSTEP && sTimers[i].when <= now) {
            CancelTimers(T_AUTOSTEP);
            AutoStep();
            break;
        }
    if (sHintActive && now >= sHintBlinkAt) {
        Rect run, target;
        sHintBlinkOn = !sHintBlinkOn;
        sHintBlinkAt = now + 20;
        HintRects(&run, &target);
        RefreshArea(&target);
    }
    if (sFoundActive && now >= sFoundUntil) {
        sFoundActive = 0;
        ShowHighlights();
    }
    if (!sPaused && sOverlay == OV_NONE && gBoard.started && !gBoard.finished) {
        FlushTime();
        if (gBoard.elapsed / 60 != sLastClock) PresentStatus();
    }
    if (sSaveAt && now >= sSaveAt) {
        sSaveAt = 0;
        SaveCurrent();
        SavePrefs();
    }
}

long GameSleepTicks(void)
{
    long now = Now(), best = 30;
    short i;
    for (i = 0; i < sNTimers; i++) {
        long d = sTimers[i].when - now;
        if (d < best) best = d;
    }
    if (sHintActive && sHintBlinkAt - now < best) best = sHintBlinkAt - now;
    if (sFoundActive && sFoundUntil - now < best) best = sFoundUntil - now;
    return best < 0 ? 0 : best;
}

void GamePause(void)
{
    FlushTime();
    sPaused = 1;
    SaveCurrent();
    SavePrefs();
    sSaveAt = 0;
}

void GameResume(void)
{
    sPaused = 0;
    sResumeAt = Now();
}

void GameQuit(void)
{
    FlushTime();
    SaveCurrent();
    SavePrefs();
}
