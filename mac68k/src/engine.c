/* AcidSolitaire game engine: see engine.h. Mirrors web/js/engine.js function by function. */
#include <string.h>
#include "engine.h"

const char *kKindTitle[KIND_COUNT] = { "AcidSolitaire", "AcidFreecell", "AcidSpider" };
const char kKindPrefix[KIND_COUNT] = { 'S', 'F', 'P' };
static const unsigned long long kSalt[KIND_COUNT] = { 0x51ULL, 0xF3ULL, 0x5DULL };

/* ---------------------------------------------------------------- SplitMix64 */
#define GOLDEN 0x9E3779B97F4A7C15ULL
static unsigned long long gRng;
static unsigned long long RngNext(void)
{
    unsigned long long z;
    gRng += GOLDEN;
    z = gRng;
    z = (z ^ (z >> 30)) * 0xBF58476D1CE4E5B9ULL;
    z = (z ^ (z >> 27)) * 0x94D049BB133111EBULL;
    return z ^ (z >> 31);
}

/* ---------------------------------------------------------------- piles */
short PileTop(const Board *b, short p)
{
    return b->len[p] ? b->cards[p][b->len[p] - 1] : -1;
}

static void Push(Board *b, short p, short id) { b->cards[p][b->len[p]++] = (unsigned char)id; }
static short Pop(Board *b, short p) { return b->cards[p][--b->len[p]]; }

short FindCard(const Board *b, short id, short *index)
{
    short p, i;
    for (p = 0; p < NPILES; p++)
        for (i = 0; i < b->len[p]; i++)
            if (b->cards[p][i] == id) { if (index) *index = i; return p; }
    return P_NONE;
}

int IsRed(const Board *b, short id) { return b->suit[id] == 1 || b->suit[id] == 2; }

static void FlipTops(Board *b)
{
    short t;
    for (t = 0; t < b->nTab; t++) {
        short top = PileTop(b, P_T0 + t);
        if (top >= 0) b->up[top] = 1;
    }
}

/* Is cards[p][from..from+n-1] a run of descending ranks (alternating colours, or one suit in Spider)? */
static int IsValidSequence(const Board *b, short p, short from, short n)
{
    short i;
    for (i = 1; i < n; i++) {
        short a = b->cards[p][from + i - 1], c = b->cards[p][from + i];
        if (b->rank[c] != b->rank[a] - 1) return 0;
        if (b->kind == KIND_SPIDER) { if (b->suit[a] != b->suit[c]) return 0; }
        else if (IsRed(b, a) == IsRed(b, c)) return 0;
    }
    return 1;
}

static void Normalize(Board *b)
{
    int found = 1;
    FlipTops(b);
    if (b->kind != KIND_SPIDER) return;
    while (found) {
        short i;
        found = 0;
        for (i = 0; i < b->nTab; i++) {
            short p = P_T0 + i, n = b->len[p], start, k, slot = -1, f;
            if (n < 13) continue;
            start = n - 13;
            if (b->rank[b->cards[p][start]] != 13) continue;
            for (k = start; k < n; k++) if (!b->up[b->cards[p][k]]) break;
            if (k < n || !IsValidSequence(b, p, start, 13)) continue;
            for (f = 0; f < b->nFound; f++) if (!b->len[P_F0 + f]) { slot = f; break; }
            if (slot < 0) continue;
            for (k = n - 1; k >= start; k--) Push(b, P_F0 + slot, b->cards[p][k]);   /* reversed: Ace first */
            b->len[p] = (unsigned char)start;
            FlipTops(b);
            found = 1;
        }
    }
}

