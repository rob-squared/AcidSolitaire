/* XML backup and restore, in the same format as the iPhone, Android, Windows, Linux and web versions
   (see web/js/backup.js): settings, stats, unfinished game lists, and the games in progress as base64 JSON.
   A small purpose-built XML reader and JSON reader/writer; no libraries needed. */
#include <stdio.h>
#include <string.h>
#include "app.h"

static const char *kKindKey[KIND_COUNT] = { "solitaire", "freecell", "spider" };
static const char *kStatField[15] = {
    "played", "won", "currentWinStreak", "bestWinStreak", "currentLoseStreak", "worstLoseStreak",
    "secondsPlayed", "lastGameSeconds", "fastestGameSeconds", "totalMoves", "hintsUsed",
    "todayPlayed", "todayWon", "secondsToday", "todayStamp" };   /* same order as Stats */
static const char *kBackKey[5] = { "blue", "saturn", "starfield", "crab", "pickle" };
static const char *kBgKey[5] = { "bg_galaxy", "bg_ocean", "bg_beach", "bg_felt", "bg_marbles" };

/* ---------------------------------------------------------------- growable text buffer */
typedef struct { char *p; long len, cap; int failed; } Buf;

static void BufInit(Buf *b, long cap) { b->p = (char *)NewPtr(cap); b->cap = b->p ? cap : 0; b->len = 0; b->failed = !b->p; }
static void BufFree(Buf *b) { if (b->p) DisposePtr((Ptr)b->p); b->p = NULL; }
static void BufAdd(Buf *b, const char *s, long n)
{
    if (b->failed) return;
    if (b->len + n + 1 > b->cap) {
        long cap = (b->len + n + 1) * 2;
        char *q = (char *)NewPtr(cap);
        if (!q) { b->failed = 1; return; }
        memcpy(q, b->p, b->len);
        DisposePtr((Ptr)b->p);
        b->p = q; b->cap = cap;
    }
    memcpy(b->p + b->len, s, n);
    b->len += n;
    b->p[b->len] = 0;
}
static void BufStr(Buf *b, const char *s) { BufAdd(b, s, (long)strlen(s)); }
static void BufNum(Buf *b, long n) { char t[16]; sprintf(t, "%ld", n); BufStr(b, t); }

/* ---------------------------------------------------------------- base64 */
static const char kB64[] = "ABCDEFGHIJKLMNOPQRSTUVWXYZabcdefghijklmnopqrstuvwxyz0123456789+/";

static void Base64Encode(Buf *out, const char *s, long n)
{
    long i;
    char q[4];
    for (i = 0; i < n; i += 3) {
        unsigned long v = (unsigned long)(unsigned char)s[i] << 16;
        if (i + 1 < n) v |= (unsigned long)(unsigned char)s[i + 1] << 8;
        if (i + 2 < n) v |= (unsigned char)s[i + 2];
        q[0] = kB64[(v >> 18) & 63]; q[1] = kB64[(v >> 12) & 63];
        q[2] = i + 1 < n ? kB64[(v >> 6) & 63] : '=';
        q[3] = i + 2 < n ? kB64[v & 63] : '=';
        BufAdd(out, q, 4);
    }
}

/* Decodes in place-independent fashion; skips whitespace. Returns the decoded length. */
static long Base64Decode(const char *s, long n, char *out)
{
    unsigned long v = 0;
    int bits = 0;
    long len = 0, i;
    for (i = 0; i < n; i++) {
        char c = s[i];
        int d;
        if (c >= 'A' && c <= 'Z') d = c - 'A';
        else if (c >= 'a' && c <= 'z') d = c - 'a' + 26;
        else if (c >= '0' && c <= '9') d = c - '0' + 52;
        else if (c == '+' || c == '-') d = 62;
        else if (c == '/' || c == '_') d = 63;
        else continue;
        v = (v << 6) | (unsigned long)d;
        bits += 6;
        if (bits >= 8) { bits -= 8; out[len++] = (char)((v >> bits) & 0xFF); }
    }
    return len;
}

/* ---------------------------------------------------------------- JSON (just what a saved board needs) */
enum { J_NULL, J_TRUE, J_FALSE, J_NUM, J_STR, J_ARR, J_OBJ };
typedef struct {
    char type;
    short first, next;          /* children / next sibling (-1 = none) */
    const char *key; short keyLen;
    const char *str; short strLen;
    long ival, milli;           /* number = ival + milli/1000 */
} JNode;

typedef struct { JNode *n; short count, max; const char *p, *end; int bad; } JParser;

static void JSkip(JParser *j) { while (j->p < j->end && (*j->p == ' ' || *j->p == '\t' || *j->p == '\r' || *j->p == '\n')) j->p++; }

static short JNew(JParser *j, char type)
{
    JNode *x;
    if (j->count >= j->max) { j->bad = 1; return -1; }
    x = &j->n[j->count];
    memset(x, 0, sizeof *x);
    x->type = type; x->first = x->next = -1;
    return j->count++;
}

