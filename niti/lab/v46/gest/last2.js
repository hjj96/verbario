// refine 'release-moving': what she was hanging from when let go (pendulum = a fixed or moving anchor above her)
const fs = require('fs');
const rows = JSON.parse(fs.readFileSync(__dirname + '/last.json', 'utf8'));
const src = fs.readFileSync(__dirname + '/../../../src/levels.js', 'utf8').split('\n').map((l) => l.trim()).filter((l) => l.startsWith('{"'));
const L = {}; src.forEach((l) => { const o = JSON.parse(l.replace(/,$/, '')); L[o.id] = o; });
const out = []; let pend = 0;
for (const r of rows) {
  const lv = L[r.id]; let kind = r.last;
  if (/release-moving/.test(r.last)) {
    const ids = lv.solution[lv.solution.length - 1][1];
    const kinds = ids.map((id) => {
      if (typeof id === 'string' && id[0] === 'h') {
        const h = lv.hooks[+id.slice(1)];
        return Array.isArray(h) && h.length >= 6 ? 'rubber-hook' : 'hook';
      }
      const s = lv.strings[id];
      if (!s) return '?';
      if (s.pul) return 'pulley';
      if (s.elastic) return 'elastic';
      if (s.w != null) { const w = lv.weights[s.w]; return w && w.lift ? 'balloon' : 'bag-tie'; }
      if (s.k != null) return 'trapeze';
      if (s.rig != null) return 'rig';
      return 'bar';
    });
    kind = kinds.join('+');
  }
  const p = /^(bar|rig|hook|trapeze)(\+(bar|rig|hook|trapeze))*$/.test(kind);
  if (p) pend++;
  out.push({ id: r.id, ch: r.ch, last: r.last, kind, p });
}
const by = {}; for (const r of out.filter((r) => /release-moving/.test(r.last))) (by[r.ch] = by[r.ch] || []).push((r.p ? '*' : '') + r.id + '[' + r.kind + ']');
for (const c in by) console.log('ch' + c, by[c].join(' '));
console.log('true pendulum endings', pend, 'of', out.length, '; release-moving total', out.filter((r) => /release-moving/.test(r.last)).length);
fs.writeFileSync(__dirname + '/last2.json', JSON.stringify(out));