void Deal(Board *b, short kind, long gameNumber, short drawCount, short spiderSuits)
{
    unsigned char deck[MAXCARDS];
    short n = 0, i, id = 0;
    unsigned long long seed = (unsigned long long)(unsigned long)gameNumber * 1000003ULL + kSalt[kind];

    memset(b, 0, sizeof(Board));
    b->kind = kind;
    b->gameNumber = gameNumber;
    b->drawCount = drawCount == 3 ? 3 : 1;
    b->spiderSuits = (spiderSuits == 2 || spiderSuits == 4) ? spiderSuits : 1;
    gRng = seed + GOLDEN;

    if (kind == KIND_SPIDER) {
        static const short s1[] = { 3 }, s2[] = { 3, 2 }, s4[] = { 0, 1, 2, 3 };
        const short *suits = b->spiderSuits == 4 ? s4 : b->spiderSuits == 2 ? s2 : s1;
        short ns = b->spiderSuits, d, s, r;
        for (d = 0; d < 8 / ns; d++)
            for (s = 0; s < ns; s++)
                for (r = 1; r <= 13; r++) { b->suit[id] = (unsigned char)suits[s]; b->rank[id] = (unsigned char)r; deck[n++] = (unsigned char)id; id++; }
        b->nFound = 8; b->nTab = 10; b->nCells = 0;
    } else {
        short s, r;
        for (s = 0; s < 4; s++)
            for (r = 1; r <= 13; r++) { b->suit[id] = (unsigned char)s; b->rank[id] = (unsigned char)r; deck[n++] = (unsigned char)id; id++; }
        b->nFound = 4;
        b->nTab = kind == KIND_SOLITAIRE ? 7 : 8;
        b->nCells = kind == KIND_FREECELL ? 4 : 0;
    }
    b->nCards = n;
    for (i = n - 1; i > 0; i--) {
        short j = (short)(RngNext() % (unsigned long long)(i + 1));
        unsigned char t = deck[i]; deck[i] = deck[j]; deck[j] = t;
    }
    if (kind == KIND_SOLITAIRE) {
        short idx = 0, col, row;
        for (col = 0; col < 7; col++)
            for (row = 0; row <= col; row++) { short c = deck[idx++]; b->up[c] = row == col; Push(b, P_T0 + col, c); }
        for (; idx < n; idx++) Push(b, P_STOCK, deck[idx]);
    } else if (kind == KIND_FREECELL) {
        for (i = 0; i < n; i++) { b->up[deck[i]] = 1; Push(b, P_T0 + i % 8, deck[i]); }
    } else {
        for (i = 0; i < 54; i++) Push(b, P_T0 + i % 10, deck[i]);
        for (; i < n; i++) Push(b, P_STOCK, deck[i]);
        Normalize(b);
    }
}

/* ---------------------------------------------------------------- rules */
int MovableRun(const Board *b, short p, short index)
{
    short n = b->len[p], i;
    if (index < 0 || index >= n) return 0;
    if (p == P_STOCK) return 0;
    if (p == P_WASTE || IS_C(p)) return index == n - 1;
    if (IS_F(p)) return b->kind != KIND_SPIDER && index == n - 1;
    for (i = index; i < n; i++) if (!b->up[b->cards[p][i]]) return 0;
    return IsValidSequence(b, p, index, n - index);
}

static long MaxFreecellRun(const Board *b, int toEmptyColumn)
{
    short free = 0, empty = 0, i;
    for (i = 0; i < b->nCells; i++) if (!b->len[P_C0 + i]) free++;
    for (i = 0; i < b->nTab; i++) if (!b->len[P_T0 + i]) empty++;
    if (toEmptyColumn) empty--;
    if (empty < 0) empty = 0;
    return (long)(free + 1) * (1L << empty);
}

/* A run whose first card is `id`, `runLen` cards long, onto pile `dest`. */
int CanPlaceCard(const Board *b, short id, int runLen, short dest, short source)
{
    short top;
    if (runLen <= 0 || dest == source) return 0;
    top = PileTop(b, dest);
    if (dest == P_STOCK || dest == P_WASTE) return 0;
    if (IS_C(dest)) return b->kind == KIND_FREECELL && dest - P_C0 < b->nCells && runLen == 1 && !b->len[dest];
    if (IS_F(dest)) {
        if (dest - P_F0 >= b->nFound) return 0;
        if (b->kind == KIND_SPIDER || runLen != 1) return 0;
        return top >= 0 ? (b->suit[top] == b->suit[id] && b->rank[id] == b->rank[top] + 1) : b->rank[id] == 1;
    }
    if (dest - P_T0 >= b->nTab) return 0;
    if (top >= 0) {
        if (!b->up[top] || b->rank[id] != b->rank[top] - 1) return 0;
        if (b->kind != KIND_SPIDER && IsRed(b, top) == IsRed(b, id)) return 0;
    } else if (b->kind == KIND_SOLITAIRE && b->rank[id] != 13) {
        return 0;
    }
    return b->kind != KIND_FREECELL || runLen <= MaxFreecellRun(b, b->len[dest] == 0);
}

