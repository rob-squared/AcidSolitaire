/* Where every card and pile goes. Same proportions as web/js/view.js. Plain C (no Toolbox), so the
   test tools can use it too. */
#include <string.h>
#include "layout.h"

/* ---------------------------------------------------------------- layout (same proportions as web/js/view.js) */
short StockStackCount(const Board *b)
{
    short n = b->len[P_STOCK];
    if (b->kind == KIND_SPIDER) return (n + 9) / 10;
    if (b->kind == KIND_SOLITAIRE) return n ? 1 : 0;
    return 0;
}

void ComputeLayout(const Board *b, Layout *L)
{
    short n = b->nTab, cw, ch, gap, x0, top = 6, tabY, i, p;
    short colX[10];
    memset(L->hasSlot, 0, sizeof L->hasSlot);
    if (b->kind == KIND_SPIDER) { cw = 56; ch = 78; } else { cw = 72; ch = 100; }
    L->cw = cw; L->ch = ch;
    gap = (WIN_W - 8 - n * cw) / (n - 1);
    if (gap > 16) gap = 16;
    x0 = (WIN_W - (n * cw + (n - 1) * gap)) / 2;
    for (i = 0; i < n; i++) colX[i] = x0 + i * (cw + gap);
    tabY = top + ch + (b->kind == KIND_SPIDER ? 8 : 10);

#define SLOT(pile, col, yy) do { L->slotX[pile] = colX[col]; L->slotY[pile] = (yy); L->hasSlot[pile] = 1; } while (0)
    if (b->kind == KIND_SOLITAIRE) {
        for (i = 0; i < 4; i++) SLOT(P_F0 + i, i, top);
        SLOT(P_WASTE, 5, top);
        SLOT(P_STOCK, 6, top);
    } else if (b->kind == KIND_FREECELL) {
        for (i = 0; i < 4; i++) SLOT(P_C0 + i, i, top);
        for (i = 0; i < 4; i++) SLOT(P_F0 + i, 4 + i, top);
    } else {
        for (i = 0; i < 8; i++) SLOT(P_F0 + i, i, top);
        SLOT(P_STOCK, 9, top);
    }
    for (i = 0; i < n; i++) SLOT(P_T0 + i, i, tabY);
#undef SLOT

    for (p = 0; p < NPILES; p++) {
        short len = b->len[p];
        if (!len || !L->hasSlot[p]) continue;
        if (IS_T(p)) {
            short down = ch * 13 / 100, up = ch * (b->kind == KIND_SPIDER ? 26 : 30) / 100;
            long sum = 0, f = 256, yy;
            short avail = BOARD_H - 4 - tabY - ch;
            for (i = 0; i < len - 1; i++) sum += b->up[b->cards[p][i]] ? up : down;
            if (sum > avail) { f = (long)avail * 256 / sum; if (f < 31) f = 31; }
            yy = (long)tabY * 256;
            for (i = 0; i < len; i++) {
                short c = b->cards[p][i];
                L->x[c] = L->slotX[p];
                L->y[c] = (short)(yy >> 8);
                yy += (long)(b->up[c] ? up : down) * f;
            }
        } else if (p == P_WASTE) {
            short fan = b->drawCount > 1 ? (len < 3 ? len : 3) : 1;
            for (i = 0; i < len; i++) {
                short c = b->cards[p][i], fromTop = len - 1 - i;
                L->x[c] = L->slotX[p] - (fromTop < fan ? fromTop * cw * 32 / 100 : 0);
                L->y[c] = L->slotY[p];
            }
        } else {
            for (i = 0; i < len; i++) { short c = b->cards[p][i]; L->x[c] = L->slotX[p]; L->y[c] = L->slotY[p]; }
        }
    }
}

