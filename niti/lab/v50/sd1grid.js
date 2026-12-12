// sd1 Hourglass without the porcelain puppet (v50). A drop from high up no longer breaks her, so the door goes under a low
// roof: only once the sand has run out and she swings low can she pass beneath it. For each variant: wins with the rope cut
// before 3.8 s (should be none), the releases after it that save her with all three sparks, and how close the pulley
// rope comes to the roof's left end (a positive gap: the rope never crosses it).
// usage: node lab/v50/sd1grid.js [--pick]   (--pick: only the variant that went into the game, printed as a level)
const C = require('../../src/core.js');
const base = JSON.parse(require('fs').readFileSync(__dirname + '/lv/sd1-v49.json', 'utf8'));
delete base.puppets[0].fragile;
const RH = C.idx.RH;
function make(o) {
  const lv = JSON.parse(JSON.stringify(base));
  lv.platforms[1] = [o.x1, 650, 290, 650, 'door'];
  lv.platforms.push([o.awX, o.awY, 300, o.awY]);
  return lv;
}
function run(lv, sol, o) {
  const w = new C.World(lv, { cosmetic: false });
  const acts = sol.map((a) => ({ t: a[0], ids: a[1], done: false }));
  let near = 1e9, cut = false;
  while (w.t < 15) {
    for (const a of acts) if (!a.done && w.t >= a.t) { a.done = true; for (const id of a.ids) { w.cutAction(id); if (id === 0) cut = true; } }
    w.step();
    if (!cut) {
      const P = w.puppets[0], hx = P.x[RH], hy = P.y[RH];
      if (hy > o.awY) near = Math.min(near, o.awX - (150 + (hx - 150) * (o.awY - 110) / (hy - 110)));
    }
    if (w.status === 'lost' || w.status === 'won') break;
    if (w.allSafe() && acts.every((a) => a.done)) break;
  }
  return { safe: w.allSafe(), sparks: w.sparks.filter((s) => s.taken).length, near };
}
const PICK = { x1: 205, awX: 212, awY: 490 };
const grid = [];
if (process.argv.includes('--pick')) grid.push(PICK);
else for (const x1 of [195, 205, 215]) for (const awX of [212, 218, 224]) for (const awY of [440, 465, 490]) grid.push({ x1, awX, awY });
for (const o of grid) {
  const lv = make(o);
  const early = [], late = []; let near = 1e9;
  for (let a = 0.1; a <= 1.21; a += 0.3) for (let t = 0.6; t <= 7.01; t += 0.1) {
    if (t <= a + 0.05) continue;
    const r = run(lv, [[+a.toFixed(2), [1]], [+t.toFixed(2), [0]]], o);
    near = Math.min(near, r.near);
    if (!r.safe) continue;
    if (t < 3.8) early.push(a.toFixed(1) + '/' + t.toFixed(1) + '/' + r.sparks); else if (r.sparks === 3) late.push(+t.toFixed(1));
  }
  console.log(JSON.stringify(o), '| early', early.length, early.slice(0, 4).join(' '), '| late, 3 sparks', late.length,
    late.length ? Math.min(...late) + '..' + Math.max(...late) : '', '| rope gap', near > 1e8 ? 'never below the roof' : near.toFixed(0));
  if (process.argv.includes('--pick')) console.log(JSON.stringify(lv.platforms));
}