int CanPlace(const Board *b, short p, short index, short dest)
{
    if (index < 0 || index >= b->len[p]) return 0;
    return CanPlaceCard(b, b->cards[p][index], b->len[p] - index, dest, p);
}

int CanApply(const Board *b, const GMove *m)
{
    return MovableRun(b, m->from, m->index) && CanPlace(b, m->from, m->index, m->to);
}

int Apply(Board *b, const GMove *m)
{
    short i, first;
    if (!CanApply(b, m)) return 0;
    first = b->cards[m->from][m->index];
    for (i = m->index; i < b->len[m->from]; i++) Push(b, m->to, b->cards[m->from][i]);
    b->len[m->from] = (unsigned char)m->index;
    if (IS_F(m->from)) b->noAuto[first] = 1;
    if (IS_F(m->to)) b->noAuto[first] = 0;
    b->moveCount++;
    b->started = 1;
    Normalize(b);
    return 1;
}

int TapStock(Board *b)
{
    if (b->kind == KIND_SOLITAIRE) {
        short n, i;
        if (!b->len[P_STOCK]) {
            if (!b->len[P_WASTE]) return STOCK_NOTHING;
            while (b->len[P_WASTE]) { short c = Pop(b, P_WASTE); b->up[c] = 0; Push(b, P_STOCK, c); }
            b->moveCount++; b->started = 1;
            return STOCK_RECYCLED;
        }
        n = b->drawCount < b->len[P_STOCK] ? b->drawCount : b->len[P_STOCK];
        for (i = 0; i < n; i++) { short c = Pop(b, P_STOCK); b->up[c] = 1; Push(b, P_WASTE, c); }
        b->moveCount++; b->started = 1;
        return STOCK_DEALT;
    }
    if (b->kind == KIND_SPIDER) {
        short i;
        if (!b->len[P_STOCK]) return STOCK_NOTHING;
        for (i = 0; i < b->nTab; i++) if (!b->len[P_T0 + i]) return STOCK_BLOCKED;
        for (i = 0; i < b->nTab && b->len[P_STOCK]; i++) { short c = Pop(b, P_STOCK); b->up[c] = 1; Push(b, P_T0 + i, c); }
        b->moveCount++; b->started = 1;
        Normalize(b);
        return STOCK_DEALT;
    }
    return STOCK_NOTHING;
}

int IsWon(const Board *b)
{
    short i;
    for (i = 0; i < b->nFound; i++) if (b->len[P_F0 + i] != 13) return 0;
    return 1;
}

/* ---------------------------------------------------------------- auto-move */
static short FoundationTop(const Board *b, short suit)
{
    short i;
    for (i = 0; i < b->nFound; i++)
        if (b->len[P_F0 + i] && b->suit[b->cards[P_F0 + i][0]] == suit) return b->len[P_F0 + i];
    return 0;
}

static int IsSafeToAutoMove(const Board *b, short id)
{
    short s;
    if (b->rank[id] <= 2) return 1;
    for (s = 0; s < 4; s++) {
        int red = s == 1 || s == 2;
        if (red != IsRed(b, id) && FoundationTop(b, s) < b->rank[id] - 1) return 0;
    }
    return 1;
}

static short FoundationTarget(const Board *b, short id, short source)
{
    short i;
    for (i = 0; i < b->nFound; i++) if (CanPlaceCard(b, id, 1, P_F0 + i, source)) return P_F0 + i;
    return P_NONE;
}

