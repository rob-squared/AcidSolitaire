/* Card and pile positions: see layout.c. */
#ifndef ACID_LAYOUT_H
#define ACID_LAYOUT_H
#include "engine.h"

#define WIN_W     632
#define BOARD_H   420

typedef struct {
    short cw, ch;
    short slotX[NPILES], slotY[NPILES];
    unsigned char hasSlot[NPILES];
    short x[MAXCARDS], y[MAXCARDS];   /* top-left of each card id */
} Layout;

void ComputeLayout(const Board *b, Layout *L);
short StockStackCount(const Board *b);  /* backs drawn for the deck */

#endif
