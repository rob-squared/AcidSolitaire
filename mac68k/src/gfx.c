/* Layout and drawing. Everything is drawn in 256 colours (the standard Macintosh palette) into offscreen
   buffers with our own blitter, then copied to the window in one CopyBits, so it stays quick on a 68030/68040
   and never flickers. Works whatever the monitor is set to (CopyBits converts).

   Three buffers, all the size of the window:
     back    - the background picture
     board   - background + every card that isn't moving
     compose - board + whatever is on top (moving cards, hint outlines, status bar, overlays) */
#include <string.h>
#include "app.h"

typedef struct { GWorldPtr gw; unsigned char *base; long rb; } Surf;
static Surf sBack, sBoard, sComp;

typedef struct {
    short id, cw, ch, w, h;
    unsigned char *pix;           /* w*h palette indices */
    unsigned char *mask;          /* 1 bit per pixel, mrb bytes per row */
    short mrb;
    short *x0, *x1;               /* per cell, per row: opaque span */
    unsigned char solid[65];      /* cell rows are one unbroken span */
} Sheet;
static Sheet sSheet;
static unsigned char sDimLUT[256];
static short sCurBackground = -1;

#define CELL_BACK 52
#define CELL_SLOT_GREEN 57
#define CELL_SLOT_YELLOW 58
#define CELL_SLOT_EMPTY 59
#define CELL_SLOT_RECYCLE 60

/* ---------------------------------------------------------------- helpers */
static const unsigned char *Unpack(const unsigned char *src, unsigned char *dst, long n)
{
    while (n > 0) {
        signed char c = (signed char)*src++;
        if (c >= 0) {
            long k = c + 1;
            if (k > n) k = n;
            memcpy(dst, src, k); src += c + 1; dst += k; n -= k;
        } else if (c != -128) {
            long k = 1 - c;
            if (k > n) k = n;
            memset(dst, *src++, k); dst += k; n -= k;
        }
    }
    return src;
}

static int MakeSurf(Surf *s, short h)
{
    Rect r;
    PixMapHandle pm;
    SetRect(&r, 0, 0, WIN_W, h);
    if (NewGWorld(&s->gw, 8, &r, NULL, NULL, 0) != noErr || !s->gw) {
        if (NewGWorld(&s->gw, 8, &r, NULL, NULL, useTempMem) != noErr || !s->gw) return 0;
    }
    pm = GetGWorldPixMap(s->gw);
    LockPixels(pm);
    s->base = (unsigned char *)GetPixBaseAddr(pm);
    s->rb = AcidRowBytes(pm);
    return 1;
}

static void PaletteRGB(short i, short *r, short *g, short *b)
{
    static const unsigned char ramp[10] = { 0xEE, 0xDD, 0xBB, 0xAA, 0x88, 0x77, 0x55, 0x44, 0x22, 0x11 };
    if (i < 215) { *r = 255 - (i / 36) * 51; *g = 255 - (i / 6 % 6) * 51; *b = 255 - (i % 6) * 51; }
    else if (i < 225) { *r = ramp[i - 215]; *g = *b = 0; }
    else if (i < 235) { *g = ramp[i - 225]; *r = *b = 0; }
    else if (i < 245) { *b = ramp[i - 235]; *r = *g = 0; }
    else if (i < 255) { *r = *g = *b = ramp[i - 245]; }
    else { *r = *g = *b = 0; }
}

static void BuildDimLUT(void)
{
    short i, j;
    for (i = 0; i < 256; i++) {
        short r, g, b, best = 255;
        long bestD = 0x7FFFFFFFL;
        PaletteRGB(i, &r, &g, &b);
        r = r * 35 / 100; g = g * 35 / 100; b = b * 35 / 100;
        for (j = 0; j < 256; j++) {
            short r2, g2, b2;
            long d;
            PaletteRGB(j, &r2, &g2, &b2);
            d = (long)(r - r2) * (r - r2) + (long)(g - g2) * (g - g2) + (long)(b - b2) * (b - b2);
            if (d < bestD) { bestD = d; best = j; }
        }
        sDimLUT[i] = (unsigned char)best;
    }
}