static int CanAutoFinish(const Board *b)
{
    short t, i;
    /* AUTO-FINISH WITH DECK (Dec 2026): Solitaire finishes by itself once no face-down cards are left in
       the columns, even with cards still in the deck/waste (see the note in web/js/engine.js). */
    if (b->kind == KIND_SOLITAIRE) {
        for (t = 0; t < b->nTab; t++)
            for (i = 0; i < b->len[P_T0 + t]; i++) if (!b->up[b->cards[P_T0 + t][i]]) return 0;
        return 1;
    }
    if (b->kind == KIND_FREECELL) {
        for (t = 0; t < b->nTab; t++) {
            short p = P_T0 + t;
            for (i = 1; i < b->len[p]; i++) if (b->rank[b->cards[p][i - 1]] <= b->rank[b->cards[p][i]]) return 0;
        }
        return 1;
    }
    return 0;
}

int NextAutoMove(const Board *b, GMove *out)
{
    short sources[16], ns = 0, i, bestRank = 99;
    int finishing, have = 0;
    if (b->kind == KIND_SPIDER) return 0;
    finishing = CanAutoFinish(b);
    if (b->kind == KIND_SOLITAIRE) sources[ns++] = P_WASTE;
    for (i = 0; i < b->nCells; i++) sources[ns++] = P_C0 + i;
    for (i = 0; i < b->nTab; i++) sources[ns++] = P_T0 + i;
    for (i = 0; i < ns; i++) {
        short s = sources[i], c, dest;
        if (!b->len[s]) continue;
        c = PileTop(b, s);
        if (!b->up[c] || (!finishing && b->noAuto[c])) continue;
        if (!finishing && !IsSafeToAutoMove(b, c)) continue;
        dest = FoundationTarget(b, c, s);
        if (dest == P_NONE) continue;
        if (!finishing || b->rank[c] < bestRank) {
            out->from = (signed char)s; out->index = b->len[s] - 1; out->to = (signed char)dest;
            have = 1; bestRank = b->rank[c];
            if (!finishing) return 1;
        }
    }
    return have;
}

int WantsAutoFlip(const Board *b)
{
    return b->kind == KIND_SOLITAIRE && CanAutoFinish(b) && (b->len[P_STOCK] > 0 || b->len[P_WASTE] > 0);
}

int AutoFlip(Board *b)
{
    if (!WantsAutoFlip(b)) return 0;
    if (b->len[P_STOCK]) { short c = Pop(b, P_STOCK); b->up[c] = 1; Push(b, P_WASTE, c); return 1; }
    while (b->len[P_WASTE]) { short c = Pop(b, P_WASTE); b->up[c] = 0; Push(b, P_STOCK, c); }
    return 1;
}

/* ---------------------------------------------------------------- click to move */
int SmartMove(const Board *b, short s, short index, GMove *m)
{
    short i, best = P_NONE, bestScore = -32000, first;
    int runLen;
    if (!MovableRun(b, s, index)) return 0;
    first = b->cards[s][index];
    runLen = b->len[s] - index;
    if (runLen == 1 && b->kind != KIND_SPIDER && !IS_F(s)) {
        short f = FoundationTarget(b, first, s);
        if (f != P_NONE) { m->from = (signed char)s; m->index = index; m->to = (signed char)f; return 1; }
    }
    for (i = 0; i < b->nTab; i++) {
        short d = P_T0 + i, score, top;
        if (!CanPlace(b, s, index, d)) continue;
        if (!b->len[d] && IS_T(s) && index == 0) continue;
        score = b->len[d] ? 10 : 1;
        top = PileTop(b, d);
        if (b->kind == KIND_SPIDER && top >= 0 && b->suit[top] == b->suit[first]) score += 10;
        if (score > bestScore) { best = d; bestScore = score; }
    }
    if (best != P_NONE) { m->from = (signed char)s; m->index = index; m->to = (signed char)best; return 1; }
    if (b->kind == KIND_FREECELL && runLen == 1 && !IS_C(s)) {
        for (i = 0; i < b->nCells; i++)
            if (!b->len[P_C0 + i]) { m->from = (signed char)s; m->index = index; m->to = (signed char)(P_C0 + i); return 1; }
    }
    return 0;
}

