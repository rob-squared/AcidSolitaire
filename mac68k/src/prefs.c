/* Settings, statistics and the game in progress for each game, kept in
   "AcidSolitaire Prefs" in the System Folder's Preferences folder. Same stats as the other versions. */
#include <string.h>

#include "app.h"

#ifndef kOnSystemDisk
#define kOnSystemDisk ((short)0x8000)
#endif
#ifndef kCreateFolder
#define kCreateFolder true
#endif

Settings gSet;
Stats gStats[KIND_COUNT];
Snap gSaved[KIND_COUNT];
unsigned char gHasSaved[KIND_COUNT];
long gUnfinished[KIND_COUNT][MAX_UNFINISHED];
short gUnfinishedCount[KIND_COUNT];

#define PREFS_MAGIC 0x41435331L   /* 'ACS1' */
#define PREFS_VERSION 2

typedef struct {
    long magic;
    short version, size;
    Settings set;
    Stats stats[KIND_COUNT];
    unsigned char hasSaved[KIND_COUNT], pad;
    Snap saved[KIND_COUNT];
} PrefsV1;

/* Version 2 adds the unfinished game lists (kept for backups) after the version 1 data. */
typedef struct {
    PrefsV1 v1;
    short unfinishedCount[KIND_COUNT], pad2;
    long unfinished[KIND_COUNT][MAX_UNFINISHED];
} PrefsFile;

static void Defaults(void)
{
    memset(&gSet, 0, sizeof gSet);
    gSet.lastKind = KIND_SOLITAIRE;
    gSet.drawCount = 1;
    gSet.spiderSuits = 1;
    gSet.autoMove = 1;
    gSet.tapToMove = 1;
    gSet.animate = 1;
    gSet.sound = 1;
    gSet.randomBg = 1;
    memset(gStats, 0, sizeof gStats);
    memset(gHasSaved, 0, sizeof gHasSaved);
    memset(gUnfinishedCount, 0, sizeof gUnfinishedCount);
}

static int PrefsSpec(FSSpec *spec)
{
    short vRef;
    long dirID;
    OSErr err;
#if defined(__MACH__)
    /* Mac OS X: the user's own ~/Library/Preferences */
    if (FindFolder(kUserDomain, kPreferencesFolderType, kCreateFolder, &vRef, &dirID) != noErr) return 0;
#else
    if (FindFolder(kOnSystemDisk, kPreferencesFolderType, kCreateFolder, &vRef, &dirID) != noErr) return 0;
#endif
    err = FSMakeFSSpec(vRef, dirID, (ConstStr255Param)"\pAcidSolitaire Prefs", spec);
    return err == noErr || err == fnfErr;
}

void LoadPrefs(void)
{
    FSSpec spec;
    short ref;
    static PrefsFile f;
    long count = sizeof f;
    Defaults();
    if (!PrefsSpec(&spec) || FSpOpenDF(&spec, fsRdPerm, &ref) != noErr) return;
    memset(&f, 0, sizeof f);
    FSRead(ref, &count, &f);
    {
        int v1 = count >= (long)sizeof(PrefsV1) && f.v1.version == 1 && f.v1.size == (short)sizeof(PrefsV1);
        int v2 = count == (long)sizeof f && f.v1.version == PREFS_VERSION && f.v1.size == (short)sizeof f;
        if (f.v1.magic == PREFS_MAGIC && (v1 || v2)) {
            short k;
            gSet = f.v1.set;
            memcpy(gStats, f.v1.stats, sizeof gStats);
            for (k = 0; k < KIND_COUNT; k++) { gHasSaved[k] = f.v1.hasSaved[k]; gSaved[k] = f.v1.saved[k]; }
            if (v2)
                for (k = 0; k < KIND_COUNT; k++) {
                    gUnfinishedCount[k] = f.unfinishedCount[k];
                    if (gUnfinishedCount[k] < 0 || gUnfinishedCount[k] > MAX_UNFINISHED) gUnfinishedCount[k] = 0;
                    memcpy(gUnfinished[k], f.unfinished[k], sizeof gUnfinished[k]);
                }
            if (gSet.lastKind < 0 || gSet.lastKind >= KIND_COUNT) gSet.lastKind = 0;
            if (gSet.drawCount != 3) gSet.drawCount = 1;
            if (gSet.spiderSuits != 2 && gSet.spiderSuits != 4) gSet.spiderSuits = 1;
            if (gSet.cardBack < 0 || gSet.cardBack > 4) gSet.cardBack = 0;
            if (gSet.background < 0 || gSet.background > 4) gSet.background = 0;
        }
    }
    FSClose(ref);
}

