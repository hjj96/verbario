// every level's stored solution still wins with all sparks; every stored wrong try still fails;
// the solution still sets off the same mechanics and still needs the same parts (lab/mechcheck.js, lab/mechbase.json)
const C = require('../src/core.js'), L = require('../src/levels.js');
const M = require('./mechcheck.js');
let bad = 0;
for (const lv of L) {
  const r = C.simulate(lv, lv.solution, { maxT: 16 });
  const ok = r.status === 'safe' && r.sparks === r.of;
  let fl = '';
  for (const f of lv.fails || []) if (C.simulate(lv, f, { maxT: 16 }).status === 'safe') fl += ' fail-works';
  if (!ok || fl) { bad++; console.log('BAD', lv.id, lv.name, r.status, r.sparks + '/' + r.of, fl); }
}
const mech = M.check(L, JSON.parse(require('fs').readFileSync(__dirname + '/mechbase.json', 'utf8')));
for (const b of mech) console.log('MECH', b.id, b.why);
console.log(L.length, 'levels,', bad, 'bad,', mech.length, 'with mechanics problems');
process.exitCode = bad + mech.length ? 1 : 0;