/* ---------------------------------------------------------------- hints */
static int KingWaiting(const Board *b)
{
    short t, i;
    for (i = 0; i < b->len[P_STOCK]; i++) if (b->rank[b->cards[P_STOCK][i]] == 13) return 1;
    for (i = 0; i < b->len[P_WASTE]; i++) if (b->rank[b->cards[P_WASTE][i]] == 13) return 1;
    for (t = 0; t < b->nTab; t++) {
        short p = P_T0 + t;
        for (i = 1; i < b->len[p]; i++) {
            short c = b->cards[p][i];
            if (b->rank[c] == 13 && b->up[c] && !b->up[b->cards[p][i - 1]]) return 1;
        }
    }
    return 0;
}

static short HintScore(const Board *b, const GMove *m)
{
    short first = b->cards[m->from][m->index], top, s, below = -1;
    int revealsHidden, freesFoundationCard, emptiesColumn;
    if (IS_F(m->to)) return 100;
    if (IS_C(m->to)) return 2;
    if (!IS_T(m->to)) return 0;
    top = PileTop(b, m->to);
    if (!IS_T(m->from)) return b->len[m->to] ? 60 : 40;
    if (m->index > 0) below = b->cards[m->from][m->index - 1];
    revealsHidden = below >= 0 && !b->up[below];
    freesFoundationCard = below >= 0 && b->up[below] && b->kind != KIND_SPIDER && FoundationTarget(b, below, m->from) != P_NONE;
    emptiesColumn = m->index == 0;
    if (!b->len[m->to] && emptiesColumn) return -1;
    if (revealsHidden) s = 80;
    else if (freesFoundationCard) s = 70;
    else if (emptiesColumn && (b->kind != KIND_SOLITAIRE || KingWaiting(b))) s = 50;
    else if (b->kind == KIND_SPIDER && top >= 0 && b->suit[top] == b->suit[first] && b->suit[below] != b->suit[first]) s = 45;
    else return -1;
    if (b->kind == KIND_SPIDER && top >= 0 && b->suit[top] == b->suit[first]) s += 15;
    if (!b->len[m->to]) s -= 30;
    return s;
}

/* Calls fn for every legal move, in the same order as allMoves() in engine.js. */
typedef void (*MoveFn)(const Board *b, const GMove *m, void *ctx);
static void ForAllMoves(const Board *b, MoveFn fn, void *ctx)
{
    short srcP[MAXCARDS + 8], srcI[MAXCARDS + 8], ns = 0, i, j, d;
    short dests[24], nd = 0;
    if (b->kind == KIND_SOLITAIRE && b->len[P_WASTE]) { srcP[ns] = P_WASTE; srcI[ns++] = b->len[P_WASTE] - 1; }
    for (i = 0; i < b->nCells; i++) if (b->len[P_C0 + i]) { srcP[ns] = P_C0 + i; srcI[ns++] = 0; }
    for (i = 0; i < b->nTab; i++) {
        short p = P_T0 + i;
        for (j = 0; j < b->len[p]; j++)
            if (b->up[b->cards[p][j]] && MovableRun(b, p, j)) { srcP[ns] = p; srcI[ns++] = j; }
    }
    for (i = 0; i < b->nFound; i++) dests[nd++] = P_F0 + i;
    for (i = 0; i < b->nTab; i++) dests[nd++] = P_T0 + i;
    for (i = 0; i < b->nCells; i++) dests[nd++] = P_C0 + i;
    for (i = 0; i < ns; i++) {
        if (!MovableRun(b, srcP[i], srcI[i])) continue;
        for (d = 0; d < nd; d++)
            if (CanPlace(b, srcP[i], srcI[i], dests[d])) {
                GMove m;
                m.from = (signed char)srcP[i]; m.index = srcI[i]; m.to = (signed char)dests[d];
                fn(b, &m, ctx);
            }
    }
}

typedef struct { GMove best; short score; } HintCtx;
static void HintVisit(const Board *b, const GMove *m, void *ctx)
{
    HintCtx *h = (HintCtx *)ctx;
    short s = HintScore(b, m);
    if (s > h->score) { h->best = *m; h->score = s; }
}

