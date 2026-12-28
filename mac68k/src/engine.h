/* AcidSolitaire game engine for the 68k Macintosh version.
   A straight port of web/js/engine.js: same rules and the same seeded shuffle, so a game number deals
   the same cards here as on the iPhone, Android, Windows, Linux and web versions.
   Plain C with no Toolbox calls, so it also builds on a modern computer for testing. */
#ifndef ACID_ENGINE_H
#define ACID_ENGINE_H

enum { KIND_SOLITAIRE = 0, KIND_FREECELL = 1, KIND_SPIDER = 2, KIND_COUNT = 3 };

/* Pile numbers. */
enum {
    P_STOCK = 0, P_WASTE = 1,
    P_F0 = 2,  /* 8 foundations: 2..9 */
    P_T0 = 10, /* 10 columns: 10..19 */
    P_C0 = 20, /* 4 free cells: 20..23 */
    NPILES = 24, P_NONE = -1
};
#define MAXCARDS 104

#define IS_F(p) ((p) >= P_F0 && (p) < P_T0)
#define IS_T(p) ((p) >= P_T0 && (p) < P_C0)
#define IS_C(p) ((p) >= P_C0 && (p) < NPILES)

typedef struct {
    short kind;
    long gameNumber;
    short drawCount;        /* 1 or 3 (Solitaire) */
    short spiderSuits;      /* 1, 2 or 4 (Spider) */
    short nCards, nFound, nTab, nCells;
    unsigned char suit[MAXCARDS], rank[MAXCARDS], up[MAXCARDS], noAuto[MAXCARDS];
    unsigned char len[NPILES];
    unsigned char cards[NPILES][MAXCARDS];
    long moveCount, hintsUsed;
    long elapsed;           /* ticks (60ths of a second) */
    unsigned char started, finished;
} Board;

typedef struct { signed char from, to; short index; } GMove;

/* Compact copy of a board, for undo and the saved games. */
typedef struct {
    short kind, drawCount, spiderSuits, pad;
    long gameNumber, moveCount, hintsUsed, elapsed;
    unsigned char started, finished;
    unsigned char len[NPILES];
    unsigned char info[MAXCARDS];   /* suit | rank<<2 | up<<6 | noAuto<<7 */
    unsigned char order[MAXCARDS];  /* every card, pile by pile */
} Snap;

extern const char *kKindTitle[KIND_COUNT];  /* AcidSolitaire, AcidFreecell, AcidSpider */
extern const char kKindPrefix[KIND_COUNT];  /* S, F, P */

void  Deal(Board *b, short kind, long gameNumber, short drawCount, short spiderSuits);
short PileTop(const Board *b, short p);         /* card id or -1 */
short FindCard(const Board *b, short id, short *index);  /* pile, or P_NONE */
int   IsRed(const Board *b, short id);
int   MovableRun(const Board *b, short p, short index);   /* 1 if cards from index up can be picked up */
int   CanPlace(const Board *b, short p, short index, short dest);  /* run = cards[p][index..] */
int   CanPlaceCard(const Board *b, short id, int runLen, short dest, short source);
int   CanApply(const Board *b, const GMove *m);
int   Apply(Board *b, const GMove *m);
enum { STOCK_NOTHING, STOCK_DEALT, STOCK_RECYCLED, STOCK_BLOCKED };
int   TapStock(Board *b);
int   IsWon(const Board *b);
int   NextAutoMove(const Board *b, GMove *m);
int   WantsAutoFlip(const Board *b);
int   AutoFlip(Board *b);
int   SmartMove(const Board *b, short p, short index, GMove *m);
int   BestHint(const Board *b, GMove *m);
int   UsefulMoveCount(const Board *b);

void  PackBoard(const Board *b, Snap *s);
int   UnpackBoard(const Snap *s, Board *b);    /* 0 if the data doesn't make sense */

#endif