void SavePrefs(void)
{
    FSSpec spec;
    short ref;
    static PrefsFile f;
    long count = sizeof f;
    short k;
    memset(&f, 0, sizeof f);
    f.v1.magic = PREFS_MAGIC; f.v1.version = PREFS_VERSION; f.v1.size = (short)sizeof f;
    f.v1.set = gSet;
    memcpy(f.v1.stats, gStats, sizeof gStats);
    for (k = 0; k < KIND_COUNT; k++) {
        f.v1.hasSaved[k] = gHasSaved[k]; f.v1.saved[k] = gSaved[k];
        f.unfinishedCount[k] = gUnfinishedCount[k];
        memcpy(f.unfinished[k], gUnfinished[k], sizeof gUnfinished[k]);
    }
    if (!PrefsSpec(&spec)) return;
    FSpCreate(&spec, 'ACDS', 'pref', smSystemScript);
    if (FSpOpenDF(&spec, fsRdWrPerm, &ref) != noErr) return;
    SetEOF(ref, 0);
    FSWrite(ref, &count, &f);
    FSClose(ref);
}

/* ---------------------------------------------------------------- stats */
static long TodayStamp(void)
{
    unsigned long secs;
    DateTimeRec d;
    GetDateTime(&secs);
    SecondsToDate(secs, &d);
    return (long)d.year * 10000L + d.month * 100L + d.day;
}

Stats *GetStats(short kind)
{
    Stats *s = &gStats[kind];
    long today = TodayStamp();
    if (s->todayStamp != today) { s->todayStamp = today; s->todayPlayed = 0; s->todayWon = 0; s->secondsToday = 0; }
    return s;
}

static void RemoveUnfinished(short kind, long number)
{
    short i, j = 0;
    for (i = 0; i < gUnfinishedCount[kind]; i++)
        if (gUnfinished[kind][i] != number) gUnfinished[kind][j++] = gUnfinished[kind][i];
    gUnfinishedCount[kind] = j;
}

void RecordStart(short kind, long number)
{
    Stats *s = GetStats(kind);
    s->played++; s->todayPlayed++;
    /* newest first, at most 200, like the other versions */
    RemoveUnfinished(kind, number);
    if (gUnfinishedCount[kind] == MAX_UNFINISHED) gUnfinishedCount[kind]--;
    memmove(&gUnfinished[kind][1], &gUnfinished[kind][0], gUnfinishedCount[kind] * sizeof(long));
    gUnfinished[kind][0] = number;
    gUnfinishedCount[kind]++;
}

void RecordWin(short kind, long number, long seconds, long moves, long hints)
{
    Stats *s = GetStats(kind);
    RemoveUnfinished(kind, number);
    s->won++; s->todayWon++; s->currentWinStreak++;
    if (s->currentWinStreak > s->bestWinStreak) s->bestWinStreak = s->currentWinStreak;
    s->currentLoseStreak = 0;
    s->secondsPlayed += seconds; s->secondsToday += seconds; s->lastGameSeconds = seconds;
    if (!s->fastestGameSeconds || seconds < s->fastestGameSeconds) s->fastestGameSeconds = seconds;
    s->totalMoves += moves; s->hintsUsed += hints;
}

void RecordLoss(short kind, long seconds, long moves, long hints)
{
    Stats *s = GetStats(kind);
    s->currentWinStreak = 0; s->currentLoseStreak++;
    if (s->currentLoseStreak > s->worstLoseStreak) s->worstLoseStreak = s->currentLoseStreak;
    s->secondsPlayed += seconds; s->secondsToday += seconds; s->lastGameSeconds = seconds;
    s->totalMoves += moves; s->hintsUsed += hints;
}

void ResetStats(short kind)
{
    memset(&gStats[kind], 0, sizeof(Stats));
}
