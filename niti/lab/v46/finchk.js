// standard battery for a finale candidate: win, time, windows (fixed and reactive), layout, random play, swipe, gaps
// usage: node finchk.js level.json
const fs = require('fs'); const F = require('./fix/fixlib.js');
const lv = JSON.parse(fs.readFileSync(process.argv[2], 'utf8'));
const sol = lv.solution, maxT = lv.size ? 18 : 12;
const r = F.trun(lv, sol, maxT);
const gaps = sol.map((a, k) => +(a[0] - (k ? sol[k - 1][0] : 0)).toFixed(2));
console.log(lv.id, 'all', r.all, 'safe', r.safe, 't', r.t.toFixed(2), 'gaps', JSON.stringify(gaps), 'layout', JSON.stringify(F.layout().check(lv)));
console.log('win', sol.map((a, k) => { const w = F.windowOf(lv, sol, k); return w ? w.w : null; }).join(' '), '| winR', sol.map((a, k) => { const w = F.windowR(lv, sol, k); return w ? w.w : null; }).join(' '));
console.log('rand', F.randRate(lv, 300, Math.min(8, sol[sol.length - 1][0] + 1.5)).toFixed(3), 'swipe', F.bigSwipe(lv));
