// Shared helpers for the level generators: simulation, verification, mirroring, exits and collectibles.
const C = require('../src/core.js');
const I = C.idx;
const W = 400;
let seed = 7919;
const setSeed = (s) => { seed = (s * 7919) % 2147483647 || 1; };
const rnd = () => { seed = (seed * 16807) % 2147483647; return (seed - 1) / 2147483646; };
const R = (a, b) => a + (b - a) * rnd();
const r1 = (v) => Math.round(v);
const torso = (p) => [(p.x[I.LS] + p.x[I.RS] + p.x[I.LP] + p.x[I.RP]) / 4, (p.y[I.LS] + p.y[I.RS] + p.y[I.LP] + p.y[I.RP]) / 4];

function cut(w, id) {
  w.cutAction(id);
}
// runs a level with scripted cuts; tracks torso and both hands of every puppet; notes when hooks catch
function run(level, actions, maxT) {
  const w = new C.World(level, { cosmetic: false });
  const acts = actions.map((a) => ({ t: a[0], ids: a[1], done: false }));
  const tracks = w.puppets.map(() => []);
  const catches = [];
  while (w.t < (maxT || 9)) {
    for (const a of acts) if (!a.done && w.t >= a.t) { a.done = true; a.ids.forEach((id) => cut(w, id)); }
    const before = w.hooks.map((h) => h.state);
    w.step();
    w.hooks.forEach((h, i) => { if (before[i] === 'ready' && h.state === 'holding') catches.push({ hook: i, t: w.t }); });
    w.puppets.forEach((p, i) => {
      if (p.mode !== 'phys') return;
      const c = torso(p);
      tracks[i].push([w.t, c[0], c[1], p.x[I.LH], p.y[I.LH], p.x[I.RH], p.y[I.RH], w.hasStrings(p.id) ? 1 : 0]);
    });
    if (w.status === 'lost' || w.status === 'won') break;
    if (w.allSafe() && acts.every((a) => a.done)) break;
  }
  return { w, tracks, catches, status: w.allSafe() ? 'safe' : w.status };
}
const safe = (lv, acts) => run(lv, acts, lv.size ? 18 : 10).status === 'safe';

// contiguous window of one action's time while the others stay fixed
function windowOf(lv, sol, k) {
  const t0 = sol[k][0], prev = k ? sol[k - 1][0] : 0, next = k < sol.length - 1 ? sol[k + 1][0] : t0 + 3;
  const test = (t) => safe(lv, sol.map((a, j) => (j === k ? [t, a[1]] : a)));
  if (!test(t0)) return null;
  let lo = t0, hi = t0;
  for (let t = t0 - 0.02; t >= Math.max(prev + 0.01, t0 - 1.2); t -= 0.02) { if (test(t)) lo = t; else break; }
  for (let t = t0 + 0.02; t <= Math.min(next - 0.01, t0 + 1.2); t += 0.02) { if (test(t)) hi = t; else break; }
  return { lo: +lo.toFixed(2), hi: +hi.toFixed(2), w: +(hi - lo).toFixed(2) };
}
// re-centre every action inside its window (later actions after earlier ones settle)
function centre(lv, sol) {
  const s = sol.map((a) => [a[0], a[1].slice()]);
  const wins = [];
  for (let k = 0; k < s.length; k++) {
    const w = windowOf(lv, s, k);
    if (!w) return null;
    s[k][0] = +((w.lo + w.hi) / 2).toFixed(2);
    wins.push(w.w);
  }
  if (!safe(lv, s)) return null;
  return { sol: s, wins };
}