static int JString(JParser *j, const char **s, short *len)
{
    const char *start;
    if (j->p >= j->end || *j->p != '"') return 0;
    start = ++j->p;
    while (j->p < j->end && *j->p != '"') { if (*j->p == '\\') j->p++; j->p++; }
    if (j->p >= j->end) return 0;
    *s = start; *len = (short)(j->p - start);
    j->p++;
    return 1;
}

static short JValue(JParser *j, int depth);

static short JContainer(JParser *j, int depth, int isObj)
{
    short me = JNew(j, isObj ? J_OBJ : J_ARR), last = -1;
    if (me < 0) return -1;
    j->p++;
    JSkip(j);
    if (j->p < j->end && *j->p == (isObj ? '}' : ']')) { j->p++; return me; }
    while (!j->bad) {
        const char *k = NULL;
        short kl = 0, child;
        JSkip(j);
        if (isObj) {
            if (!JString(j, &k, &kl)) { j->bad = 1; break; }
            JSkip(j);
            if (j->p >= j->end || *j->p != ':') { j->bad = 1; break; }
            j->p++;
        }
        child = JValue(j, depth + 1);
        if (child < 0) { j->bad = 1; break; }
        j->n[child].key = k; j->n[child].keyLen = kl;
        if (last < 0) j->n[me].first = child; else j->n[last].next = child;
        last = child;
        JSkip(j);
        if (j->p < j->end && *j->p == ',') { j->p++; continue; }
        if (j->p < j->end && *j->p == (isObj ? '}' : ']')) { j->p++; break; }
        j->bad = 1;
    }
    return me;
}

static short JValue(JParser *j, int depth)
{
    short me;
    JSkip(j);
    if (j->p >= j->end || depth > 16) { j->bad = 1; return -1; }
    switch (*j->p) {
    case '{': return JContainer(j, depth, 1);
    case '[': return JContainer(j, depth, 0);
    case '"':
        me = JNew(j, J_STR);
        if (me >= 0 && !JString(j, &j->n[me].str, &j->n[me].strLen)) j->bad = 1;
        return me;
    case 't': if (j->end - j->p >= 4 && !memcmp(j->p, "true", 4)) { j->p += 4; return JNew(j, J_TRUE); } break;
    case 'f': if (j->end - j->p >= 5 && !memcmp(j->p, "false", 5)) { j->p += 5; return JNew(j, J_FALSE); } break;
    case 'n': if (j->end - j->p >= 4 && !memcmp(j->p, "null", 4)) { j->p += 4; return JNew(j, J_NULL); } break;
    default:
        if (*j->p == '-' || (*j->p >= '0' && *j->p <= '9')) {
            int neg = 0;
            long iv = 0, mil = 0, scale = 100;
            if (*j->p == '-') { neg = 1; j->p++; }
            while (j->p < j->end && *j->p >= '0' && *j->p <= '9') { if (iv < 100000000L) iv = iv * 10 + (*j->p - '0'); j->p++; }
            if (j->p < j->end && *j->p == '.') {
                j->p++;
                while (j->p < j->end && *j->p >= '0' && *j->p <= '9') { mil += (*j->p - '0') * scale; scale /= 10; j->p++; }
            }
            if (j->p < j->end && (*j->p == 'e' || *j->p == 'E')) {   /* rare; keep the integer part only */
                j->p++;
                if (j->p < j->end && (*j->p == '+' || *j->p == '-')) j->p++;
                while (j->p < j->end && *j->p >= '0' && *j->p <= '9') j->p++;
            }
            me = JNew(j, J_NUM);
            if (me >= 0) { j->n[me].ival = neg ? -iv : iv; j->n[me].milli = neg ? -mil : mil; }
            return me;
        }
    }
    j->bad = 1;
    return -1;
}

static short JGet(const JParser *j, short obj, const char *key)
{
    short c;
    short kl = (short)strlen(key);
    if (obj < 0 || j->n[obj].type != J_OBJ) return -1;
    for (c = j->n[obj].first; c >= 0; c = j->n[c].next)
        if (j->n[c].keyLen == kl && !memcmp(j->n[c].key, key, kl)) return c;
    return -1;
}

static long JInt(const JParser *j, short node, long fallback)
{
    return node >= 0 && j->n[node].type == J_NUM ? j->n[node].ival : fallback;
}

static int JBool(const JParser *j, short node) { return node >= 0 && j->n[node].type == J_TRUE; }

/* ---------------------------------------------------------------- boards <-> JSON */
static void CardJson(Buf *b, const Board *bd, short id)
{
    BufStr(b, "{\"id\":"); BufNum(b, id);
    BufStr(b, ",\"suit\":"); BufNum(b, bd->suit[id]);
    BufStr(b, ",\"rank\":"); BufNum(b, bd->rank[id]);
    BufStr(b, bd->up[id] ? ",\"faceUp\":true}" : ",\"faceUp\":false}");
}

