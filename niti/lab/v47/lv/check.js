// one new level, every check: the solution (with all sparks), the window of each action, the layout, the mechanics it
// sets off and the parts it needs, and how often random tries of the same shape win
// usage: node check.js level.json [--fast] [--tries N]
const fs = require('fs'), path = require('path');
const C = require('../../../src/core.js');
const F = require('../../v46/fix/fixlib.js');
const M = require('../../mechcheck.js');
const Lay = require('../../layout.js');
const lv = JSON.parse(fs.readFileSync(process.argv[2], 'utf8'));
const fast = process.argv.includes('--fast');
const ti = process.argv.indexOf('--tries'), tries = ti > 0 ? +process.argv[ti + 1] : 300;
const T = lv.size ? 18 : 16;
const r = C.simulate(lv, lv.solution, { maxT: T });
console.log(lv.id, lv.name, '| solution:', r.status, r.sparks + '/' + r.of);
const lay = Lay.check(lv);
console.log('layout:', lay.length ? lay.map((x) => x.a + '~' + x.b + ' ' + x.gap + '/' + x.need).join('  ') : 'ok');
const ins = M.inspect(lv);
console.log('mechanics:', ins.sig || '-', '| spare parts:', ins.spare.join(',') || '-', ins.empty.length ? '| EMPTY ' + ins.empty.join(',') : '');
if (!fast) {
  const ws = lv.solution.map((a, k) => F.windowR(lv, lv.solution, k));
  console.log('windows:', ws.map((w, k) => (w ? lv.solution[k][1].join('+') + ' ' + w.lo + '..' + w.hi + ' (' + w.w + ')' : 'FAIL')).join('  '));
  const m = Math.min(...ws.map((w) => (w ? w.w : 0)));
  // the same windows when every spark must be taken as well
  const full = (sol) => { const q = C.simulate(lv, sol, { maxT: T }); return q.status === 'safe' && q.sparks === q.of; };
  const wsp = lv.solution.map((a, k) => {
    const t0 = a[0], prev = k ? lv.solution[k - 1][0] : 0, step = 0.02;
    const test = (t) => full(lv.solution.map((b, j) => (j === k ? [t, b[1]] : b))) || full(lv.solution.map((b, j) => (j >= k ? [+(b[0] + t - t0).toFixed(3), b[1]] : b)));
    if (!test(t0)) return null;
    let lo = t0, hi = t0;
    for (let t = t0 - step; t >= Math.max(prev + 0.01, t0 - 1.2); t -= step) { if (test(t)) lo = t; else break; }
    for (let t = t0 + step; t <= t0 + 1.2; t += step) { if (test(t)) hi = t; else break; }
    return { lo: +lo.toFixed(2), hi: +hi.toFixed(2), w: +(hi - lo + step).toFixed(2) };
  });
  console.log('windows with all sparks:', wsp.map((w, k) => (w ? lv.solution[k][1].join('+') + ' ' + w.lo + '..' + w.hi + ' (' + w.w + ')' : 'FAIL')).join('  '));
  console.log('win label:', lv.solution.length === 1 && m >= 1.2 ? 'any time' : m >= 1.2 ? 'wide' : m.toFixed(2) + ' s');
  // random tries: the same number of actions, each a random id from those the solution uses (or any string), at a random time
  const ids = [...new Set(lv.solution.flatMap((a) => a[1]))];
  const pool = [...new Set(ids.concat(lv.strings.map((s, i) => i)))];
  let won = 0, allSp = 0;
  let seed = 7;
  const rnd = () => { seed = (seed * 16807) % 2147483647; return seed / 2147483647; };
  const tEnd = Math.max(...lv.solution.map((a) => a[0])) + 1.5;
  for (let n = 0; n < tries; n++) {
    const sol = lv.solution.map((a) => [+(rnd() * tEnd).toFixed(2), a[1].map(() => pool[Math.floor(rnd() * pool.length)])]).sort((a, b) => a[0] - b[0]);
    const q = C.simulate(lv, sol, { maxT: T });
    if (q.status === 'safe') { won++; if (q.sparks === q.of) allSp++; }
  }
  console.log('random tries:', tries, 'won', (100 * won / tries).toFixed(1) + '%', 'with all sparks', (100 * allSp / tries).toFixed(1) + '%');
}