// the old partial mirror (puppets, strings, ledges, hooks, doors, sparks only) - kept to undo it on old candidates
function mirrorOld(lv) {
  const m = JSON.parse(JSON.stringify(lv));
  const sw = { lh: 'rh', rh: 'lh', lf: 'rf', rf: 'lf', le: 're', re: 'le', lk: 'rk', rk: 'lk', ls: 'rs', rs: 'ls', lp: 'rp', rp: 'lp' };
  m.puppets.forEach((p) => { p.x = W - p.x; });
  m.strings.forEach((s) => { if (s.x != null) s.x = W - s.x; if (sw[s.at]) s.at = sw[s.at]; if (sw[s.at2]) s.at2 = sw[s.at2]; });
  m.platforms = m.platforms.map((p) => [W - p[0], p[1], W - p[2], p[3]].concat(p.slice(4)));
  m.hooks = (m.hooks || []).map((h) => (Array.isArray(h) ? h.map((v, i) => (i === 0 || i === 2 ? W - v : v)) : h));
  if (m.door) m.door.x = W - m.door.x;
  if (m.doors) m.doors.forEach((d) => { d.x = W - d.x; });
  m.sparks = (m.sparks || []).map((s) => [W - s[0], s[1]]);
  return m;
}
// a full left-right mirror of a level: every body, anchor, rig, blade and seesaw
function mirror(lv) {
  const m = mirrorOld(lv);
  (m.weights || []).forEach((w) => { w.x = W - w.x; });
  (m.planks || []).forEach((b) => {
    if (b.beam) { b.x1 = W - b.x1; b.x2 = W - b.x2; return; }
    b.x = W - b.x; b.angle = -(b.angle || 0);
    if (b.pivot != null) b.pivot = 1 - b.pivot;
    if (b.lips != null) b.lips = b.lips.split('').map((c) => (c === 'l' ? 'r' : c === 'r' ? 'l' : c)).join('');
  });
  (m.rigs || []).forEach((r) => {
    if (r.t === 'snip') { r.cx = W - r.cx; r.ang = 180 - (r.ang || 0); }
    else if (r.t === 'dance') { r.cx = W - r.cx; r.ax = -(r.ax || 0); r.tilt = -(r.tilt || 0); }
    else if (r.t === 'wheel') { r.cx = W - r.cx; r.T = -r.T; r.ph = 0.5 - (r.ph || 0); }
    else if (r.t === 'yank') { r.cx = W - r.cx; r.jx = -(r.jx || 0); }
    else if (r.t === 'car') { r.x0 = W - r.x0; if (r.notches) r.notches = r.notches.map((n) => W - n); }
    else { r.x0 = W - r.x0; if (r.x1 != null) r.x1 = W - r.x1; }
  });
  m.strings.forEach((s) => { if (s.rig != null) { if (s.dx) s.dx = -s.dx; if (s.ang != null) s.ang = 180 - s.ang; } });
  (m.fans || []).forEach((f) => { f.x = W - f.x; f.ang = 180 - (f.ang || 0); });
  // angles stay in (-180, 180]; a turn of the barrel in the solution turns the other way too
  const na = (v) => { let x = 180 - v; while (x > 180) x -= 360; while (x <= -180) x += 360; return x; };
  (m.cannons || []).forEach((c) => { c.x = W - c.x; c.ang = na(c.ang); if (c.aim) c.aim = [na(c.aim[1]), na(c.aim[0])]; });
  if (m.solution) m.solution = m.solution.map((a) => [a[0], a[1].map((id) => { const q = typeof id === 'string' && /^a(\d+)=(-?[\d.]+)$/.exec(id); return q ? 'a' + q[1] + '=' + Math.round(na(+q[2])) : id; })]);
  // a carriage led by hand goes to the mirrored mark
  if (m.solution) m.solution = m.solution.map((a) => [a[0], a[1].map((id) => { const q = typeof id === 'string' && /^c(\d+)=(-?[\d.]+)$/.exec(id); return q ? 'c' + q[1] + '=' + Math.round(W - +q[2]) : id; })]);
  (m.handles || []).forEach((h) => { h.x = W - h.x; });
  (m.harps || []).forEach((h) => { h.x1 = W - h.x1; h.x2 = W - h.x2; });
  // ropes over wheels: the wheels and the hands at both ends
  const swp = { lh: 'rh', rh: 'lh', lf: 'rf', rf: 'lf', le: 're', re: 'le', lk: 'rk', rk: 'lk', ls: 'rs', rs: 'ls', lp: 'rp', rp: 'lp' };
  m.strings.forEach((s) => {
    if (!s.pul) return;
    s.pul = s.pul.map((v, i) => (i % 2 === 0 ? W - v : v));
    for (const e of [s.a, s.b]) if (e && swp[e.at]) e.at = swp[e.at];
  });
  m.hooks = (m.hooks || []).map((h) => (Array.isArray(h) ? h : h.k != null ? Object.assign({}, h) : Object.assign({}, h, { dx: -(h.dx || 0), ang: h.ang != null ? 180 - h.ang : h.ang })));
  m.blades = (m.blades || []).map((b) => (Array.isArray(b) ? [W - b[0], b[1], W - b[2], b[3]]
    : b.w != null ? Object.assign({}, b, { ang: -(b.ang || 0) })
    : m.rigs && m.rigs[b.rig] && m.rigs[b.rig].t === 'snip' ? Object.assign({}, b, { side: -(b.side || 1) })
    : Object.assign({}, b, { dx: -(b.dx || 0), ang: 180 - (b.ang != null ? b.ang : 90), at: 180 - (b.at || 0) })));
  if (!m.blades.length) delete m.blades;
  (m.movers || []).forEach((mv) => { if (mv.ang != null) mv.ang = 180 - mv.ang; });
  return m;
}