static void PileJson(Buf *b, const Board *bd, short p)
{
    short i;
    BufStr(b, "[");
    for (i = 0; i < bd->len[p]; i++) { if (i) BufStr(b, ","); CardJson(b, bd, bd->cards[p][i]); }
    BufStr(b, "]");
}

static void BoardJson(Buf *b, const Board *bd)
{
    short i, first = 1;
    char t[32];
    BufStr(b, "{\"kind\":\""); BufStr(b, kKindKey[bd->kind]);
    BufStr(b, "\",\"gameNumber\":"); BufNum(b, bd->gameNumber);
    BufStr(b, ",\"drawCount\":"); BufNum(b, bd->drawCount);
    BufStr(b, ",\"spiderSuits\":"); BufNum(b, bd->spiderSuits);
    BufStr(b, ",\"stock\":"); PileJson(b, bd, P_STOCK);
    BufStr(b, ",\"waste\":"); PileJson(b, bd, P_WASTE);
    BufStr(b, ",\"foundations\":[");
    for (i = 0; i < bd->nFound; i++) { if (i) BufStr(b, ","); PileJson(b, bd, P_F0 + i); }
    BufStr(b, "],\"tableau\":[");
    for (i = 0; i < bd->nTab; i++) { if (i) BufStr(b, ","); PileJson(b, bd, P_T0 + i); }
    BufStr(b, "],\"cells\":[");
    for (i = 0; i < bd->nCells; i++) {
        if (i) BufStr(b, ",");
        if (bd->len[P_C0 + i]) CardJson(b, bd, bd->cards[P_C0 + i][0]); else BufStr(b, "null");
    }
    BufStr(b, "],\"moveCount\":"); BufNum(b, bd->moveCount);
    BufStr(b, ",\"hintsUsed\":"); BufNum(b, bd->hintsUsed);
    sprintf(t, ",\"elapsed\":%ld.%03ld", bd->elapsed / 60, (bd->elapsed % 60) * 1000 / 60);
    BufStr(b, t);
    BufStr(b, bd->started ? ",\"started\":true" : ",\"started\":false");
    BufStr(b, bd->finished ? ",\"finished\":true" : ",\"finished\":false");
    BufStr(b, ",\"noAutoMove\":[");
    for (i = 0; i < bd->nCards; i++)
        if (bd->noAuto[i]) { if (!first) BufStr(b, ","); BufNum(b, i); first = 0; }
    BufStr(b, "]}");
}

/* Fills pile p from a JSON array of cards; checks every card. */
static int ReadPile(const JParser *j, short arr, Board *bd, short p, unsigned char *used)
{
    short c;
    if (arr < 0) return 1;                      /* missing = empty */
    if (j->n[arr].type != J_ARR) return 0;
    for (c = j->n[arr].first; c >= 0; c = j->n[c].next) {
        long id, suit, rank;
        if (j->n[c].type == J_NULL && IS_C(p)) continue;
        if (j->n[c].type != J_OBJ) return 0;
        id = JInt(j, JGet(j, c, "id"), -1);
        suit = JInt(j, JGet(j, c, "suit"), -1);
        rank = JInt(j, JGet(j, c, "rank"), -1);
        if (id < 0 || id >= bd->nCards || used[id] || suit < 0 || suit > 3 || rank < 1 || rank > 13) return 0;
        if (bd->len[p] >= MAXCARDS || (IS_C(p) && bd->len[p] >= 1)) return 0;
        used[id] = 1;
        bd->suit[id] = (unsigned char)suit;
        bd->rank[id] = (unsigned char)rank;
        bd->up[id] = (unsigned char)JBool(j, JGet(j, c, "faceUp"));
        bd->cards[p][bd->len[p]++] = (unsigned char)id;
    }
    return 1;
}

