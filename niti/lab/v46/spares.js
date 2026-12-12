// for each level with baseline spare parts: take the spare parts away, drop the actions that used them, and see if it still wins
const F = require('./fix/fixlib.js'); const M = require('../mechcheck.js');
const base = require('../mechbase.json');
for (const [id, v] of Object.entries(base)) {
  if (!v.spare || !v.spare.length) continue;
  const lv = F.clone(F.byId(id)); if (!lv) continue;
  const parts = M.parts(lv).filter(([n]) => v.spare.includes(n));
  for (const [, off] of parts) off(lv);
  const used = new Set(v.spare.filter((n) => /^h\d+$/.test(n)));
  const sol = lv.solution.map((a) => [a[0], a[1].filter((x) => !used.has(x))]).filter((a) => a[1].length);
  const r = F.trun(lv, sol, lv.size ? 18 : 12);
  console.log(id.padEnd(5), 'spare', v.spare.join(','), '| without them:', r.safe ? 'WINS' : 'fails', r.all ? '(all sparks)' : '', '| acts', lv.solution.length, '->', sol.length, '|', F.byId(id).note.slice(0, 90));
}
