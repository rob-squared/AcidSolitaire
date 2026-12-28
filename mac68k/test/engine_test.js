const E = require('../../web/js/engine.js');
const [kindN, g, dc, ss] = process.argv.slice(2).map(Number);
const kind = E.KIND_LIST[kindN];
const order = (b) => { const o = ['s','w']; b.foundations.forEach((_,i)=>o.push('f'+i)); b.tableau.forEach((_,i)=>o.push('t'+i)); b.cells.forEach((_,i)=>o.push('c'+i)); return o; };
const dump = (b) => { let s=''; const L={'s':0,'w':1}; const ps=[['s',b.stock],['w',b.waste]];
  b.foundations.forEach((f,i)=>ps.push(['f'+i,f])); b.tableau.forEach((t,i)=>ps.push(['t'+i,t])); b.cells.forEach((c,i)=>ps.push(['c'+i,c?[c]:[]]));
  for (const [n,cs] of ps) { if(!cs.length) continue; s+=n+':'; for (const c of cs) s+=c.rank+'cdhs'[c.suit]+(c.faceUp?1:0)+','; s+=' '; } console.log(s); };
let b = E.deal(kind, g, dc, ss); dump(b);
for (let step=0; step<300; step++) {
  const u = E.usefulMoveCount(b); let m;
  while ((m = E.nextAutoMove(b))) E.apply(b, m);
  while (E.wantsAutoFlip(b)) { E.autoFlip(b); while ((m = E.nextAutoMove(b))) E.apply(b, m); }
  if (E.isWon(b)) { console.log('won'); break; }
  m = E.bestHint(b);
  if (m) { console.log(`u${u} hint ${m.from} ${m.index} ${m.to}`); E.apply(b, m); }
  else { const r = E.tapStock(b); const code = {nothing:0,dealt:1,recycled:2,blocked:3}[r]; console.log(`u${u} stock ${code}`); if (r!=='dealt'&&r!=='recycled') break; }
  if (step%7===0) b.tableau.forEach((t,i)=>{ if(t.length){ const sm=E.smartMove(b,'t'+i,t.length-1); if(sm) console.log(`smart ${sm.from} ${sm.index} ${sm.to}`);} });
  dump(b);
}
console.log('snap ok');
