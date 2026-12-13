// jstrace.js — the web engine's own run of a level, step by step, as hashes of its whole state: the reference the
// native engine (NitiCore, `swift run nititrace`) is held to. Field for field the same list as Trace.swift.
// usage: node native/tools/jstrace.js <level index> <sol|fail:K|idle|fuzz:S> [--plain] [--dump N]
//        node native/tools/jstrace.js --all [--out DIR] [--digests FILE] [--fuzz N]
//   --all: every level and run (and N random players per level): --out writes one file each (for nititrace --ref),
//   --digests one line each with a hash of the whole trace (NitiCoreTests/Resources/web-traces.txt)
//   --plain: without the cosmetic loose ends (as simulate() runs); --dump N: the named fields of step N
//   fuzz:S: a random player (seed S) swipes, taps and pulls at random moments; odd seeds also play the solution
const path = require('path');
const C = require(path.join(__dirname, '../../src/core.js'));
const L = require(path.join(__dirname, '../../src/levels.js'));

const NULL = -12345.678;
const f64 = new Float64Array(1), u32 = new Uint32Array(f64.buffer);
function Sink(named) { this.h1 = 2166136261; this.h2 = 0x9747b28c; this.names = named ? [] : null; this.values = named ? [] : null; this.pre = ''; }
Sink.prototype.mix = function (v) {
  if (v === 0) v = 0;
  if (v !== v) { u32[0] = 0; u32[1] = 0x7ff80000; } else f64[0] = v;
  const lo = u32[0], hi = u32[1];
  this.h1 = Math.imul((this.h1 ^ lo) >>> 0, 16777619) >>> 0;
  this.h1 = Math.imul((this.h1 ^ hi) >>> 0, 16777619) >>> 0;
  let x = Math.imul((this.h2 ^ hi) >>> 0, 0x5bd1e995) >>> 0;
  x = (x ^ (x >>> 15)) >>> 0;
  x = Math.imul((x ^ lo) >>> 0, 0x5bd1e995) >>> 0;
  this.h2 = (x ^ (x >>> 13)) >>> 0;
};
Sink.prototype.mixStr = function (s) { for (let i = 0; i < s.length; i++) this.mix(s.charCodeAt(i)); };
Sink.prototype.put = function (lab, v) {
  if (v === true) v = 1; else if (v === false) v = 0; else if (v == null) v = NULL;
  this.mix(v);
  if (this.names) { this.names.push(this.pre + lab); this.values.push(v); }
};
Sink.prototype.arr = function (lab, a, n) { for (let i = 0; i < n; i++) this.put(lab + i, a[i]); };
Sink.prototype.hex = function () { return this.h1.toString(16).padStart(8, '0') + this.h2.toString(16).padStart(8, '0'); };

