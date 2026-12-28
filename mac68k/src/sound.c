/* Sound effects: the same recordings as the other versions, as 'snd ' resources (22 kHz, 8-bit),
   played asynchronously on three rotating Sound Manager channels so they can overlap. */
#include <Sound.h>
#include <Resources.h>
#include <Memory.h>
#include "app.h"

#define NCHAN 3
#define NSND (SND_LOSE - SND_TICK + 1)
static SndChannelPtr sChan[NCHAN];
static Handle sSnd[NSND];
static short sNext;

void SoundInit(void)
{
    short i;
    for (i = 0; i < NSND; i++) {
        sSnd[i] = GetResource('snd ', SND_TICK + i);
        if (sSnd[i]) { HNoPurge(sSnd[i]); HLock(sSnd[i]); }
    }
    for (i = 0; i < NCHAN; i++) {
        sChan[i] = NULL;
        if (SndNewChannel(&sChan[i], sampledSynth, 0x80, NULL) != noErr) sChan[i] = NULL;
    }
}

void PlaySnd(short id)
{
    SndChannelPtr ch;
    SndCommand cmd;
    short i = id - SND_TICK;
    if (!gSet.sound || i < 0 || i >= NSND || !sSnd[i]) return;
    ch = sChan[sNext];
    sNext = (short)((sNext + 1) % NCHAN);
    if (!ch) { SndPlay(NULL, sSnd[i], false); return; }
    cmd.param1 = 0; cmd.param2 = 0;
    cmd.cmd = quietCmd; SndDoImmediate(ch, &cmd);
    cmd.cmd = flushCmd; SndDoImmediate(ch, &cmd);
    SndPlay(ch, sSnd[i], true);
}

void SoundQuit(void)
{
    short i;
    for (i = 0; i < NCHAN; i++) if (sChan[i]) { SndDisposeChannel(sChan[i], true); sChan[i] = NULL; }
}
