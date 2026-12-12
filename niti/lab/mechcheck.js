// Mechanics check: the stored solution must really use what the level is built around.
//  1. no empty action: every cut hits a live string, every hook release a hook that holds someone, the master thread
//     is still there when it is cut
//  2. signature: the mechanics the solution sets off (each hook by number, trampolines, gold strings, plates, balloons,
//     blades, fans, yanks, the master thread, water) are the ones stored in lab/mechbase.json
//  3. need: take any hook, trampoline, slide or gold string off the stage and the solution must fail, unless the
//     baseline lists it as spare (a decoy, or a thing that is there for the sparks)
// usage: node lab/mechcheck.js [ids] [--write]   (--write stores the current state as the baseline)
const fs = require('fs');
const C = require('../src/core.js');
const BASE = __dirname + '/mechbase.json';
function runSig(lv, sol) {
  const w = new C.World(lv, { cosmetic: false });
  const acts = sol.map((a) => ({ t: a[0], ids: a[1], done: false }));
  const sig = new Set(), empty = [];
  const maxT = lv.size ? 20 : 16;
  while (w.t < maxT) {
    for (const a of acts) if (!a.done && w.t >= a.t) {
      a.done = true;
      for (const id of a.ids) {
        if (typeof id === 'number') { const s = w.strings[id]; if (!s || !s.alive) empty.push(a.t + ':' + id); }
        else if (/^h\d+$/.test(id)) { const h = w.hooks[+id.slice(1)]; if (!h || h.state !== 'holding') empty.push(a.t + ':' + id); }
        else if (id === 'm') { if (!w.master || !w.master.alive) empty.push(a.t + ':m'); }
        w.cutAction(id);
      }
    }
    const before = w.hooks.map((h) => h.state);
    w.step();
    w.hooks.forEach((h, i) => { if (before[i] === 'ready' && h.state === 'holding') sig.add('hook' + i); });
    for (const e of w.events || []) {
      if (e.type === 'bounce') sig.add('pad' + e.pad);
      else if (e.type === 'thrown') sig.add('harp' + e.harp);
      else if (e.type === 'press') sig.add('press' + e.pl);
      else if (e.type === 'popped') sig.add('pop' + e.weight);
      else if (e.type === 'fan') sig.add('fan' + e.id);
      else if (e.type === 'yank') sig.add('yank' + e.rig);
      else if (e.type === 'hoop') sig.add('hoop' + e.id);
      else if (e.type === 'grip') sig.add('grip' + e.id);
      else if (e.type === 'knock') sig.add('knock' + e.id);
      else if (e.type === 'leak') sig.add('leak' + e.weight);
      else if (['blade', 'master', 'gate', 'splash', 'load', 'harden', 'wing'].includes(e.type)) sig.add(e.type);
    }
    if (w.events) w.events.length = 0;
    if (w.status === 'lost' || w.status === 'won') break;
    if (w.allSafe() && acts.every((a) => a.done)) break;
  }
  if ((w.curtains || []).some((c) => c.g > 0.5)) sig.add('curtain');
  // a sandbag that has lost a good part of its sand on the way
  (w.weights || []).forEach((q, k) => { if (q.sand && q.m0 - q.m > 2) sig.add('sand' + k); });
  return { safe: w.allSafe(), sig: [...sig].sort().join(' '), empty };
}
const far = 5000;
// every hook, trampoline, slide and gold string, each with a function that takes it off the stage
function parts(lv) {
  const out = [];
  (lv.hooks || []).forEach((h, k) => { if (Array.isArray(h)) out.push(['h' + k, (c) => { const q = c.hooks[k]; q[0] += far; q[1] += far; if (q[2] != null) { q[2] += far; q[3] += far; } }]); });
  (lv.platforms || []).forEach((p, k) => {
    const f = p.slice(4).filter((v) => typeof v === 'string').join(' ');
    if (/pad|slide/.test(f)) out.push([(/pad/.test(f) ? 'pad' : 'slide') + k, (c) => { const q = c.platforms[k]; q[0] += far; q[2] += far; q[1] += far; q[3] += far; }]);
  });
  (lv.harps || []).forEach((h, k) => out.push(['harp' + k, (c) => { const q = c.harps[k]; q.x1 += far; q.x2 += far; q.y1 += far; q.y2 += far; }]));
  // the new things: a hoop, a skittle, an open hand, the wings, the sand in a bag
  (lv.hoops || []).forEach((h, k) => out.push(['hoop' + k, (c) => { c.hoops[k].x += far; c.hoops[k].y += far; }]));
  (lv.pins || []).forEach((q, k) => out.push(['pin' + k, (c) => { c.pins[k].x += far; c.pins[k].y += far; }]));
  (lv.puppets || []).forEach((p, k) => { if (p.palm) out.push(['palm' + k, (c) => { delete c.puppets[k].palm; }]); });
  if (lv.wings) out.push(['wings', (c) => { delete c.wings; }]);
  (lv.weights || []).forEach((q, k) => { if (q && q.sand) out.push(['sand' + k, (c) => { c.weights[k].sand = 0; }]); });
  return out;
}
function inspect(lv) {
  const r = runSig(lv, lv.solution);
  const spare = [];
  for (const [name, off] of parts(lv)) {
    const c = JSON.parse(JSON.stringify(lv)); off(c);
    let ok = false;
    try { ok = runSig(c, c.solution).safe; } catch (e) { ok = false; }
    if (ok) spare.push(name);
  }
  return { safe: r.safe, sig: r.sig, empty: r.empty, spare };
}
function check(levels, base) {
  const bad = [];
  for (const lv of levels) {
    const r = inspect(lv), b = base[lv.id];
    const why = [];
    if (r.empty.length) why.push('empty action ' + r.empty.join(','));
    if (!b) why.push('no baseline');
    else {
      if (b.sig !== r.sig) why.push('mechanics changed: was [' + b.sig + '] now [' + r.sig + ']');
      const extra = r.spare.filter((s) => !b.spare.includes(s));
      if (extra.length) why.push('not needed any more: ' + extra.join(','));
    }
    if (why.length) bad.push({ id: lv.id, why: why.join('; ') });
  }
  return bad;
}
module.exports = { runSig, inspect, check, parts };
if (require.main === module) {
  const L = require(process.env.LEVELS || '../src/levels.js');
  const ids = process.argv.slice(2).find((a) => !a.startsWith('--'));
  const pick = ids ? L.filter((l) => ids.split(',').includes(l.id)) : L;
  const base = fs.existsSync(BASE) ? JSON.parse(fs.readFileSync(BASE)) : {};
  if (process.argv.includes('--write')) {
    for (const lv of pick) { const r = inspect(lv); base[lv.id] = { sig: r.sig, spare: r.spare }; if (r.empty.length || r.spare.length) console.log(lv.id, 'empty:', r.empty.join(',') || '-', 'spare:', r.spare.join(',') || '-'); }
    fs.writeFileSync(BASE, JSON.stringify(base, null, 0).replace(/\},"/g, '},\n"'));
    console.log('baseline written for', pick.length, 'levels');
  } else {
    const bad = check(pick, base);
    for (const b of bad) console.log('BAD', b.id, b.why);
    console.log(pick.length, 'levels,', bad.length, 'with mechanics problems');
    process.exitCode = bad.length ? 1 : 0;
  }
}