static int BoardFromJson(const char *json, long n, short kind, Board *bd)
{
    JParser j;
    short root, k, x, c, i, total = 0;
    unsigned char used[MAXCARDS];
    int ok = 0;
    long gameNumber;
    memset(&j, 0, sizeof j);
    j.max = 4000;
    j.n = (JNode *)NewPtr((long)j.max * sizeof(JNode));
    if (!j.n) return 0;
    j.p = json; j.end = json + n;
    root = JValue(&j, 0);
    if (j.bad || root < 0 || j.n[root].type != J_OBJ) goto done;
    k = JGet(&j, root, "kind");
    if (k < 0 || j.n[k].type != J_STR || j.n[k].strLen != (short)strlen(kKindKey[kind]) ||
        memcmp(j.n[k].str, kKindKey[kind], j.n[k].strLen)) goto done;
    gameNumber = JInt(&j, JGet(&j, root, "gameNumber"), -1);
    if (gameNumber < 0) goto done;
    Deal(bd, kind, gameNumber, (short)JInt(&j, JGet(&j, root, "drawCount"), 1), (short)JInt(&j, JGet(&j, root, "spiderSuits"), 1));
    memset(bd->len, 0, sizeof bd->len);
    memset(bd->noAuto, 0, sizeof bd->noAuto);
    memset(used, 0, sizeof used);
    if (!ReadPile(&j, JGet(&j, root, "stock"), bd, P_STOCK, used)) goto done;
    if (!ReadPile(&j, JGet(&j, root, "waste"), bd, P_WASTE, used)) goto done;
    x = JGet(&j, root, "foundations");
    if (x < 0 || j.n[x].type != J_ARR) goto done;
    for (i = 0, c = j.n[x].first; c >= 0; c = j.n[c].next, i++) {
        if (i >= bd->nFound || !ReadPile(&j, c, bd, P_F0 + i, used)) goto done;
    }
    if (i != bd->nFound) goto done;
    x = JGet(&j, root, "tableau");
    if (x < 0 || j.n[x].type != J_ARR) goto done;
    for (i = 0, c = j.n[x].first; c >= 0; c = j.n[c].next, i++) {
        if (i >= bd->nTab || !ReadPile(&j, c, bd, P_T0 + i, used)) goto done;
    }
    if (i != bd->nTab) goto done;
    x = JGet(&j, root, "cells");
    if (x >= 0 && j.n[x].type == J_ARR) {
        for (i = 0, c = j.n[x].first; c >= 0; c = j.n[c].next, i++) {
            short p = P_C0 + i;
            if (i >= bd->nCells) goto done;
            if (j.n[c].type == J_NULL) continue;
            if (j.n[c].type != J_OBJ) goto done;
            {
                long id = JInt(&j, JGet(&j, c, "id"), -1), suit = JInt(&j, JGet(&j, c, "suit"), -1), rank = JInt(&j, JGet(&j, c, "rank"), -1);
                if (id < 0 || id >= bd->nCards || used[id] || suit < 0 || suit > 3 || rank < 1 || rank > 13) goto done;
                used[id] = 1;
                bd->suit[id] = (unsigned char)suit; bd->rank[id] = (unsigned char)rank;
                bd->up[id] = (unsigned char)JBool(&j, JGet(&j, c, "faceUp"));
                bd->cards[p][0] = (unsigned char)id; bd->len[p] = 1;
            }
        }
        if (kind == KIND_FREECELL && i != 4) goto done;
    } else if (kind == KIND_FREECELL) goto done;
    for (i = 0; i < NPILES; i++) total += bd->len[i];
    if (total != bd->nCards) goto done;
    bd->moveCount = JInt(&j, JGet(&j, root, "moveCount"), 0);
    bd->hintsUsed = JInt(&j, JGet(&j, root, "hintsUsed"), 0);
    x = JGet(&j, root, "elapsed");
    if (x >= 0 && j.n[x].type == J_NUM && j.n[x].ival >= 0)
        bd->elapsed = j.n[x].ival * 60 + j.n[x].milli * 60 / 1000;
    bd->started = (unsigned char)JBool(&j, JGet(&j, root, "started"));
    bd->finished = (unsigned char)JBool(&j, JGet(&j, root, "finished"));
    x = JGet(&j, root, "noAutoMove");
    if (x >= 0 && j.n[x].type == J_ARR)
        for (c = j.n[x].first; c >= 0; c = j.n[c].next) {
            long id = JInt(&j, c, -1);
            if (id >= 0 && id < bd->nCards) bd->noAuto[id] = 1;
        }
    ok = 1;
done:
    DisposePtr((Ptr)j.n);
    return ok;
}

/* ---------------------------------------------------------------- writing a backup */
static void XmlAttr(Buf *b, const char *name, const char *value)
{
    BufStr(b, " "); BufStr(b, name); BufStr(b, "=\"");
    for (; *value; value++) {
        switch (*value) {
        case '&': BufStr(b, "&amp;"); break;
        case '<': BufStr(b, "&lt;"); break;
        case '>': BufStr(b, "&gt;"); break;
        case '"': BufStr(b, "&quot;"); break;
        case '\'': BufStr(b, "&apos;"); break;
        default: BufAdd(b, value, 1);
        }
    }
    BufStr(b, "\"");
}

static void Setting(Buf *b, const char *key, const char *value)
{
    BufStr(b, "    <Setting");
    XmlAttr(b, "key", key);
    XmlAttr(b, "value", value);
    BufStr(b, "/>\n");
}