/* ---------------------------------------------------------------- card sheets */
static void FreeSheet(void)
{
    if (sSheet.pix) DisposePtr((Ptr)sSheet.pix);
    if (sSheet.mask) DisposePtr((Ptr)sSheet.mask);
    if (sSheet.x0) DisposePtr((Ptr)sSheet.x0);
    if (sSheet.x1) DisposePtr((Ptr)sSheet.x1);
    memset(&sSheet, 0, sizeof sSheet);
}

static int LoadSheet(short id)
{
    Handle h, m;
    const unsigned char *src;
    short y, cell;
    if (sSheet.id == id) return 1;
    FreeSheet();
    h = GetResource('CSHT', id);
    m = GetResource('CMSK', id);
    if (!h || !m) return 0;
    HLock(h); HLock(m);
    src = (const unsigned char *)*h;
    sSheet.w = (short)((src[0] << 8) | src[1]);
    sSheet.h = (short)((src[2] << 8) | src[3]);
    sSheet.cw = sSheet.w / 13;
    sSheet.ch = sSheet.h / 5;
    sSheet.mrb = (short)((((unsigned char *)*m)[4] << 8) | ((unsigned char *)*m)[5]);
    sSheet.pix = (unsigned char *)NewPtr((long)sSheet.w * sSheet.h);
    sSheet.mask = (unsigned char *)NewPtr((long)sSheet.mrb * sSheet.h);
    sSheet.x0 = (short *)NewPtr(65L * sSheet.ch * sizeof(short));
    sSheet.x1 = (short *)NewPtr(65L * sSheet.ch * sizeof(short));
    if (!sSheet.pix || !sSheet.mask || !sSheet.x0 || !sSheet.x1) { HUnlock(h); HUnlock(m); FreeSheet(); return 0; }
    src += 4;
    for (y = 0; y < sSheet.h; y++) src = Unpack(src, sSheet.pix + (long)y * sSheet.w, sSheet.w);
    BlockMoveData(*m + 6, (Ptr)sSheet.mask, (long)sSheet.mrb * sSheet.h);
    HUnlock(h); HUnlock(m);
    ReleaseResource(h); ReleaseResource(m);

    /* Opaque span of every row of every cell; "solid" cells can be copied a row at a time. */
    for (cell = 0; cell < 65; cell++) {
        short cx = (cell % 13) * sSheet.cw, cy = (cell / 13) * sSheet.ch;
        int solid = 1;
        for (y = 0; y < sSheet.ch; y++) {
            const unsigned char *mrow = sSheet.mask + (long)(cy + y) * sSheet.mrb;
            short x, a = -1, b = -1, gaps = 0;
            for (x = 0; x < sSheet.cw; x++) {
                short bx = cx + x;
                if (mrow[bx >> 3] & (0x80 >> (bx & 7))) { if (a < 0) a = x; else if (b != x) gaps = 1; b = x + 1; }
            }
            if (a < 0) a = b = 0;
            if (gaps) solid = 0;
            sSheet.x0[cell * sSheet.ch + y] = a;
            sSheet.x1[cell * sSheet.ch + y] = b;
        }
        sSheet.solid[cell] = (unsigned char)solid;
    }
    sSheet.id = id;
    return 1;
}

void GfxUseKind(short kind)
{
    LoadSheet((short)((kind == KIND_SPIDER ? 129 : 128) + (gSet.simpleCards ? 2 : 0)));
}

/* ---------------------------------------------------------------- setup */
int GfxInit(void)
{
    if (!MakeSurf(&sBack, BOARD_H) || !MakeSurf(&sBoard, BOARD_H) || !MakeSurf(&sComp, WIN_H)) return 0;
    BuildDimLUT();
    return 1;
}

GWorldPtr ComposeWorld(void) { return sComp.gw; }

static void UnpackInto(Surf *s, short resID, short maxH)
{
    Handle h = GetResource('BGND', resID);
    const unsigned char *src;
    short w, hh, y;
    if (!h) return;
    HLock(h);
    src = (const unsigned char *)*h;
    w = (short)((src[0] << 8) | src[1]);
    hh = (short)((src[2] << 8) | src[3]);
    src += 4;
    for (y = 0; y < hh && y < maxH; y++) src = Unpack(src, s->base + (long)y * s->rb, w);
    HUnlock(h);
    ReleaseResource(h);
}

