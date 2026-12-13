// export-levels.js — writes the levels of src/levels.js as JSON for the native app (NitiCore's levels.json).
// JSON.stringify writes every number as its shortest round trip, so the app reads back exactly the same doubles.
// usage: node native/tools/export-levels.js
const fs = require('fs'), path = require('path');
const L = require(path.join(__dirname, '../../src/levels.js'));
const out = path.join(__dirname, '../NitiCore/Sources/NitiCore/Resources/levels.json');
const text = JSON.stringify(L);
// the levels must be plain data: what JSON cannot carry would be lost on the way
const back = JSON.parse(text);
(function same(a, b, at) {
  if (typeof a === 'number' && !Number.isFinite(a)) throw new Error('not JSON at ' + at + ': ' + a);
  if (a === undefined || typeof a === 'function') throw new Error('not JSON at ' + at);
  if (a && typeof a === 'object') {
    if (Object.keys(a).length !== Object.keys(b).length) throw new Error('lost a key at ' + at);
    for (const k of Object.keys(a)) same(a[k], b[k], at + '.' + k);
  } else if (!Object.is(a, b)) throw new Error('changed at ' + at);
})(L, back, 'levels');
fs.writeFileSync(out, text + '\n');
console.log(L.length, 'levels,', text.length, 'bytes ->', path.relative(process.cwd(), out));