static void MakeBackup(Buf *b)
{
    unsigned long secs;
    DateTimeRec d;
    char t[64];
    short k, i;
    static Board bd;
    GetDateTime(&secs);
    SecondsToDate(secs, &d);
    BufStr(b, "<?xml version=\"1.0\" encoding=\"UTF-8\"?>\n");
    sprintf(t, "%04d-%02d-%02dT%02d:%02d:%02d", d.year, d.month, d.day, d.hour, d.minute, d.second);
    BufStr(b, "<AcidSolitaireBackup version=\"1\"");
    XmlAttr(b, "created", t);
    BufStr(b, ">\n  <Settings>\n");
    /* the same keys as the other versions, sorted */
    Setting(b, "albumIdentifier", "");
    Setting(b, "albumTitle", "");
    Setting(b, "autoMoveToFoundation", gSet.autoMove ? "true" : "false");
    Setting(b, "builtinWallpaper", kBgKey[gSet.background]);
    Setting(b, "cardBack", kBackKey[gSet.cardBack]);
    Setting(b, "cardStyle", gSet.simpleCards ? "simple" : "default");
    Setting(b, "drawCount", gSet.drawCount == 3 ? "3" : "1");
    Setting(b, "lastKind", kKindKey[gSet.lastKind]);
    Setting(b, "randomWallpaperOnWin", gSet.randomBg ? "true" : "false");
    Setting(b, "spiderSuits", gSet.spiderSuits == 4 ? "4" : gSet.spiderSuits == 2 ? "2" : "1");
    Setting(b, "tapToMove", gSet.tapToMove ? "true" : "false");
    Setting(b, "volume", gSet.sound ? "0.8" : "0");
    Setting(b, "wallpaperMode", "builtin");
    BufStr(b, "  </Settings>\n  <Stats>\n");
    for (k = 0; k < KIND_COUNT; k++) {
        const long *s = (const long *)GetStats(k);
        BufStr(b, "    <Game kind=\""); BufStr(b, kKindKey[k]); BufStr(b, "\"");
        for (i = 0; i < 15; i++) { BufStr(b, " "); BufStr(b, kStatField[i]); BufStr(b, "=\""); BufNum(b, s[i]); BufStr(b, "\""); }
        BufStr(b, "/>\n");
    }
    BufStr(b, "  </Stats>\n  <Unfinished>\n");
    for (k = 0; k < KIND_COUNT; k++) {
        BufStr(b, "    <Game kind=\""); BufStr(b, kKindKey[k]); BufStr(b, "\" numbers=\"");
        for (i = 0; i < gUnfinishedCount[k]; i++) { if (i) BufStr(b, ","); BufNum(b, gUnfinished[k][i]); }
        BufStr(b, "\"/>\n");
    }
    BufStr(b, "  </Unfinished>\n  <SavedGames>\n");
    for (k = 0; k < KIND_COUNT; k++) {
        Buf json;
        if (!gHasSaved[k] || !UnpackBoard(&gSaved[k], &bd)) continue;
        BufInit(&json, 8192);
        BoardJson(&json, &bd);
        if (!json.failed) {
            BufStr(b, "    <Game kind=\""); BufStr(b, kKindKey[k]); BufStr(b, "\">");
            Base64Encode(b, json.p, json.len);
            BufStr(b, "</Game>\n");
        } else b->failed = 1;
        BufFree(&json);
    }
    BufStr(b, "  </SavedGames>\n</AcidSolitaireBackup>\n");
}

static void Message(const char *text)
{
    Str255 p;
    CToPStr(text, p);
    ParamText(p, "\p", "\p", "\p");
    InitCursor();
    NoteAlert(135, NULL);
}

/* ---------------------------------------------------------------- choosing files
   Standard File on classic Mac OS; Navigation Services under Carbon (Mac OS X). */
static int AskSaveFile(ConstStr255Param defaultName, FSSpec *spec, int *replacing, ScriptCode *script)
{
#if ACID_CARBON
    NavDialogCreationOptions opt;
    NavDialogRef dlg = NULL;
    NavReplyRecord reply;
    int ok = 0;
    if (NavGetDefaultDialogCreationOptions(&opt) != noErr) return 0;
    opt.saveFileName = CFStringCreateWithPascalString(NULL, defaultName, kCFStringEncodingMacRoman);
    opt.message = CFSTR("Save a backup of your settings, stats and games:");
    opt.modality = kWindowModalityAppModal;
    if (NavCreatePutFileDialog(&opt, 'TEXT', 'ttxt', NULL, NULL, &dlg) == noErr && NavDialogRun(dlg) == noErr &&
        NavDialogGetUserAction(dlg) == kNavUserActionSaveAs && NavDialogGetReply(dlg, &reply) == noErr) {
        FSRef parent;
        AEKeyword kw;
        DescType type;
        Size size;
        FSCatalogInfo info;
        Str255 name;
        if (reply.validRecord &&
            AEGetNthPtr(&reply.selection, 1, typeFSRef, &kw, &type, &parent, sizeof parent, &size) == noErr &&
            FSGetCatalogInfo(&parent, kFSCatInfoNodeID | kFSCatInfoVolume, &info, NULL, NULL, NULL) == noErr &&
            CFStringGetPascalString(reply.saveFileName, name, sizeof name, kCFStringEncodingMacRoman)) {
            OSErr err = FSMakeFSSpec(info.volume, (long)info.nodeID, name, spec);
            ok = err == noErr || err == fnfErr;
            *replacing = reply.replacing;
            *script = smSystemScript;
        }
        NavDisposeReply(&reply);
    }
    if (dlg) NavDialogDispose(dlg);
    if (opt.saveFileName) CFRelease(opt.saveFileName);
    return ok;
#else
    StandardFileReply reply;
    StandardPutFile("\pSave backup as:", defaultName, &reply);
    if (!reply.sfGood) return 0;
    *spec = reply.sfFile;
    *replacing = reply.sfReplacing;
    *script = reply.sfScript;
    return 1;
#endif
}