int BestHint(const Board *b, GMove *m)
{
    HintCtx h;
    h.score = 0;
    ForAllMoves(b, HintVisit, &h);
    if (h.score > 0) { *m = h.best; return 1; }
    return 0;
}

static void UsefulVisit(const Board *b, const GMove *m, void *ctx)
{
    unsigned char *seen = (unsigned char *)ctx;
    if (HintScore(b, m) > 0) seen[b->cards[m->from][m->index]] = 1;
}

int UsefulMoveCount(const Board *b)
{
    unsigned char seen[MAXCARDS];
    short i, n = 0;
    memset(seen, 0, sizeof seen);
    ForAllMoves(b, UsefulVisit, seen);
    if (b->kind == KIND_SOLITAIRE) {
        short k;
        for (k = 0; k < 2; k++) {
            short p = k == 0 ? P_STOCK : P_WASTE;
            for (i = 0; i < b->len[p]; i++) {
                short c = b->cards[p][i], t;
                int ok = FoundationTarget(b, c, P_WASTE) != P_NONE;
                for (t = 0; !ok && t < b->nTab; t++) ok = CanPlaceCard(b, c, 1, P_T0 + t, P_WASTE);
                if (ok) seen[c] = 1;
            }
        }
    }
    for (i = 0; i < b->nCards; i++) n += seen[i];
    if (b->kind == KIND_SPIDER && b->len[P_STOCK]) {
        short t;
        for (t = 0; t < b->nTab; t++) if (!b->len[P_T0 + t]) break;
        if (t == b->nTab) n++;
    }
    return n;
}

/* ---------------------------------------------------------------- saving */
void PackBoard(const Board *b, Snap *s)
{
    short p, i, k = 0;
    memset(s, 0, sizeof(Snap));
    s->kind = b->kind; s->drawCount = b->drawCount; s->spiderSuits = b->spiderSuits;
    s->gameNumber = b->gameNumber; s->moveCount = b->moveCount; s->hintsUsed = b->hintsUsed; s->elapsed = b->elapsed;
    s->started = b->started; s->finished = b->finished;
    for (i = 0; i < b->nCards; i++)
        s->info[i] = (unsigned char)(b->suit[i] | (b->rank[i] << 2) | (b->up[i] ? 0x40 : 0) | (b->noAuto[i] ? 0x80 : 0));
    for (p = 0; p < NPILES; p++) {
        s->len[p] = b->len[p];
        for (i = 0; i < b->len[p]; i++) s->order[k++] = b->cards[p][i];
    }
}

int UnpackBoard(const Snap *s, Board *b)
{
    short p, i, k = 0, total = 0;
    unsigned char used[MAXCARDS];
    if (s->kind < 0 || s->kind >= KIND_COUNT) return 0;
    Deal(b, s->kind, s->gameNumber, s->drawCount, s->spiderSuits);   /* sets the pile counts and card faces */
    for (p = 0; p < NPILES; p++) total += s->len[p];
    if (total != b->nCards) return 0;
    memset(used, 0, sizeof used);
    for (i = 0; i < b->nCards; i++) {
        short r = (s->info[i] >> 2) & 15;
        if (r < 1 || r > 13) return 0;
        b->suit[i] = s->info[i] & 3; b->rank[i] = (unsigned char)r;
        b->up[i] = (s->info[i] & 0x40) != 0; b->noAuto[i] = (s->info[i] & 0x80) != 0;
    }
    for (p = 0; p < NPILES; p++) {
        b->len[p] = s->len[p];
        for (i = 0; i < s->len[p]; i++) {
            short c = s->order[k++];
            if (c >= b->nCards || used[c]) return 0;
            used[c] = 1;
            b->cards[p][i] = (unsigned char)c;
        }
    }
    b->moveCount = s->moveCount; b->hintsUsed = s->hintsUsed; b->elapsed = s->elapsed;
    b->started = s->started; b->finished = s->finished;
    return 1;
}