void GfxLoadBackground(short index)
{
    if (index < 0 || index > 4) index = 0;
    if (index == sCurBackground) return;
    UnpackInto(&sBack, 128 + index, BOARD_H);
    sCurBackground = index;
}

void ComposeWinBackground(void)
{
    UnpackInto(&sComp, 140, WIN_H);
}

/* ---------------------------------------------------------------- blitting */
static void BlitCell(Surf *d, short cell, short x, short y, const Rect *clip)
{
    short cw = sSheet.cw, ch = sSheet.ch, top, bottom, left, right, ry;
    short sx = (cell % 13) * cw, sy = (cell / 13) * ch;
    const short *x0 = sSheet.x0 + cell * ch, *x1 = sSheet.x1 + cell * ch;
    if (!sSheet.pix) return;
    top = y > clip->top ? y : clip->top;
    bottom = y + ch < clip->bottom ? y + ch : clip->bottom;
    left = clip->left - x; if (left < 0) left = 0;
    right = clip->right - x; if (right > cw) right = cw;
    if (top >= bottom || left >= right) return;
    for (ry = top - y; ry < bottom - y; ry++) {
        const unsigned char *s = sSheet.pix + (long)(sy + ry) * sSheet.w + sx;
        unsigned char *o = d->base + (long)(y + ry) * d->rb + x;
        short a = x0[ry] > left ? x0[ry] : left, b = x1[ry] < right ? x1[ry] : right;
        if (a >= b) continue;
        if (sSheet.solid[cell]) {
            memcpy(o + a, s + a, b - a);
        } else {
            const unsigned char *mrow = sSheet.mask + (long)(sy + ry) * sSheet.mrb;
            short i;
            for (i = a; i < b; i++) {
                short bx = sx + i;
                if (mrow[bx >> 3] & (0x80 >> (bx & 7))) o[i] = s[i];
            }
        }
    }
}

static short CardCell(const Board *b, short id)
{
    if (!b->up[id]) return CELL_BACK + (gSet.cardBack >= 0 && gSet.cardBack < 5 ? gSet.cardBack : 0);
    return (b->rank[id] - 1) + b->suit[id] * 13;
}

/* ---------------------------------------------------------------- the board picture */
void RenderBoard(const Board *b, const Layout *L, const unsigned char *hidden)
{
    Rect clip;
    short y, p, i;
    SetRect(&clip, 0, 0, WIN_W, BOARD_H);
    for (y = 0; y < BOARD_H; y++) memcpy(sBoard.base + (long)y * sBoard.rb, sBack.base + (long)y * sBack.rb, WIN_W);
#define HID(c) (hidden && hidden[c])
    for (p = 0; p < NPILES; p++) {
        short len = b->len[p], from;
        if (!L->hasSlot[p]) continue;
        if (p == P_STOCK) {
            short k = StockStackCount(b), j;
            if (!len) {
                if (b->kind == KIND_SOLITAIRE)
                    BlitCell(&sBoard, b->len[P_WASTE] ? CELL_SLOT_RECYCLE : CELL_SLOT_EMPTY, L->slotX[p], L->slotY[p], &clip);
                continue;
            }
            for (j = 0; j < k; j++)
                BlitCell(&sBoard, CELL_BACK + gSet.cardBack, L->slotX[p] - (k - 1 - j) * 5, L->slotY[p], &clip);
            continue;
        }
        if (IS_T(p)) {
            int any = 0;
            for (i = 0; i < len; i++) if (!HID(b->cards[p][i])) any = 1;
            if (!any) BlitCell(&sBoard, CELL_SLOT_EMPTY, L->slotX[p], L->slotY[p], &clip);
            for (i = 0; i < len; i++) {
                short c = b->cards[p][i];
                if (!HID(c)) BlitCell(&sBoard, CardCell(b, c), L->x[c], L->y[c], &clip);
            }
            continue;
        }
        /* Foundations, cells and the waste: only the top few cards can show. */
        from = len - (p == P_WASTE ? 4 : 2);
        if (from < 0) from = 0;
        {
            int any = 0;
            for (i = 0; i < len; i++) if (!HID(b->cards[p][i])) any = 1;
            if (!any) {
                if (IS_F(p)) BlitCell(&sBoard, CELL_SLOT_GREEN, L->slotX[p], L->slotY[p], &clip);
                else if (IS_C(p)) BlitCell(&sBoard, CELL_SLOT_YELLOW, L->slotX[p], L->slotY[p], &clip);
                continue;
            }
            if (p != P_WASTE) {   /* draw the topmost visible card */
                for (i = len - 1; i >= 0; i--) if (!HID(b->cards[p][i])) break;
                from = i;
            }
        }
        for (i = from; i < len; i++) {
            short c = b->cards[p][i];
            if (!HID(c)) BlitCell(&sBoard, CardCell(b, c), L->x[c], L->y[c], &clip);
        }
    }
#undef HID
}