static int AskOpenFile(FSSpec *spec)
{
#if ACID_CARBON
    NavDialogCreationOptions opt;
    NavDialogRef dlg = NULL;
    NavReplyRecord reply;
    int ok = 0;
    if (NavGetDefaultDialogCreationOptions(&opt) != noErr) return 0;
    opt.message = CFSTR("Choose an AcidSolitaire backup to restore:");
    opt.modality = kWindowModalityAppModal;
    if (NavCreateGetFileDialog(&opt, NULL, NULL, NULL, NULL, NULL, &dlg) == noErr && NavDialogRun(dlg) == noErr &&
        NavDialogGetUserAction(dlg) == kNavUserActionOpen && NavDialogGetReply(dlg, &reply) == noErr) {
        FSRef ref;
        AEKeyword kw;
        DescType type;
        Size size;
        if (reply.validRecord &&
            AEGetNthPtr(&reply.selection, 1, typeFSRef, &kw, &type, &ref, sizeof ref, &size) == noErr &&
            FSGetCatalogInfo(&ref, kFSCatInfoNone, NULL, NULL, spec, NULL) == noErr)
            ok = 1;
        NavDisposeReply(&reply);
    }
    if (dlg) NavDialogDispose(dlg);
    return ok;
#else
    StandardFileReply reply;
    StandardGetFile(NULL, -1, NULL, &reply);   /* any file type: a backup copied from a PC may have none */
    if (!reply.sfGood) return 0;
    *spec = reply.sfFile;
    return 1;
#endif
}

void CmdExportBackup(void)
{
    FSSpec spec;
    int replacing = 0;
    ScriptCode script = smSystemScript;
    Str255 name;
    char cname[40];
    unsigned long secs;
    DateTimeRec d;
    Buf b;
    short ref;
    long count;
    OSErr err;
    GameSyncSaved();
    GetDateTime(&secs);
    SecondsToDate(secs, &d);
    sprintf(cname, "AcidSolitaire %04d-%02d-%02d.xml", d.year, d.month, d.day);
    CToPStr(cname, name);
    if (!AskSaveFile(name, &spec, &replacing, &script)) { GameRefreshWindow(); return; }
    GameRefreshWindow();
    BufInit(&b, 65536);
    MakeBackup(&b);
    if (b.failed) { BufFree(&b); Message("There isn't enough memory to make the backup."); return; }
    if (replacing) FSpDelete(&spec);
    err = FSpCreate(&spec, 'ttxt', 'TEXT', script);
    if (err == noErr || err == dupFNErr) err = FSpOpenDF(&spec, fsRdWrPerm, &ref);
    if (err == noErr) {
        count = b.len;
        SetEOF(ref, 0);
        err = FSWrite(ref, &count, b.p);
        FSClose(ref);
    }
    BufFree(&b);
    if (err != noErr) Message("The backup couldn't be saved. The disk may be full or locked.");
}

/* ---------------------------------------------------------------- reading a backup */
typedef struct {
    Settings set;
    Stats stats[KIND_COUNT];
    unsigned char hasStats[KIND_COUNT];
    long unfinished[KIND_COUNT][MAX_UNFINISHED];
    short unfinishedCount[KIND_COUNT];
    unsigned char hasUnfinished[KIND_COUNT];
    Board boards[KIND_COUNT];
    unsigned char hasBoard[KIND_COUNT];
} Restore;

/* Copies an attribute value (entities decoded) into out; returns 1 if the attribute is there. */
static int GetAttr(const char *tag, const char *tagEnd, const char *name, char *out, long outMax)
{
    long nl = (long)strlen(name);
    const char *p = tag;
    while (p < tagEnd) {
        /* attribute names start after whitespace */
        if ((p[-1] == ' ' || p[-1] == '\t' || p[-1] == '\n' || p[-1] == '\r') && tagEnd - p > nl &&
            !memcmp(p, name, nl)) {
            const char *q = p + nl;
            while (q < tagEnd && (*q == ' ' || *q == '\t')) q++;
            if (q < tagEnd && *q == '=') {
                char quote;
                long n = 0;
                q++;
                while (q < tagEnd && (*q == ' ' || *q == '\t')) q++;
                if (q >= tagEnd || (*q != '"' && *q != '\'')) return 0;
                quote = *q++;
                while (q < tagEnd && *q != quote) {
                    char c = *q++;
                    if (c == '&') {
                        if (!strncmp(q, "amp;", 4)) { c = '&'; q += 4; }
                        else if (!strncmp(q, "lt;", 3)) { c = '<'; q += 3; }
                        else if (!strncmp(q, "gt;", 3)) { c = '>'; q += 3; }
                        else if (!strncmp(q, "quot;", 5)) { c = '"'; q += 5; }
                        else if (!strncmp(q, "apos;", 5)) { c = '\''; q += 5; }
                        else if (*q == '#') { long v = 0; q++; while (q < tagEnd && *q >= '0' && *q <= '9') v = v * 10 + (*q++ - '0'); if (*q == ';') q++; c = (char)(v < 128 ? v : '?'); }
                    }
                    if (n < outMax - 1) out[n++] = c;
                }
                out[n] = 0;
                return 1;
            }
        }
        p++;
    }
    return 0;
}