const MODE = { phys: 0, save: 1, gone: 2, lost: 3, cannon: 4 }, HOOK = { ready: 0, holding: 1, spent: 2 };
function traceState(w, f) {
  f.pre = '';
  f.put('t', w.t); f.put('n', w.n); f.put('status', w.status === 'play' ? 0 : w.status === 'won' ? 1 : 2); f.put('cuts', w.cuts);
  w.puppets.forEach((p, k) => {
    f.pre = 'p' + k + '.';
    f.put('mode', MODE[p.mode]);
    f.arr('x', p.x, 13); f.arr('y', p.y, 13); f.arr('px', p.px, 13); f.arr('py', p.py, 13);
    f.put('free', p.free); f.put('restT', p.restT); f.put('stuck', p.stuck); f.put('alpha', p.alpha); f.put('strain', p.strain);
    f.put('lastImpact', p.lastImpact); f.put('broken', p.broken); f.put('standX', p.standX); f.put('floorY', p.floorY);
    f.put('atX', p.atX); f.put('walked', p.walked); f.put('inT', p.inT); f.put('dir', p.dir); f.put('padT', p.padT == null ? 0 : p.padT);
    f.put('vcx', p.vcx); f.put('vcy', p.vcy); f.put('strainS', p.strainS == null ? -1 : p.strainS); f.put('hpx', p.hp ? p.hp[0] : null); f.put('hpy', p.hp ? p.hp[1] : null); f.put('inW', !!p.inW);
    for (let i = 0; i < 13; i++) { f.put('cn' + i, p.cn[i]); f.put('cpl' + i, p.cpl[i]); }
  });
  w.weights.forEach((x, k) => {
    f.pre = 'w' + k + '.';
    f.put('x', x.x); f.put('y', x.y); f.put('px', x.px); f.put('py', x.py); f.put('gone', x.gone); f.put('m', x.m); f.put('im', x.im);
    f.put('leak', x.leak); f.put('leakT', x.leakT); f.put('cn', x.cn); f.put('cpl', x.cpl); f.put('lastImpact', x.lastImpact); f.put('freed', !!x.freed); f.put('inW', !!x.inW);
  });
  w.planks.forEach((b, k) => {
    f.pre = 'b' + k + '.';
    f.put('ax', b.ax); f.put('ay', b.ay); f.put('bx', b.bx); f.put('by', b.by); f.put('pax', b.pax); f.put('pay', b.pay); f.put('pbx', b.pbx); f.put('pby', b.pby);
    f.put('ground', b.ground || 0); f.put('atLimit', !!b.atLimit); f.put('hitT', b.hitT);
  });
  w.platforms.forEach((pl, k) => {
    f.pre = 'pl' + k + '.';
    f.put('x1', pl.x1); f.put('y1', pl.y1); f.put('x2', pl.x2); f.put('y2', pl.y2); f.put('off', pl.off); f.put('pressed', pl.pressed);
    f.put('pressT', pl.pressT); f.put('r', pl.r); f.put('vx', pl.vx); f.put('vy', pl.vy); f.put('load', pl.load); f.put('lastLoad', pl.lastLoad);
    f.put('openT', pl.openT); f.put('hitT', pl.hitT);
    if (pl.hv) for (let i = 0; i < 4; i++) f.put('hv' + i, pl.hv[i]); else f.put('hv', null);
  });
  w.strings.forEach((s, k) => {
    f.pre = 's' + k + '.';
    f.put('alive', s.alive); f.put('len', s.len); f.put('Ax', s.A.t === 'a' ? s.A.x : null); f.put('Ay', s.A.t === 'a' ? s.A.y : null);
    f.put('t', s.t); f.put('cable', !!s.cable); f.put('hook', s.hook);
  });
  w.hooks.forEach((h, k) => {
    f.pre = 'h' + k + '.';
    f.put('state', HOOK[h.state]); f.put('sid', h.sid); f.put('x', h.x); f.put('y', h.y); f.put('ax', h.ax); f.put('ay', h.ay); f.put('t', h.t);
  });
  w.harps.forEach((h, k) => {
    f.pre = 'g' + k + '.';
    f.put('depth', h.depth); f.put('target', h.target); f.put('snap', h.snap); f.put('from', h.from); f.put('rel', h.rel); f.put('moving', h.moving); f.put('hitT', h.hitT);
  });
  w.handles.forEach((h, k) => { f.pre = 'r' + k + '.'; f.put('pull', h.pull); f.put('target', h.target); f.put('moving', h.moving); });
  w.rigs.forEach((r, k) => {
    f.pre = 'rig' + k + '.';
    const car = r.t === 'car';
    f.put('x', car ? r.x : null); f.put('target', car ? r.target : null); f.put('moving', car ? r.moving : null);
  });
  w.cannons.forEach((c, k) => {
    f.pre = 'c' + k + '.';
    f.put('ang', c.ang); f.put('target', c.target); f.put('load', c.load); f.put('loadT', c.loadT); f.put('fired', c.fired); f.put('cool', c.cool);
  });
  w.pools.forEach((q, k) => { f.pre = 'q' + k + '.'; f.put('y', q.y); });
  w.sparks.forEach((s, k) => { f.pre = 'sp' + k + '.'; f.put('taken', s.taken); f.put('t', s.t); });
  w.palms.forEach((q, k) => { f.pre = 'pm' + k + '.'; f.put('state', q.state === 'open' ? 0 : 1); f.put('sid', q.sid); f.put('t', q.t); });
  w.hoops.forEach((h, k) => { f.pre = 'o' + k + '.'; f.put('done', h.done); f.put('doneT', h.doneT); });
  w.fans.forEach((fn, k) => { f.pre = 'f' + k + '.'; f.put('on', fn.on); f.put('onT', fn.onT); });
  w.doors.forEach((d, k) => { f.pre = 'd' + k + '.'; f.put('x', d.x); f.put('y', d.y); });
  w.blades.forEach((b, k) => { f.pre = 'bl' + k + '.'; f.put('x1', b.x1); f.put('y1', b.y1); f.put('x2', b.x2); f.put('y2', b.y2); f.put('off', b.off); });
  f.pre = '';
  if (w.master) { f.put('master.alive', w.master.alive); f.put('master.t', w.master.t); }
  w.rigT0.forEach((v, k) => f.put('rigT0.' + k, v));
  for (const k of w.yanks || []) f.put('yankC.' + k, w.yankC[k]);
  if (w.cosmetic) {
    f.put('chains', w.chains.length);
    w.chains.forEach((c, k) => {
      f.pre = 'ch' + k + '.';
      f.put('n', c.n); f.put('alpha', c.alpha); f.put('fade', c.fade); f.put('pinA', !!c.pinA); f.put('pinB', !!c.pinB);
      f.arr('x', c.x, c.n); f.arr('y', c.y, c.n); f.arr('px', c.px, c.n); f.arr('py', c.py, c.n);
    });
  }
  f.pre = '';
}
function traceEvents(w, f) {
  for (const e of w.events) {
    f.mixStr(e.type);
    if (f.names) { f.names.push('event ' + e.type); f.values.push(0); }
    for (const k of Object.keys(e).filter((q) => q !== 'type').sort()) {
      f.mixStr(k);
      const v = e[k];
      if (typeof v === 'string') { f.mixStr(v); if (f.names) { f.names.push('  .' + k + '=' + v); f.values.push(0); } }
      else if (Array.isArray(v)) v.forEach((x, i) => f.put('  .' + k + i, x));
      else f.put('  .' + k, v);
    }
  }
}

