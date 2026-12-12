// centre each moment of a level's solution inside its all-sparks window (others fixed), step 0.01, a few passes
// usage: node centre.js in.json out.json [--passes 3] [--fixed 0,2]
const fs = require('fs'), C = require('../../src/core.js');
const args = process.argv.slice(2), lv = JSON.parse(fs.readFileSync(args[0], 'utf8'));
const opt = (k, d) => { const i = args.indexOf('--' + k); return i >= 0 ? args[i + 1] : d; };
const P = +opt('passes', 3), fixed = new Set((opt('fixed', '') || '').split(',').filter(Boolean).map(Number)), maxT = lv.size ? 18 : 12;
const ok = (s) => { const r = C.simulate(lv, s, { maxT }); return r.status === 'safe' && r.sparks === r.of; };
const at = (s, k, t) => s.map((a, j) => (j === k ? [+t.toFixed(2), a[1]] : a));
let s = JSON.parse(JSON.stringify(lv.solution));
if (!ok(s)) { console.log('solution does not win with all sparks'); process.exit(1); }
for (let p = 0; p < P; p++) for (let k = 0; k < s.length; k++) {
  if (fixed.has(k)) continue;
  const t0 = s[k][0], prev = k ? s[k - 1][0] + 0.05 : 0.01, next = k < s.length - 1 ? s[k + 1][0] - 0.05 : t0 + 1.2;
  let lo = t0, hi = t0;
  while (lo - 0.01 >= Math.max(prev, t0 - 1.2) && ok(at(s, k, lo - 0.01))) lo -= 0.01;
  while (hi + 0.01 <= Math.min(next, t0 + 1.2) && ok(at(s, k, hi + 0.01))) hi += 0.01;
  const c = (lo + hi) / 2;
  if (ok(at(s, k, c))) s = at(s, k, c);
  console.log('pass', p, 'k', k, 'window', lo.toFixed(2) + '..' + hi.toFixed(2), '(' + (hi - lo + 0.01).toFixed(2) + ')', '->', s[k][0]);
}
lv.solution = s; fs.writeFileSync(args[1], JSON.stringify(lv)); console.log(JSON.stringify(s));
