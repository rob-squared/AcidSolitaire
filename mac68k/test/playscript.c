/* Plays a game by following hints (like engine_test) and prints the mouse actions that make the same
   moves in the running app: "drag x1 y1 x2 y2 autos" or "click x y autos" in screen coordinates. */
#include <stdio.h>
#include <stdlib.h>
#include "../src/engine.h"
#include "../src/layout.h"
int main(int argc, char **argv)
{
    int kind = atoi(argv[1]); long g = atol(argv[2]); int dc = atoi(argv[3]), ss = atoi(argv[4]);
    int ox = atoi(argv[5]), oy = atoi(argv[6]), step;
    Board b; GMove m; Layout L;
    (void)argc;
    Deal(&b, kind, g, dc, ss);
    for (step = 0; step < 400; step++) {
        int autos = 0;
        while (1) {   /* what the app does by itself after each move */
            if (NextAutoMove(&b, &m)) { Apply(&b, &m); autos++; continue; }
            if (WantsAutoFlip(&b)) { AutoFlip(&b); autos++; continue; }
            break;
        }
        if (step) printf(" %d\n", autos);
        if (IsWon(&b)) { printf("won\n"); return 0; }
        ComputeLayout(&b, &L);
        if (BestHint(&b, &m)) {
            short id = b.cards[m.from][m.index], top = PileTop(&b, m.to);
            int x1 = L.x[id] + L.cw / 2, y1 = L.y[id] + 8;
            int x2 = (top >= 0 ? L.x[top] : L.slotX[m.to]) + L.cw / 2;
            int y2 = (top >= 0 ? L.y[top] : L.slotY[m.to]) + L.ch / 3;
            printf("drag %d %d %d %d", x1 + ox, y1 + oy, x2 + ox, y2 + oy);
            Apply(&b, &m);
        } else {
            int r;
            printf("click %d %d", L.slotX[P_STOCK] + L.cw / 2 + ox, L.slotY[P_STOCK] + L.ch / 2 + oy);
            r = TapStock(&b);
            if (r != STOCK_DEALT && r != STOCK_RECYCLED) { printf(" 0\nstuck\n"); return 1; }
        }
    }
    printf(" 0\nlimit\n");
    return 1;
}