// the dice of the random player: mulberry32, the same numbers as Dice in Trace.swift
function Dice(seed) { this.a = seed >>> 0; }
Dice.prototype.next = function () {
  this.a = (this.a + 0x6d2b79f5) >>> 0;
  let t = this.a;
  t = Math.imul(t ^ (t >>> 15), t | 1) >>> 0;
  t = (t ^ ((t + Math.imul(t ^ (t >>> 7), t | 61)) >>> 0)) >>> 0;
  return ((t ^ (t >>> 14)) >>> 0) / 4294967296;
};
Dice.prototype.int = function (n) { return Math.floor(this.next() * n); };
function seedOf(fz, id) {
  let h = (2166136261 ^ fz) >>> 0;
  for (let i = 0; i < id.length; i++) h = Math.imul(h ^ id.charCodeAt(i), 16777619) >>> 0;
  return h;
}
// every action the level itself knows (its solution and its wrong tries), in order
function vocabOf(lv) {
  const v = [];
  for (const a of lv.solution) for (const id of a[1]) v.push(id);
  for (const f of lv.fails || []) for (const a of f) for (const id of a[1]) v.push(id);
  return v;
}
// one random hand on the scene, as a player might: a swipe anywhere or across a live string, a tap on a string,
// one of the level's own actions, or a hand on a cannon, a carriage, a gold string or a ring
function fuzzAct(w, d, vocab) {
  const kinds = ['swipe', 'across', 'tap'];
  if (vocab.length) kinds.push('act');
  if (w.cannons.length) kinds.push('aim');
  if (w.cars) kinds.push('car');
  if (w.harps.length) kinds.push('harp', 'let');
  if (w.handles.length) kinds.push('ring');
  const kind = kinds[d.int(kinds.length)];
  if (kind === 'swipe') {
    const x = d.next() * w.W, y = d.next() * w.H, dx = (d.next() - 0.5) * 400, dy = (d.next() - 0.5) * 400;
    w.cutSegment(x, y, x + dx, y + dy);
  } else if (kind === 'across') {
    const live = w.strings.filter((s) => w.stringActive(s));
    if (!live.length) return;
    const pts = w.stringPath(live[d.int(live.length)], 18);
    const k = d.int(pts.length - 1), u = d.next();
    const x = pts[k][0] + (pts[k + 1][0] - pts[k][0]) * u, y = pts[k][1] + (pts[k + 1][1] - pts[k][1]) * u;
    const dx = (d.next() - 0.5) * 120, dy = (d.next() - 0.5) * 120;
    w.cutSegment(x - dx, y - dy, x + dx, y + dy);
  } else if (kind === 'tap') {
    const id = d.int(w.strings.length + 1);
    const frac = d.next() < 0.5 ? undefined : d.next();
    w.cutString(id, frac);
  } else if (kind === 'act') {
    w.cutAction(vocab[d.int(vocab.length)]);
  } else if (kind === 'aim') {
    const k = d.int(w.cannons.length), c = w.cannons[k];
    const px = c.x + (d.next() - 0.5) * 300, py = c.y + (d.next() - 0.5) * 300;
    w.setAim(k, C.aimFromPointer(c, px, py));
  } else if (kind === 'car') {
    const k = w.cars[d.int(w.cars.length)];
    w.setCar(k, d.next() * w.W);
  } else if (kind === 'harp') {
    const k = d.int(w.harps.length);
    w.setHarp(k, d.next() * 90);
  } else if (kind === 'let') {
    w.releaseHarp(d.int(w.harps.length));
  } else {
    const k = d.int(w.handles.length);
    w.setHandle(k, d.next() * 160 - 20);
  }
}

