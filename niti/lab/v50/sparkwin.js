// every level: the window of each move when all sparks must be taken as well (the measure of lab/v47/lv/check.js), and
// where the solution sits in it. Prints the levels with a window under 0.1 s, or a window under 0.2 s whose solution
// lies within 0.03 s of its edge (one late frame and a spark is lost), and the narrowest windows overall.
// usage: node lab/v50/sparkwin.js [part nparts]   (parts: run several at once and read their lines together)
const C = require('../../src/core.js');
const L = require('../../src/levels.js');
const [part, np] = process.argv.length > 3 ? process.argv.slice(2, 4).map(Number) : [0, 1];
const mins = [];
let flagged = 0;
L.forEach((lv, i) => {
  if (i % np !== part) return;
  const T = lv.size ? 18 : 16;
  const full = (sol) => { const q = C.simulate(lv, sol, { maxT: T }); return q.status === 'safe' && q.sparks === q.of; };
  const ws = lv.solution.map((a, k) => {
    const t0 = a[0], prev = k ? lv.solution[k - 1][0] : 0, step = 0.02;
    const test = (t) => full(lv.solution.map((b, j) => (j === k ? [t, b[1]] : b))) || full(lv.solution.map((b, j) => (j >= k ? [+(b[0] + t - t0).toFixed(3), b[1]] : b)));
    if (!test(t0)) return null;
    let lo = t0, hi = t0;
    for (let t = t0 - step; t >= Math.max(prev + 0.01, t0 - 1.2); t -= step) { if (test(t)) lo = t; else break; }
    for (let t = t0 + step; t <= t0 + 1.2; t += step) { if (test(t)) hi = t; else break; }
    return { lo: +lo.toFixed(2), hi: +hi.toFixed(2), w: +(hi - lo + step).toFixed(2), t0 };
  });
  const m = Math.min(...ws.map((w) => (w ? w.w : 0)));
  mins.push(m);
  const edge = ws.some((w) => w && w.w < 0.2 && (w.t0 - w.lo < 0.03 || w.hi - w.t0 < 0.03));
  if (m < 0.1 || edge) {
    flagged++;
    console.log(String(i + 1).padStart(3), lv.id.padEnd(6), ws.map((w) => (w ? w.lo + '..' + w.hi + ' (' + w.w + ') at ' + w.t0 : 'FAIL')).join('  '));
  }
});
mins.sort((a, b) => a - b);
console.log('levels', mins.length, '| flagged', flagged, '| narrowest windows with all sparks:', mins.slice(0, 6).join(' '));
