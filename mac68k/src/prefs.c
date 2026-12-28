/* Settings, statistics and the game in progress for each game, kept in
   "AcidSolitaire Prefs" in the System Folder's Preferences folder. Same stats as the other versions. */
#include <string.h>
#include <Files.h>

#include <OSUtils.h>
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

#define PREFS_MAGIC 0x41435331L   /* 'ACS1' */
#define PREFS_VERSION 1

typedef struct {
    long magic;
    short version, size;
    Settings set;
    Stats stats[KIND_COUNT];
    unsigned char hasSaved[KIND_COUNT], pad;
    Snap saved[KIND_COUNT];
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
}

static int PrefsSpec(FSSpec *spec)
{
    short vRef;
    long dirID;
    OSErr err;
    if (FindFolder(kOnSystemDisk, kPreferencesFolderType, kCreateFolder, &vRef, &dirID) != noErr) return 0;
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
    if (FSRead(ref, &count, &f) == noErr || count == sizeof f) {
        if (count == sizeof f && f.magic == PREFS_MAGIC && f.version == PREFS_VERSION && f.size == (short)sizeof f) {
            short k;
            gSet = f.set;
            memcpy(gStats, f.stats, sizeof gStats);
            for (k = 0; k < KIND_COUNT; k++) { gHasSaved[k] = f.hasSaved[k]; gSaved[k] = f.saved[k]; }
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
    f.magic = PREFS_MAGIC; f.version = PREFS_VERSION; f.size = (short)sizeof f;
    f.set = gSet;
    memcpy(f.stats, gStats, sizeof gStats);
    for (k = 0; k < KIND_COUNT; k++) { f.hasSaved[k] = gHasSaved[k]; f.saved[k] = gSaved[k]; }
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

void RecordStart(short kind)
{
    Stats *s = GetStats(kind);
    s->played++; s->todayPlayed++;
}

void RecordWin(short kind, long seconds, long moves, long hints)
{
    Stats *s = GetStats(kind);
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