// an exit ledge where a falling track passes torso height yT (with a back wall at the screen edge)
function ledgeAt(track, yT, width) {
  let k = -1;
  for (let i = 1; i < track.length; i++) if (track[i - 1][2] < yT && track[i][2] >= yT) { k = i; break; }
  if (k < 0) return null;
  const xL = track[k][1], vx = track[k][1] - track[Math.max(0, k - 6)][1];
  const ly = r1(yT + 58);
  let x1 = r1(xL - width * 0.35 + Math.sign(vx) * 6), x2 = r1(x1 + width);
  const plats = [];
  if (x2 > 392) { x2 = 392; x1 = Math.min(x1, 392 - width); plats.push([394, ly - 120, 394, ly]); }
  if (x1 < 8) { x1 = 8; x2 = Math.max(x2, 8 + width); plats.push([6, ly - 120, 6, ly]); }
  if (x2 - x1 < 50 || ly > 720) return null;
  plats.unshift([x1, ly, x2, ly, 'door']);
  return { plats, door: { x: r1((x1 + x2) / 2) }, xL, ly };
}

// three collectibles along the intended path, clear of start poses, ledges and doors
function placeSparks(lv, sol) {
  const r = run(lv, sol, 10);
  const w0 = new C.World(lv, { cosmetic: false });
  const pts = [];
  r.tracks.forEach((tr) => { const t0 = sol[0][0] + 0.15; tr.forEach((q) => { if (q[0] > t0) pts.push({ x: q[1], y: q[2] }); }); });
  const ok = (x, y) => {
    for (const p of w0.puppets) for (let i = 0; i < 13; i++) if (Math.hypot(p.x[i] - x, p.y[i] - y) < 13 + p.r[i] + 8) return false;
    for (const pl of w0.platforms) {
      let t = ((x - pl.x1) * pl.dx + (y - pl.y1) * pl.dy) * pl.invL2; t = Math.max(0, Math.min(1, t));
      if (Math.hypot(x - (pl.x1 + t * pl.dx), y - (pl.y1 + t * pl.dy)) < pl.r + 16) return false;
    }
    for (const d of w0.doors) if (Math.abs(x - d.x) < 26 && y > d.y - d.h - 14 && y < d.y + 4) return false;
    for (const h of w0.hooks) if (Math.hypot(h.x - x, h.y - y) < 24) return false;
    return true;
  };
  const cand = pts.filter((q) => ok(q.x, q.y));
  if (cand.length < 3) return null;
  return [0.2, 0.5, 0.8].map((f) => cand[Math.floor((cand.length - 1) * f)]).map((q) => [r1(q.x), r1(q.y)]);
}

// a puppet held aside by a helper string, swinging on a main string once the helper is cut
function pendulumBase(o) {
  o = o || {};
  const ax = o.ax || R(150, 250), d = o.d || R(70, 150), px = ax - d, py = o.py || R(190, 330), hx = Math.max(8, px - R(25, 80));
  return { puppets: [{ x: r1(px), y: r1(py) }], strings: [{ p: 0, at: 'lh', x: r1(hx) }, { p: 0, at: 'rh', x: r1(ax) }], platforms: [], sparks: [] };
}
// a release time on the first upswing to the right
function swingRelease(lv, f0, f1) {
  const r = run(lv, [[0.3, [0]]], 4);
  const tr = r.tracks[0];
  let maxI = 0;
  for (let i = 0; i < tr.length && tr[i][0] < 3.5; i++) if (tr[i][1] > tr[maxI][1]) maxI = i;
  const ax = lv.strings[1].x;
  let bI = 0;
  for (let i = 0; i < maxI; i++) if (tr[i][1] < ax) bI = i;
  if (maxI - bI < 8) return null;
  return +(tr[bI][0] + (tr[maxI][0] - tr[bI][0]) * R(f0 == null ? 0.15 : f0, f1 == null ? 0.85 : f1)).toFixed(2);
}
// a release time on the upswing of whatever the puppet now hangs on (after time t0), toward direction dir
function upswingAfter(lv, acts, t0, dir) {
  const r = run(lv, acts, t0 + 4);
  const tr = r.tracks[0].filter((q) => q[0] > t0 + 0.05 && q[7] === 1);
  if (tr.length < 20) return null;
  let ext = 0;
  for (let i = 0; i < tr.length && tr[i][0] < t0 + 3; i++) if ((tr[i][1] - tr[ext][1]) * dir > 0) ext = i;
  let lowI = 0;
  for (let i = 0; i < ext; i++) if (tr[i][2] > tr[lowI][2]) lowI = i;
  if (ext - lowI < 6) return null;
  return +(tr[lowI][0] + (tr[ext][0] - tr[lowI][0]) * R(0.2, 0.8)).toFixed(2);
}

module.exports = { C, I, W, setSeed, rnd, R, r1, torso, cut, run, safe, windowOf, centre, mirror, mirrorOld, ledgeAt, placeSparks, pendulumBase, swingRelease, upswingAfter };