static long ParseLong(const char *s)
{
    long v = 0;
    int neg = 0;
    while (*s == ' ') s++;
    if (*s == '-') { neg = 1; s++; }
    while (*s >= '0' && *s <= '9') { if (v < 200000000L) v = v * 10 + (*s - '0'); s++; }
    return neg ? -v : v;
}

static short KindOf(const char *s)
{
    short k;
    for (k = 0; k < KIND_COUNT; k++) if (!strcmp(s, kKindKey[k])) return k;
    return -1;
}

static void ApplySetting(Settings *s, const char *key, const char *v)
{
    short i;
    if (!strcmp(key, "volume")) { const char *q = v; int nonzero = 0; for (; *q; q++) if (*q >= '1' && *q <= '9') nonzero = 1; s->sound = (unsigned char)nonzero; }
    else if (!strcmp(key, "drawCount")) { if (!strcmp(v, "1") || !strcmp(v, "3")) s->drawCount = (short)(v[0] - '0'); }
    else if (!strcmp(key, "spiderSuits")) { if (!strcmp(v, "1") || !strcmp(v, "2") || !strcmp(v, "4")) s->spiderSuits = (short)(v[0] - '0'); }
    else if (!strcmp(key, "cardStyle")) { if (!strcmp(v, "simple")) s->simpleCards = 1; else if (!strcmp(v, "default")) s->simpleCards = 0; }
    else if (!strcmp(key, "cardBack")) { for (i = 0; i < 5; i++) if (!strcmp(v, kBackKey[i])) s->cardBack = i; }
    else if (!strcmp(key, "tapToMove")) { if (!strcmp(v, "true")) s->tapToMove = 1; else if (!strcmp(v, "false")) s->tapToMove = 0; }
    else if (!strcmp(key, "autoMoveToFoundation")) { if (!strcmp(v, "true")) s->autoMove = 1; else if (!strcmp(v, "false")) s->autoMove = 0; }
    else if (!strcmp(key, "randomWallpaperOnWin")) { if (!strcmp(v, "true")) s->randomBg = 1; else if (!strcmp(v, "false")) s->randomBg = 0; }
    else if (!strcmp(key, "lastKind")) { short k = KindOf(v); if (k >= 0) s->lastKind = k; }
    else if (!strcmp(key, "builtinWallpaper")) {
        /* the original backgrounds were replaced; old names become the closest new one, as elsewhere */
        if (!strcmp(v, "bg_starfield")) v = "bg_galaxy";
        else if (!strcmp(v, "bg_water")) v = "bg_ocean";
        else if (!strcmp(v, "bg_circuitBoard") || !strcmp(v, "bg_pinstripes")) v = "bg_felt";
        for (i = 0; i < 5; i++) if (!strcmp(v, kBgKey[i])) s->background = i;
    }
}

