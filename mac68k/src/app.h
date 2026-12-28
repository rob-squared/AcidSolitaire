/* AcidSolitaire for 68k Macintosh (System 7.5 - Mac OS 8.1): shared declarations. */
#ifndef ACID_APP_H
#define ACID_APP_H

#include <Quickdraw.h>

#include <Windows.h>
#include <Events.h>
#include "engine.h"



#define STATUS_H  16
#define WIN_H     (BOARD_H + STATUS_H)

/* ---------------------------------------------------------------- settings, stats (prefs.c) */
typedef struct {
    short lastKind, drawCount, spiderSuits;
    short cardBack;       /* 0 Blue, 1 Saturn, 2 Starfield, 3 Crab, 4 Pickle */
    short background;     /* 0 Galaxy, 1 Ocean, 2 Beach, 3 Felt, 4 Marbles */
    unsigned char autoMove, tapToMove, animate, sound, randomBg, simpleCards;
} Settings;

typedef struct {
    long played, won, currentWinStreak, bestWinStreak, currentLoseStreak, worstLoseStreak;
    long secondsPlayed, lastGameSeconds, fastestGameSeconds, totalMoves, hintsUsed;
    long todayPlayed, todayWon, secondsToday, todayStamp;
} Stats;

extern Settings gSet;
extern Stats gStats[KIND_COUNT];
extern Snap gSaved[KIND_COUNT];
#define MAX_UNFINISHED 200
extern long gUnfinished[KIND_COUNT][MAX_UNFINISHED];   /* started, unwon game numbers (newest first) */
extern short gUnfinishedCount[KIND_COUNT];
extern unsigned char gHasSaved[KIND_COUNT];

void LoadPrefs(void);
void SavePrefs(void);
Stats *GetStats(short kind);        /* rolls the "today" figures over at midnight */
void RecordStart(short kind, long number);
void RecordWin(short kind, long number, long seconds, long moves, long hints);
void RecordLoss(short kind, long seconds, long moves, long hints);
void ResetStats(short kind);

/* ---------------------------------------------------------------- layout + drawing (gfx.c) */
#include "layout.h"

int  GfxInit(void);                      /* 0 = not enough memory */
void GfxUseKind(short kind);             /* loads the card size for that game */
void GfxLoadBackground(short index);
void RenderBoard(const Board *b, const Layout *L, const unsigned char *hidden);
void ComposeFromBoard(const Rect *r);    /* board picture -> composing buffer */
void ComposeCard(const Board *b, short id, short x, short y, const Rect *clip);
void ComposeFrame(const Rect *r, short thickness, unsigned char colour);
void ComposeWinBackground(void);
void ComposeDim(const Rect *r);
void Present(const Rect *r);             /* composing buffer -> window */
void PresentAll(void);
GWorldPtr ComposeWorld(void);

enum { COL_WHITE = 0, COL_YELLOW = 5, COL_MAGENTA = 30, COL_CYAN = 180, COL_BLACK = 255,
       COL_GREY22 = 253, COL_GREY44 = 251, COL_GREY55 = 250, COL_GREY88 = 249 };

/* ---------------------------------------------------------------- sound (sound.c) */
enum { SND_TICK = 128, SND_DRAW, SND_LAND, SND_FOUNDATION, SND_HINT, SND_RECYCLE, SND_NEWGAME, SND_WIN, SND_LOSE };
void SoundInit(void);
void PlaySnd(short id);
void SoundQuit(void);

/* ---------------------------------------------------------------- game controller (game.c) */
extern WindowPtr gWin;
extern Board gBoard;
extern Layout gL;

void GameInit(void);
void GameIdle(void);                     /* timers, auto-moves, the clock */
long GameSleepTicks(void);
void GameRedraw(void);                   /* full render + present */
void GameUpdateWindow(void);             /* update event: present only */
void GameMouseDown(Point where, EventRecord *ev);   /* local coordinates */
void GameKey(char c);
void GamePause(void);
void GameResume(void);
void GameQuit(void);

void CmdNewGame(void);
void CmdRestart(void);
void CmdPlayNumber(void);
void CmdSwitch(short kind);
void CmdUndo(void);
void CmdRedo(void);
void CmdHint(void);
void CmdFind(void);
void CmdStats(void);
void CmdResetStats(void);
void CmdSetDraw(short n);
void CmdSetSpiderSuits(short n);
void CmdSetCardBack(short n);
void CmdSetBackground(short n);
void CmdToggleSimple(void);
void CmdExportBackup(void);
void CmdImportBackup(void);
void GameSyncSaved(void);           /* the game in progress -> gSaved */
void GameReloadAfterRestore(void);
void GameRefreshWindow(void);       /* put the game back on screen after a dialog */
void CmdToggle(unsigned char *flag);
int  GameCanUndo(void);
int  GameCanRedo(void);

/* ---------------------------------------------------------------- misc (main.c, help.c) */
void UpdateMenus(void);
int  ConfirmAlert(short alertID);        /* 1 = OK */
int  AskText(short dialogID, Str255 text); /* 1 = OK */
void ShowAbout(void);
void HelpOpen(void);
int  HelpIsWindow(WindowPtr w);
void HelpClick(Point where, EventRecord *ev);
void HelpUpdate(void);
void HelpActivate(int active);
void HelpClose(void);
void HelpKey(char c);

void CToPStr(const char *c, Str255 p);
long Now(void);   /* TickCount() */

#endif
