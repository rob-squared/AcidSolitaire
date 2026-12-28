/* Plays games with hints/auto-moves and prints each step, to compare with engine_test.js. */
#include <stdio.h>
#include <stdlib.h>
#include "../src/engine.h"
static const char *pn(int p){static char bb[4][8]; static int k; char *b=bb[k++&3]; if(p==P_STOCK)return "s"; if(p==P_WASTE)return "w";
 if(IS_F(p)){sprintf(b,"f%d",p-P_F0);return b;} if(IS_T(p)){sprintf(b,"t%d",p-P_T0);return b;} sprintf(b,"c%d",p-P_C0);return b;}
static void dump(Board*b){ int p,i; for(p=0;p<NPILES;p++){ if(!b->len[p])continue; printf("%s:",pn(p)); for(i=0;i<b->len[p];i++){int c=b->cards[p][i]; printf("%d%c%d,",b->rank[c],"cdhs"[b->suit[c]],b->up[c]);} printf(" ");} printf("\n");}
int main(int argc,char**argv){ (void)argc; int kind=atoi(argv[1]); long g=atol(argv[2]); int dc=atoi(argv[3]), ss=atoi(argv[4]); Board b; GMove m; int step;
 Deal(&b,kind,g,dc,ss); dump(&b);
 for(step=0;step<300;step++){
   int u=UsefulMoveCount(&b);
   while(NextAutoMove(&b,&m)){ Apply(&b,&m); }
   while(WantsAutoFlip(&b)){ AutoFlip(&b); while(NextAutoMove(&b,&m)) Apply(&b,&m); }
   if(IsWon(&b)){printf("won\n");break;}
   if(BestHint(&b,&m)){ printf("u%d hint %s %d %s\n",u,pn(m.from),m.index,pn(m.to)); Apply(&b,&m);}
   else { int r=TapStock(&b); printf("u%d stock %d\n",u,r); if(r!=STOCK_DEALT&&r!=STOCK_RECYCLED) break; }
   if(step%7==0){ GMove sm; int t; for(t=P_T0;t<P_T0+b.nTab;t++) if(b.len[t]&&SmartMove(&b,t,b.len[t]-1,&sm)) printf("smart %s %d %s\n",pn(sm.from),sm.index,pn(sm.to)); }
   dump(&b);
 }
 { Snap s; Board c; PackBoard(&b,&s); if(!UnpackBoard(&s,&c)) printf("unpack failed\n"); else { int p,i,bad=0; for(p=0;p<NPILES;p++){ if(c.len[p]!=b.len[p])bad=1; for(i=0;i<b.len[p];i++) if(c.cards[p][i]!=b.cards[p][i]) bad=1;} printf(bad?"snap bad\n":"snap ok\n"); } }
 return 0; }