/* Returns NULL on success or a message for the player. */
static const char *ParseBackup(char *text, long n, Restore *r)
{
    char *p = text, *end = text + n;
    int sawRoot = 0;
    enum { S_NONE, S_SETTINGS, S_STATS, S_UNFINISHED, S_SAVED } section = S_NONE;
    static char val[2048];
    char kindName[24];

    if (n >= 3 && (unsigned char)p[0] == 0xEF && (unsigned char)p[1] == 0xBB && (unsigned char)p[2] == 0xBF) p += 3;
    while (p < end) {
        char *tag, *tagEnd, *name;
        long nameLen;
        int closing = 0, selfClosing;
        while (p < end && *p != '<') p++;
        if (p >= end) break;
        tag = p + 1;
        if (tag < end && (*tag == '?' || *tag == '!')) {         /* declaration or comment */
            if (end - tag >= 3 && !memcmp(tag, "!--", 3)) {
                char *c = tag + 3;
                while (c + 2 < end && memcmp(c, "-->", 3)) c++;
                p = c + 3;
            } else {
                while (p < end && *p != '>') p++;
                p++;
            }
            continue;
        }
        tagEnd = tag;
        while (tagEnd < end && *tagEnd != '>') tagEnd++;
        if (tagEnd >= end) return "The file couldn't be read as XML.";
        selfClosing = tagEnd > tag && tagEnd[-1] == '/';
        if (*tag == '/') { closing = 1; tag++; }
        name = tag;
        nameLen = 0;
        while (tag + nameLen < tagEnd && tag[nameLen] != ' ' && tag[nameLen] != '/' && tag[nameLen] != '\t' &&
               tag[nameLen] != '\r' && tag[nameLen] != '\n') nameLen++;
#define IS(s) (nameLen == (long)strlen(s) && !memcmp(name, s, nameLen))
        p = tagEnd + 1;
        if (!sawRoot) {
            if (closing || !IS("AcidSolitaireBackup")) return "This isn't an AcidSolitaire backup file.";
            sawRoot = 1;
            continue;
        }
        if (closing) { if (IS("Settings") || IS("Stats") || IS("Unfinished") || IS("SavedGames")) section = S_NONE; continue; }
        if (IS("Settings")) { if (!selfClosing) section = S_SETTINGS; continue; }
        if (IS("Stats")) { if (!selfClosing) section = S_STATS; continue; }
        if (IS("Unfinished")) { if (!selfClosing) section = S_UNFINISHED; continue; }
        if (IS("SavedGames")) { if (!selfClosing) section = S_SAVED; continue; }
        if (section == S_SETTINGS && IS("Setting")) {
            char key[48];
            if (GetAttr(name, tagEnd, "key", key, sizeof key) && GetAttr(name, tagEnd, "value", val, sizeof val))
                ApplySetting(&r->set, key, val);
            continue;
        }
        if (!IS("Game") || !GetAttr(name, tagEnd, "kind", kindName, sizeof kindName)) continue;
        {
            short k = KindOf(kindName), i;
            if (k < 0) continue;
            if (section == S_STATS) {
                long *s = (long *)&r->stats[k];
                for (i = 0; i < 15; i++) if (GetAttr(name, tagEnd, kStatField[i], val, 32)) s[i] = ParseLong(val);
                r->hasStats[k] = 1;
            } else if (section == S_UNFINISHED) {
                const char *q;
                r->hasUnfinished[k] = 1;
                r->unfinishedCount[k] = 0;
                if (GetAttr(name, tagEnd, "numbers", val, sizeof val))
                    for (q = val; *q && r->unfinishedCount[k] < MAX_UNFINISHED;) {
                        while (*q == ',' || *q == ' ') q++;
                        if (*q >= '0' && *q <= '9') r->unfinished[k][r->unfinishedCount[k]++] = ParseLong(q);
                        while (*q && *q != ',') q++;
                    }
            } else if (section == S_SAVED && !selfClosing) {
                char *t = p, *json;
                long jn;
                while (t < end && *t != '<') t++;
                json = (char *)NewPtr(t - p + 4);
                if (json) {
                    jn = Base64Decode(p, t - p, json);
                    if (BoardFromJson(json, jn, k, &r->boards[k])) r->hasBoard[k] = 1;
                    DisposePtr((Ptr)json);
                }
                p = t;
            }
        }
#undef IS
    }
    return sawRoot ? NULL : "This isn't an AcidSolitaire backup file.";
}

void CmdImportBackup(void)
{
    FSSpec spec;
    short ref, k;
    long size = 0;
    char *text;
    const char *problem;
    static Restore r;
    if (!AskOpenFile(&spec)) { GameRefreshWindow(); return; }
    GameRefreshWindow();
    if (FSpOpenDF(&spec, fsRdPerm, &ref) != noErr) { Message("The file couldn't be opened."); return; }
    GetEOF(ref, &size);
    if (size <= 0 || size > 4L * 1024 * 1024) { FSClose(ref); Message("This isn't an AcidSolitaire backup file."); return; }
    text = (char *)NewPtr(size + 1);
    if (!text) { FSClose(ref); Message("There isn't enough memory to read that file."); return; }
    FSRead(ref, &size, text);
    FSClose(ref);
    text[size] = 0;

    memset(&r, 0, sizeof r);
    r.set = gSet;
    problem = ParseBackup(text, size, &r);
    DisposePtr((Ptr)text);
    if (problem) { Message(problem); return; }
    if (!ConfirmAlert(136)) return;

    /* Like the other versions: settings merged, stats and unfinished lists replaced, saved games replaced
       for the games the backup has. */
    GameSyncSaved();
    gSet = r.set;
    for (k = 0; k < KIND_COUNT; k++) {
        memset(&gStats[k], 0, sizeof(Stats));
        if (r.hasStats[k]) gStats[k] = r.stats[k];
        gUnfinishedCount[k] = r.unfinishedCount[k];
        memcpy(gUnfinished[k], r.unfinished[k], sizeof gUnfinished[k]);
        if (r.hasBoard[k]) { PackBoard(&r.boards[k], &gSaved[k]); gHasSaved[k] = 1; }
    }
    SavePrefs();
    GameReloadAfterRestore();
    Message("The backup has been restored.");
}