/* ---------------------------------------------------------------- composing */
static void ClipToBoard(const Rect *r, Rect *out)
{
    *out = *r;
    if (out->left < 0) out->left = 0;
    if (out->top < 0) out->top = 0;
    if (out->right > WIN_W) out->right = WIN_W;
    if (out->bottom > BOARD_H) out->bottom = BOARD_H;
}

void ComposeFromBoard(const Rect *r)
{
    Rect c;
    short y;
    ClipToBoard(r, &c);
    if (c.left >= c.right) return;
    for (y = c.top; y < c.bottom; y++)
        memcpy(sComp.base + (long)y * sComp.rb + c.left, sBoard.base + (long)y * sBoard.rb + c.left, c.right - c.left);
}

void ComposeCard(const Board *b, short id, short x, short y, const Rect *clip)
{
    Rect c;
    ClipToBoard(clip, &c);
    BlitCell(&sComp, CardCell(b, id), x, y, &c);
}

static void FillPix(const Rect *r, unsigned char colour)
{
    Rect c;
    short y;
    ClipToBoard(r, &c);
    if (c.left >= c.right) return;
    for (y = c.top; y < c.bottom; y++) memset(sComp.base + (long)y * sComp.rb + c.left, colour, c.right - c.left);
}

void ComposeFrame(const Rect *r, short t, unsigned char colour)
{
    Rect e;
    SetRect(&e, r->left, r->top, r->right, r->top + t); FillPix(&e, colour);
    SetRect(&e, r->left, r->bottom - t, r->right, r->bottom); FillPix(&e, colour);
    SetRect(&e, r->left, r->top + t, r->left + t, r->bottom - t); FillPix(&e, colour);
    SetRect(&e, r->right - t, r->top + t, r->right, r->bottom - t); FillPix(&e, colour);
}

void ComposeDim(const Rect *r)
{
    Rect c;
    short y, x;
    c = *r;
    if (c.left < 0) c.left = 0;
    if (c.top < 0) c.top = 0;
    if (c.right > WIN_W) c.right = WIN_W;
    if (c.bottom > WIN_H) c.bottom = WIN_H;
    for (y = c.top; y < c.bottom; y++) {
        unsigned char *o = sComp.base + (long)y * sComp.rb;
        for (x = c.left; x < c.right; x++) o[x] = sDimLUT[o[x]];
    }
}

void Present(const Rect *r)
{
    GrafPtr old;
    Rect c = *r;
    if (!gWin) return;
    if (c.left < 0) c.left = 0;
    if (c.top < 0) c.top = 0;
    if (c.right > WIN_W) c.right = WIN_W;
    if (c.bottom > WIN_H) c.bottom = WIN_H;
    if (c.left >= c.right || c.top >= c.bottom) return;
    GetPort(&old);
    AcidSetPortWindow(gWin);
    ForeColor(blackColor);
    BackColor(whiteColor);
#if ACID_CARBON
    CopyBits(GetPortBitMapForCopyBits((CGrafPtr)sComp.gw), GetPortBitMapForCopyBits(GetWindowPort(gWin)), &c, &c, srcCopy, NULL);
    QDFlushPortBuffer(GetWindowPort(gWin), NULL);   /* Mac OS X windows are buffered */
#else
    CopyBits((BitMap *)*GetGWorldPixMap(sComp.gw), &gWin->portBits, &c, &c, srcCopy, NULL);
#endif
    SetPort(old);
}

void PresentAll(void)
{
    Rect r;
    SetRect(&r, 0, 0, WIN_W, WIN_H);
    Present(&r);
}