function traceLevel(lv, run, cosmetic, maxT, dumpAt) {
  const w = new C.World(lv, { cosmetic });
  const lines = [];
  const fz = run.startsWith('fuzz:') ? +run.split(':')[1] : null;
  const list = run === 'sol' || (fz != null && fz % 2 === 1) ? lv.solution : run === 'idle' || fz != null ? [] : lv.fails[+run.split(':')[1]];
  const acts = list.map((a) => ({ t: a[0], ids: a[1], done: false }));
  const dice = fz != null ? new Dice(seedOf(fz, lv.id)) : null, P = fz != null && fz % 2 === 1 ? 0.0025 : 0.005;
  const vocab = fz != null ? vocabOf(lv) : null;
  const record = (step) => {
    const named = dumpAt === step;
    const s = new Sink(named); traceState(w, s);
    const e = new Sink(named); traceEvents(w, e);
    w.events.length = 0;
    if (named) {
      s.names.forEach((nm, k) => lines.push(nm + ' ' + s.values[k]));
      e.names.forEach((nm, k) => lines.push(nm + ' ' + e.values[k]));
    } else if (dumpAt == null) lines.push(step + ' ' + s.hex() + ' ' + e.hex());
  };
  record(0);
  let lostAt = null;
  while (w.t < maxT) {
    for (const a of acts) if (!a.done && w.t >= a.t) { a.done = true; for (const id of a.ids) w.cutAction(id); }
    if (dice && dice.next() < P) fuzzAct(w, dice, vocab);
    w.step();
    record(w.n);
    if (w.status === 'won') break;
    if (w.status === 'lost') { if (lostAt == null) lostAt = w.t; else if (w.t - lostAt > 1) break; }
  }
  if (dumpAt == null) lines.push('end ' + w.status + ' ' + w.n + ' sparks ' + w.sparks.filter((s) => s.taken).length + '/' + w.sparks.length);
  return lines;
}

// one hash of a whole trace, line by line (traceDigest in Trace.swift)
function digest(lines) {
  const s = new Sink(false);
  for (const l of lines) { s.mixStr(l); s.mix(10); }
  return s.hex();
}
// every level and run: one reference file each (<index>.<run>.<cosm|plain>.txt) and/or one digest line each
function writeAll(dir, digests, fuzz) {
  const fs = require('fs');
  if (dir) fs.mkdirSync(dir, { recursive: true });
  const t0 = Date.now(), out = [];
  let n = 0;
  L.forEach((lv, i) => {
    const runs = ['sol', 'idle'].concat((lv.fails || []).map((_, k) => 'fail:' + k));
    for (let k = 0; k < fuzz; k++) runs.push('fuzz:' + k);
    for (const r of runs) for (const cosm of [true, false]) {
      const lines = traceLevel(lv, r, cosm, 20, null), kind = cosm ? 'cosm' : 'plain';
      if (dir) fs.writeFileSync(path.join(dir, i + '.' + r.replace(':', '') + '.' + kind + '.txt'), lines.join('\n') + '\n');
      out.push(i + ' ' + r + ' ' + kind + ' ' + digest(lines) + ' ' + lines[lines.length - 1]);
      n++;
    }
  });
  if (digests) fs.writeFileSync(digests, out.join('\n') + '\n');
  console.log(n + ' reference runs in ' + ((Date.now() - t0) / 1000).toFixed(1) + ' s');
}

if (require.main === module) {
  const args = process.argv.slice(2);
  if (args[0] === '--all') {
    const val = (name) => { const i = args.indexOf(name); return i >= 0 ? args[i + 1] : null; };
    writeAll(val('--out'), val('--digests'), +(val('--fuzz') || 0));
    process.exit(0);
  }
  const plain = args.includes('--plain');
  const di = args.indexOf('--dump');
  const dumpAt = di >= 0 ? +args[di + 1] : null;
  const pos = args.filter((a, i) => !a.startsWith('--') && !(di >= 0 && i === di + 1));
  const lv = L[+pos[0]];
  process.stdout.write(traceLevel(lv, pos[1] || 'sol', !plain, 20, dumpAt).join('\n') + '\n');
}
module.exports = { traceLevel, digest, Dice, seedOf };
