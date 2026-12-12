// put repaired levels into src/levels.js (one JSON object per line), keeping order; recompute the window label from the
// reactive windows. usage: node integrate.js file1.json [file2.json ...] [--label]
const fs = require('fs'), path = require('path');
const SRC = path.join(__dirname, '../../../src/levels.js');
const BAK = path.join(__dirname, '../../../src/levels.before-v46.js');
if (!fs.existsSync(BAK)) { fs.copyFileSync(SRC, BAK); console.log('backup', path.basename(BAK)); }
const files = process.argv.slice(2).filter((a) => !a.startsWith('--'));
const relabel = process.argv.includes('--label');
let F = null;
const lines = fs.readFileSync(SRC, 'utf8').split('\n');
for (const f of files) {
  const lv = JSON.parse(fs.readFileSync(path.resolve(f), 'utf8'));
  const i = lines.findIndex((s) => { const t = s.trim(); if (!t.startsWith('{"')) return false; try { return JSON.parse(t.replace(/,$/, '')).id === lv.id; } catch (e) { return false; } });
  if (i < 0) { console.log('NOT FOUND', lv.id); process.exitCode = 1; continue; }
  if (relabel) {
    F = F || require('./fixlib.js');
    const ws = lv.solution.map((a, k) => F.windowR(lv, lv.solution, k));
    if (ws.some((w) => !w)) { console.log('FAILS', lv.id); process.exitCode = 1; continue; }
    const m = Math.min(...ws.map((w) => w.w));
    lv.win = lv.solution.length === 1 && m >= 1.2 ? 'any time' : m >= 1.2 ? 'wide' : m.toFixed(2) + ' s';
  }
  // keep the key order of the old line where keys exist, new keys after
  const old = JSON.parse(lines[i].trim().replace(/,$/, ''));
  const out = {};
  for (const k of Object.keys(old)) if (k in lv) out[k] = lv[k];
  for (const k of Object.keys(lv)) if (!(k in out)) out[k] = lv[k];
  const indent = lines[i].match(/^\s*/)[0];
  const comma = lines[i].trimEnd().endsWith(',') ? ',' : '';
  lines[i] = indent + JSON.stringify(out) + comma;
  console.log('put', lv.id, 'win', out.win, 'dropped keys:', Object.keys(old).filter((k) => !(k in lv)).join(',') || '-');
}
fs.writeFileSync(SRC, lines.join('\n'));
