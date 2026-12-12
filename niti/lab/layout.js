// Layout check: do any two things on a level's start screen touch or nearly touch?
// Shapes follow the renderer: ledges are 10 px thick capsules, a door is a 38 x 66 arch standing on its ledge,
// a trampoline is a membrane with two 12 px posts, hooks are 4.5 px loops on a string, sparks are 6 px stars.
// usage: node layout.js [ids] [--all]   (prints every pair closer than its required clearance)
const C = require('../src/core.js');
const L = require(process.env.LEVELS || '../src/levels.js');
const I = C.idx;
const ids = process.argv[2] && !process.argv[2].startsWith('--') ? process.argv[2].split(',') : null;

// ---- geometry ----
function segSeg(ax, ay, bx, by, cx, cy, dx, dy) {
  const inter = (() => {
    const r1 = (bx - ax) * (cy - ay) - (by - ay) * (cx - ax), r2 = (bx - ax) * (dy - ay) - (by - ay) * (dx - ax);
    const r3 = (dx - cx) * (ay - cy) - (dy - cy) * (ax - cx), r4 = (dx - cx) * (by - cy) - (dy - cy) * (bx - cx);
    return r1 * r2 < 0 && r3 * r4 < 0;
  })();
  if (inter) return 0;
  const pt = (px, py, x1, y1, x2, y2) => {
    const vx = x2 - x1, vy = y2 - y1, L2 = vx * vx + vy * vy;
    let t = L2 ? ((px - x1) * vx + (py - y1) * vy) / L2 : 0;
    t = Math.max(0, Math.min(1, t));
    return Math.hypot(px - (x1 + t * vx), py - (y1 + t * vy));
  };
  return Math.min(pt(ax, ay, cx, cy, dx, dy), pt(bx, by, cx, cy, dx, dy), pt(cx, cy, ax, ay, bx, by), pt(dx, dy, ax, ay, bx, by));
}
const inRect = (x, y, r) => x >= r.x0 && x <= r.x1 && y >= r.y0 && y <= r.y1;
function primDist(p, q) {
  if (p.k === 'rect' && q.k === 'rect') {
    const dx = Math.max(p.x0 - q.x1, q.x0 - p.x1), dy = Math.max(p.y0 - q.y1, q.y0 - p.y1);
    if (dx < 0 && dy < 0) return Math.max(dx, dy);
    return Math.hypot(Math.max(0, dx), Math.max(0, dy));
  }
  if (p.k === 'rect') return primDist(q, p);
  if (q.k === 'rect') {
    if (inRect(p.ax, p.ay, q) || inRect(p.bx, p.by, q)) return -p.r;
    const e = [[q.x0, q.y0, q.x1, q.y0], [q.x1, q.y0, q.x1, q.y1], [q.x1, q.y1, q.x0, q.y1], [q.x0, q.y1, q.x0, q.y0]];
    return Math.min(...e.map((s) => segSeg(p.ax, p.ay, p.bx, p.by, s[0], s[1], s[2], s[3]))) - p.r;
  }
  return segSeg(p.ax, p.ay, p.bx, p.by, q.ax, q.ay, q.bx, q.by) - p.r - q.r;
}
const cap = (ax, ay, bx, by, r) => ({ k: 'cap', ax, ay, bx, by, r });
const circ = (x, y, r) => cap(x, y, x, y, r);
// a stalk up to the bar (a hoop's cable, a curtain rail's hangers): it may reach the bar
const stalk = (x, y0, y1) => Object.assign(cap(x, y0, x, y1, 1), { stalk: true });

// ---- the things on a level ----
function things(lv) {
  const w = new C.World(lv, { cosmetic: false });
  const out = [];
  const add = (kind, i, prims, extra) => out.push(Object.assign({ kind, i, prims }, extra || {}));
  w.platforms.forEach((pl, i) => {
    if (pl.harp != null || pl.rim != null || pl.fold != null) return;
    if (pl.pad) {
      const prims = [cap(pl.x1, pl.y1, pl.x2, pl.y2, 1.5), cap(pl.x1, pl.y1, pl.x1 - pl.nx * 12, pl.y1 - pl.ny * 12, 2.5), cap(pl.x2, pl.y2, pl.x2 - pl.nx * 12, pl.y2 - pl.ny * 12, 2.5)];
      add('pad', i, prims, { pl });
    } else if (pl.plate) add('plate', i, [cap(pl.x1, pl.y1, pl.x2, pl.y2, 2.5)], { pl });
    else if (pl.gate) { if (!pl.off) add('gate', i, [cap(pl.x1, pl.y1, pl.x2, pl.y2, pl.r)], { pl }); }
    else add(pl.door ? 'ledge' : pl.slide ? 'slide' : Math.abs(pl.x1 - pl.x2) < 2 ? 'wall' : 'ledge', i, [cap(pl.x1, pl.y1, pl.x2, pl.y2, pl.r)], { pl });
  });
  w.doors.forEach((d, i) => add('door', i, [{ k: 'rect', x0: d.x - d.w / 2, y0: d.y - d.h, x1: d.x + d.w / 2, y1: d.y }], { plat: d.plat }));
  w.hooks.forEach((h, i) => {
    const prims = [circ(h.x, h.y, 4.5)];
    if (h.len > 1) prims.push(cap(h.ax, h.ay, h.x, h.y - 4.5, 0.75));
    add('hook', i, prims, { anchor: [h.ax, h.ay] });
  });
  w.sparks.forEach((s, i) => add('spark', i, [circ(s.x, s.y, 6)]));
  const LIMBS = [[I.LS, I.LE, I.LH], [I.RS, I.RE, I.RH], [I.LP, I.LK, I.LF], [I.RP, I.RK, I.RF]];
  w.puppets.forEach((p, i) => {
    const X = p.x, Y = p.y, s = p.s, prims = [];
    for (const l of LIMBS) { prims.push(cap(X[l[0]], Y[l[0]], X[l[1]], Y[l[1]], 4 * s), cap(X[l[1]], Y[l[1]], X[l[2]], Y[l[2]], 4 * s)); }
    prims.push(cap((X[I.LS] + X[I.RS]) / 2, (Y[I.LS] + Y[I.RS]) / 2, (X[I.LP] + X[I.RP]) / 2, (Y[I.LP] + Y[I.RP]) / 2, 10.5 * s), circ(X[I.HEAD], Y[I.HEAD], 8 * s));
    add('puppet', i, prims);
  });
  w.strings.forEach((s, i) => {
    const pts = w.stringPath(s, 16), prims = [];
    for (let k = 0; k < pts.length - 1; k++) prims.push(cap(pts[k][0], pts[k][1], pts[k + 1][0], pts[k + 1][1], 0.75));
    add('string', i, prims, { pup: s.pup, s });
    if (s.kind === 'fix' && Math.abs(s.A.y - C.BAR_Y) > 1 && s.rig == null) add('peg', i, [circ(s.A.x, s.A.y, 2.6)]);
  });
  w.planks.forEach((b, i) => add('plank', i, b.free ? [cap(b.ax, b.ay, b.bx, b.by, b.r)] : [cap(b.ax, b.ay, b.bx, b.by, 5), cap(b.cx, b.cy, b.cx, b.cy + 22, 9)]));
  w.weights.forEach((wt, i) => add(wt.lift ? 'balloon' : 'weight', i, [circ(wt.x, wt.y, wt.r)]));
  (w.blades || []).forEach((b, i) => add('blade', i, [cap(b.x1, b.y1, b.x2, b.y2, 3)], { b }));
  // a wind machine on its stalk; a cannon's barrel over every angle it can take, its wedge and its ring
  (lv.fans || []).forEach((f, i) => add('rig', 200 + i, [circ(f.x, f.y, 16), cap(f.x, C.BAR_Y, f.x, f.y - 15, 1)]));
  (lv.cannons || []).forEach((c, i) => {
    const angs = c.aim ? [c.aim[0], (c.aim[0] + c.aim[1]) / 2, c.aim[1], c.ang] : [c.ang], prims = [];
    for (const a0 of angs) {
      const a = (a0 * Math.PI) / 180, len = c.len || 52;
      prims.push(cap(c.x, c.y, c.x + Math.cos(a) * (len - 4), c.y + Math.sin(a) * (len - 4), 11));
      if (c.aim) { const h = C.aimHandle(c, a); prims.push(circ(h[0], h[1], 7)); }
    }
    add('rig', 300 + i, prims);
  });
  // a gold string with its pegs, over the whole way it can be pulled back (a ledge on springs: the ledge at both ends of
  // its travel and its springs); the marks behind it as well
  w.harps.forEach((h, i) => {
    const prims = [], dm = h.d[h.d.length - 1];
    for (const f of [0, 0.5, 1]) {
      const p = C.harpPts(h, dm * f);
      if (h.kind === 'ledge') { prims.push(cap(p[0][0], p[0][1], p[1][0], p[1][1], 5)); if (f === 1 || f === 0) prims.push(cap(h.x1, h.top, p[0][0], p[0][1], 0.8), cap(h.x2, h.top, p[1][0], p[1][1], 0.8)); }
      else prims.push(cap(p[0][0], p[0][1], p[1][0], p[1][1], 1.5), cap(p[1][0], p[1][1], p[2][0], p[2][1], 1.5));
    }
    prims.push(circ(h.x1, h.kind === 'ledge' ? h.top : h.y1, 2.6), circ(h.x2, h.kind === 'ledge' ? h.top : h.y2, 2.6));
    add('harp', i, prims, { h });
  });
  // a fly line's ring and the whole way it can be pulled, with the rope it hangs on
  (lv.handles || []).forEach((h, i) => {
    if (h.kind === 'valve') {
      // a valve: its wheel with the marks round it, the pipe down from the bar and over the wall, the stream to the water
      const q = lv.pools[h.pool], sx = h.sx != null ? h.sx : h.x, sy = h.sy != null ? h.sy : Math.max(h.y + 33, q.y - Math.max(...h.notches) - 16);
      add('valve', i, [circ(h.x, h.y, 27)]);
      if (h.pipe === 'side') {
        const ix = h.x < q.x1 ? q.x1 : q.x2, dir = ix === q.x1 ? -1 : 1;
        add('pipe', i, [cap(h.x + (ix > h.x ? 16 : -16), h.y, ix + dir * (2 * C.PLAT_R + 8), h.y, 2)]);
        return;
      }
      add('pipe', i, [cap(h.x, C.BAR_Y + 2, h.x, h.y - 16, 2), cap(h.x, h.y + 16, h.x, sy, 2), cap(h.x, sy, sx, sy, 2), cap(sx, sy, sx, sy + 7, 3)]);
      add('stream', i, [cap(sx, sy + 9, sx, q.y - Math.min(...h.notches) - 2, 1)]);
      return;
    }
    const cu = h.curtain != null ? w.curtains[h.curtain] : null;
    const extra = cu ? [cap(cu.side > 0 ? cu.x2 + 4 : cu.x1 - 4, cu.y1, h.x, cu.y1, 1), circ(h.x, cu.y1, 5)] : [];
    add('rig', 100 + i, h.kind === 'winch' ? [circ(h.x, h.y, 33), cap(h.x, C.BAR_Y + 2, h.x, h.y - 12, 1)] : [cap(h.x, h.y, h.x, h.y + (h.max || 110), 7.5), cap(h.x, C.BAR_Y + 2, h.x, h.y, 1)].concat(extra), cu ? { cur: h.curtain } : null);
  });
  // a hoop: its ring as the game draws it (flattened across its axis) and the cable it hangs on
  w.hoops.forEach((h, i) => {
    const prims = [], rx = h.r + 1, ry = h.r * 0.3, N = 20, px = -h.uy, py = h.ux;
    const at = (k) => { const a = (k / N) * 2 * Math.PI; return [h.x + h.ux * Math.cos(a) * rx + px * Math.sin(a) * ry, h.y + h.uy * Math.cos(a) * rx + py * Math.sin(a) * ry]; };
    for (let k = 0; k < N; k++) { const a = at(k), b = at(k + 1); prims.push(cap(a[0], a[1], b[0], b[1], 2)); }
    const top = h.ay < h.by ? [h.ax, h.ay] : [h.bx, h.by];
    prims.push(stalk(top[0], C.BAR_Y + 2, top[1] - 3));
    if (Math.abs(h.ay - h.by) < 6) prims.push(stalk(h.ax === top[0] ? h.bx : h.ax, C.BAR_Y + 2, top[1] - 3));
    add('hoop', i, prims);
  });
  // a skittle standing on its ledge
  w.pins.forEach((q, i) => add('pin', i, [cap(q.ax, q.ay, q.bx, q.by, q.r)], { foot: [q.ax, q.ay + q.r] }));
  // a little curtain spread out on its rail, with the rail's stalks to the bar
  w.curtains.forEach((c, i) => add('curtain', i, [{ k: 'rect', x0: c.x1, y0: c.y1, x1: c.x2, y1: c.y2 }, stalk(c.x1, C.BAR_Y + 2, c.y1), stalk(c.x2, C.BAR_Y + 2, c.y1)], { cur: i }));
  // the wings: cloth along both sides of the stage
  if (w.wings) {
    const RW = lv.size ? lv.size.w : 400, y0 = w.wings.y1, y1 = w.wings.y2;
    add('wing', 0, [{ k: 'rect', x0: -60, y0, x1: 23, y1 }]);
    add('wing', 1, [{ k: 'rect', x0: RW - 23, y0, x1: RW + 60, y1 }]);
  }
  (lv.rigs || []).forEach((rig, i) => {
    if (rig.t === 'wheel') {
      const prims = [];
      for (let k = 0; k < 24; k++) { const a0 = (k / 24) * 2 * Math.PI, a1 = ((k + 1) / 24) * 2 * Math.PI; prims.push(cap(rig.cx + Math.cos(a0) * rig.r, rig.cy + Math.sin(a0) * rig.r, rig.cx + Math.cos(a1) * rig.r, rig.cy + Math.sin(a1) * rig.r, 1)); }
      add('rig', i, prims);
    }
    if (rig.t === 'snip') {
      // shears: the rod from the bar to the screw, and the shanks and finger loops open and shut (as the game draws them)
      let len = 0, n = 0;
      for (const b of w.blades) if (b.rig === i) { len += Math.hypot(b.x2 - b.x1, b.y2 - b.y1); n++; }
      len = (n ? len / n : 76) * (rig.grip || 1);
      add('pipe', 2000 + i, [cap(rig.cx, C.BAR_Y + 2, rig.cx, rig.cy - 6, 1.3)], { snip: i });
      const prims = [], a0 = ((rig.ang || 0) * Math.PI) / 180;
      for (const op of [rig.open, 0]) for (const sd of [-1, 1]) {
        const a = a0 + sd * (op * Math.PI) / 180 + Math.PI, ux = Math.cos(a), uy = Math.sin(a), sh = len * 0.3, rl = len * (sd > 0 ? 0.15 : 0.125), rw = len * (sd > 0 ? 0.1 : 0.085);
        prims.push(cap(rig.cx + ux * 6, rig.cy + uy * 6, rig.cx + ux * sh, rig.cy + uy * sh, 2));
        const c = sh + rl - 1, e = rl - rw;
        prims.push(cap(rig.cx + ux * (c - e), rig.cy + uy * (c - e), rig.cx + ux * (c + e), rig.cy + uy * (c + e), rw + 1.5));
      }
      add('handle', i, prims, { snip: i });
    }
    if (rig.t === 'car') {
      // a carriage in hand: its ring at every mark it can be led to (its rail is the bar itself: strings hang from it)
      const marks = rig.notches || [rig.x0], y = rig.y != null ? rig.y : C.BAR_Y, prims = [];
      for (const n of marks) prims.push(circ(n, y + 26, 8), cap(n, y + 4, n, y + 19, 1));
      add('car', i, prims);
    }
    if (rig.t === 'yank') {
      // the vaga and the whole way it is jerked: nothing may stand in it
      let half = 16;
      for (const s of w.strings) if (s.rig === i) half = Math.max(half, Math.abs(s.rdx || 0) + 7);
      const jx = rig.jx || 0, jy = rig.jy != null ? rig.jy : -50;
      // and the piston that jerks it: the rod, the sleeve and the bracket up to the bar
      const sl = C.yankSleeve(rig);
      add('rig', i, [cap(rig.cx - half, rig.cy, rig.cx + half, rig.cy, 4), cap(rig.cx + jx - half, rig.cy + jy, rig.cx + jx + half, rig.cy + jy, 4), cap(rig.cx, rig.cy - 7, rig.cx + jx, rig.cy + jy - 7, 3),
        cap(rig.cx, rig.cy - 7, sl[0], sl[1], 1.5), cap(sl[0], sl[1], sl[2], sl[3], 5), cap(sl[2], C.BAR_Y, sl[2], sl[3], 1)]);
    }
  });
  return { w, out };
}

// required clearance between kinds (missing pairs are not checked)
const NEED = {
  'door|pad': 16, 'door|ledge': 6, 'door|wall': 6, 'door|slide': 8, 'door|hook': 12, 'door|spark': 8, 'door|door': 10, 'door|puppet': 12, 'door|string': 6, 'door|peg': 8, 'door|plank': 10, 'door|weight': 10, 'door|rig': 10,
  'pad|ledge': 8, 'pad|wall': 6, 'pad|slide': 8, 'pad|pad': 12, 'pad|hook': 12, 'pad|spark': 6, 'pad|puppet': 10, 'pad|string': 6, 'pad|peg': 8,
  'ledge|ledge': 8, 'ledge|wall': 8, 'ledge|slide': 8, 'wall|wall': 8, 'slide|slide': 8, 'slide|wall': 8,
  'hook|ledge': 10, 'hook|wall': 10, 'hook|slide': 10, 'hook|hook': 14, 'hook|spark': 10, 'hook|puppet': 6, 'hook|peg': 8,
  'spark|ledge': 8, 'spark|wall': 8, 'spark|slide': 8, 'spark|spark': 22, 'spark|puppet': 8, 'spark|peg': 6, 'spark|plank': 8, 'spark|weight': 8, 'spark|rig': 6,
  'puppet|puppet': 4, 'puppet|ledge': 4, 'puppet|wall': 4, 'puppet|slide': 4, 'puppet|plank': 0, 'puppet|weight': 2, 
  'string|ledge': 3, 'string|wall': 3, 'string|slide': 3, 'string|hook': 6, 'string|spark': 3,
  'plank|ledge': 6, 'plank|wall': 6, 'weight|ledge': 2, 'weight|wall': 2, 'rig|ledge': 6, 'rig|wall': 6,
};
for (const [k, v] of Object.entries(NEED)) {
  const [a, b] = k.split('|');
  for (const [from, to] of [['wall', 'gate'], ['ledge', 'plate']]) {
    if (a === from && NEED[to + '|' + b] == null && NEED[b + '|' + to] == null) NEED[to + '|' + b] = v;
    if (b === from && NEED[a + '|' + to] == null && NEED[to + '|' + a] == null) NEED[a + '|' + to] = v;
  }
}
Object.assign(NEED, {
  'blade|ledge': 6, 'blade|wall': 6, 'blade|gate': 6, 'blade|plate': 6, 'blade|door': 10, 'blade|puppet': 8, 'blade|spark': 8, 'blade|hook': 8, 'blade|string': 5, 'blade|pad': 8, 'blade|blade': 8, 'blade|weight': 6, 'blade|balloon': 6,
  'balloon|puppet': 3, 'balloon|ledge': 2, 'balloon|wall': 2, 'balloon|gate': 2, 'balloon|door': 10, 'balloon|spark': 8, 'balloon|hook': 8, 'balloon|pad': 6, 'balloon|balloon': 4, 'balloon|weight': 4,
  'weight|door': 8, 'weight|spark': 8, 'weight|pad': 6, 'weight|hook': 8, 'weight|weight': 4, 'weight|puppet': 2,
  'plate|plate': 8, 'gate|gate': 6,
  'harp|puppet': 4, 'harp|door': 10, 'harp|ledge': 8, 'harp|wall': 8, 'harp|slide': 8, 'harp|gate': 8, 'harp|plate': 8, 'harp|hook': 10, 'harp|spark': 8, 'harp|string': 3,
  'car|ledge': 6, 'car|wall': 6, 'car|door': 10, 'car|spark': 6, 'car|string': 2, 'car|hook': 6, 'car|puppet': 4, 'car|harp': 8, 'car|weight': 4, 'car|balloon': 4,
  'harp|pad': 10, 'harp|harp': 10, 'harp|weight': 4, 'harp|balloon': 4, 'harp|blade': 8, 'harp|plank': 8, 'harp|rig': 8, 'harp|peg': 6,
});
// the new things: a hoop, a skittle, a little curtain, the wings
for (const [k, v] of Object.entries({ puppet: 6, string: 3, ledge: 8, wall: 8, slide: 8, door: 10, spark: 6, hook: 10, weight: 6, balloon: 6, plank: 8, blade: 8, pad: 8, rig: 8, car: 6, gate: 6, plate: 6, peg: 6, pin: 6, hoop: 10, harp: 8, handle: 6 })) NEED['hoop|' + k] = v;
for (const [k, v] of Object.entries({ puppet: 4, string: 3, ledge: 4, wall: 4, slide: 4, door: 10, spark: 6, hook: 8, weight: 2, balloon: 4, plank: 4, blade: 6, pad: 6, rig: 6, car: 6, gate: 4, plate: 2, peg: 6, pin: 6, harp: 6, handle: 6 })) NEED['pin|' + k] = v;
for (const [k, v] of Object.entries({ puppet: 6, string: 3, ledge: 6, wall: 6, slide: 6, door: 10, spark: 6, hook: 8, weight: 6, balloon: 6, plank: 6, blade: 6, pad: 8, rig: 6, car: 6, gate: 6, plate: 6, peg: 6, pin: 6, hoop: 8, harp: 8, handle: 6, curtain: 10 })) NEED['curtain|' + k] = v;
for (const [k, v] of Object.entries({ puppet: 4, string: 2, ledge: 4, wall: 4, slide: 4, door: 8, spark: 6, hook: 6, weight: 4, balloon: 4, plank: 4, blade: 4, pad: 6, rig: 4, car: 4, gate: 4, plate: 4, peg: 4, pin: 4, hoop: 6, harp: 6, handle: 4, curtain: 4 })) NEED['wing|' + k] = v;
// water: a valve and its pipe keep clear of everything; its stream falls clear into the pool
for (const [k, v] of Object.entries({ string: 4, ledge: 6, wall: 6, slide: 6, door: 10, spark: 8, puppet: 6, hook: 8, weight: 6, balloon: 6, plank: 6, blade: 8, harp: 8, pad: 8, rig: 8, car: 6, gate: 6, plate: 6, peg: 6, valve: 8, hoop: 8, pin: 6, curtain: 6, wing: 6 })) {
  NEED['valve|' + k] = v + 2;
  NEED['pipe|' + k] = v;
  NEED['stream|' + k] = Math.max(3, v - 3);
}
for (const [k, v] of Object.entries({ string: 3, puppet: 6, spark: 6, ledge: 6, wall: 6, slide: 6, door: 10, hook: 6, weight: 6, balloon: 6, plank: 6, blade: 6, pad: 8, harp: 8, rig: 6, car: 6, gate: 6, plate: 6, peg: 6, pipe: 4, valve: 8, handle: 6 })) NEED['handle|' + k] = v;
const need = (a, b) => NEED[a + '|' + b] != null ? NEED[a + '|' + b] : NEED[b + '|' + a];
// two ledge-like segments that meet at an end (stairs, a ledge against its wall, a ramp's bend) are one piece
function joined(a, b) {
  if (!a.pl || !b.pl || a.kind === 'pad' || b.kind === 'pad') return false;
  const P = a.pl, Q = b.pl;
  const endNear = (x, y, S) => segSeg(x, y, x, y, S.x1, S.y1, S.x2, S.y2) < 8;
  return endNear(P.x1, P.y1, Q) || endNear(P.x2, P.y2, Q) || endNear(Q.x1, Q.y1, P) || endNear(Q.x2, Q.y2, P);
}
// a support under the door's own ledge (a pillar, a wall below it) is part of the same piece
function below(P, D) {
  const S = (P2) => ({ pl: P2, kind: 'ledge' });
  return Math.min(P.y1, P.y2) >= Math.min(D.y1, D.y2) - 1 && joined(S(P), S(D));
}
function check(lv) {
  const { w, out } = things(lv);
  const bad = [];
  for (let a = 0; a < out.length; a++) for (let b = a + 1; b < out.length; b++) {
    const A = out[a], B = out[b];
    const req = need(A.kind, B.kind);
    if (req == null) continue;
    if (A.kind === 'door' && B.pl && (B.pl.idx === A.plat || below(B.pl, w.platforms[A.plat]))) continue;
    if (B.kind === 'door' && A.pl && (A.pl.idx === B.plat || below(A.pl, w.platforms[B.plat]))) continue;
    if (joined(A, B)) continue;
    const onBase = (P, Q) => P.kind === 'plate' && Q.pl && P.pl.base === Q.pl.idx;
    if (onBase(A, B) || onBase(B, A)) continue;
    // a puppet may stand on a plate (and so just above the plate's ledge) from the start
    // two puppets tied together by a short link hang touching by design
    if (A.kind === 'puppet' && B.kind === 'puppet' && w.strings.some((q) => q.kind === 'link' && q.A.t === 'p' && q.B.t === 'p' && ((q.A.id === A.i && q.B.id === B.i) || (q.A.id === B.i && q.B.id === A.i)))) continue;
    const stands = (Pp, Q) => Pp.kind === 'puppet' && Q.pl && (Q.kind === 'plate' || w.platforms.some((pp) => pp.plate && pp.base === Q.pl.idx && pp.pressed));
    if (stands(A, B) || stands(B, A)) continue;
    const hangsOn = (H, P) => H.kind === 'hook' && H.anchor && P.pl && segSeg(H.anchor[0], H.anchor[1], H.anchor[0], H.anchor[1], P.pl.x1, P.pl.y1, P.pl.x2, P.pl.y2) < 8;
    if (hangsOn(A, B) || hangsOn(B, A)) continue;
    // a needle mounted under a ledge: its base touches the ledge by design
    const mounted = (Bl, P) => Bl.kind === 'blade' && Bl.b && Bl.b.rig == null && P.pl && !P.pl.plate && segSeg(Bl.b.x1, Bl.b.y1, Bl.b.x1, Bl.b.y1, P.pl.x1, P.pl.y1, P.pl.x2, P.pl.y2) < P.pl.r + 3;
    if (mounted(A, B) || mounted(B, A)) continue;
    // the string a pair of open scissors waits for runs between its blades by design
    const snipOn = (Bl, S) => Bl.kind === 'blade' && Bl.b && Bl.b.rig != null && lv.rigs && lv.rigs[Bl.b.rig] && lv.rigs[Bl.b.rig].t === 'snip' && S.kind === 'string';
    if (snipOn(A, B) || snipOn(B, A)) continue;
    // the two blades of one pair of scissors meet at their pivot; a knife grows out of its own sandbag
    if (A.kind === 'blade' && B.kind === 'blade' && A.b && B.b && A.b.rig != null && A.b.rig === B.b.rig) continue;
    const ownKnife = (Bl, Wt) => Bl.kind === 'blade' && Bl.b && Bl.b.w != null && (Wt.kind === 'weight' || Wt.kind === 'balloon') && Wt.i === Bl.b.w;
    if (ownKnife(A, B) || ownKnife(B, A)) continue;
    if (A.kind === 'string' && B.kind === 'string') continue;
    // a skittle stands on its ledge by design; a little curtain and its own ring are one thing
    const standsOn = (Pn, P) => Pn.kind === 'pin' && P.pl && segSeg(Pn.foot[0], Pn.foot[1], Pn.foot[0], Pn.foot[1], P.pl.x1, P.pl.y1, P.pl.x2, P.pl.y2) < P.pl.r + 2;
    if (standsOn(A, B) || standsOn(B, A)) continue;
    if (A.cur != null && B.cur != null && A.cur === B.cur) continue;
    // a spark may hide behind a screen (it is drawn under the cloth) and show once the screen is folded aside: clear of
    // the rail and of the band where the folds gather
    const behind = (Sp, Cu) => {
      if (Sp.kind !== 'spark' || Cu.kind !== 'curtain' || !lv.sparks[Sp.i] || !w.curtains[Cu.i]) return false;
      const c = w.curtains[Cu.i], s = lv.sparks[Sp.i], band = (c.n - 1) * c.bunch + 12;
      const inBand = c.side > 0 ? s[0] > c.x2 - band : s[0] < c.x1 + band;
      return !inBand && s[1] > c.y1 + 12 && s[1] < c.y2;
    };
    if (behind(A, B) || behind(B, A)) continue;
    // a pair of shears: its rod, its handles and its blades are one thing
    const ownSnip = (P, Q) => P.snip != null && ((Q.snip === P.snip) || (Q.kind === 'blade' && Q.b && Q.b.rig === P.snip));
    if (ownSnip(A, B) || ownSnip(B, A)) continue;
    const ownTap = (P, Q) => ['valve', 'pipe', 'stream'].includes(P.kind) && ['valve', 'pipe', 'stream'].includes(Q.kind) && P.i === Q.i;
    if (ownTap(A, B)) continue;
    // what hangs from a carriage in hand starts on it by design
    const onCar = (Cr, S) => Cr.kind === 'car' && ((S.kind === 'string' && S.s && S.s.rig === Cr.i) || (S.kind === 'hook' && w.hooks[S.i] && w.hooks[S.i].rig === Cr.i));
    if (onCar(A, B) || onCar(B, A)) continue;
    // a lantern a puppet carries hangs from her hand by design
    const carried = (Pp, Wt) => Pp.kind === 'puppet' && Wt.kind === 'weight' && (lv.dark ? [].concat(lv.dark) : []).some((L) => L.weight === Wt.i) && lv.strings.some((sd) => sd.w === Wt.i && sd.p2 === Pp.i);
    if (carried(A, B) || carried(B, A)) continue;
    let d = Infinity;
    for (const p of A.prims) for (const q of B.prims) d = Math.min(d, primDist(p, q));
    // a puppet standing on a hanging beam presses into it a little under her weight
    const onBeam = (Pp, Q) => Pp.kind === 'puppet' && Q.kind === 'plank' && w.planks[Q.i] && w.planks[Q.i].free && d > -3;
    if (d < req && (onBeam(A, B) || onBeam(B, A))) continue;
    // a sandbag may rest on its shelf by design (a counterweight waiting to be lifted)
    const onShelf = (Wt, P) => Wt.kind === 'weight' && P.kind === 'ledge' && P.pl && !P.pl.plate && Math.abs(P.pl.y1 - P.pl.y2) < 1 && w.weights[Wt.i] && w.weights[Wt.i].y < P.pl.y1 && d > -2;
    if (d < req && (onShelf(A, B) || onShelf(B, A))) continue;
    if (d < req) bad.push({ a: A.kind + A.i, b: B.kind + B.i, gap: +d.toFixed(1), need: req });
  }
  (lv.pools || []).forEach((q, k) => {
    const hv = (lv.handles || []).find((h) => h.kind === 'valve' && h.pool === k), top = q.y - (hv ? Math.max(...hv.notches) : 0);
    const wallAt = (x) => w.platforms.some((pl) => Math.abs(pl.x1 - pl.x2) < 1 && Math.abs(pl.x1 - x) < 1.5 && Math.min(pl.y1, pl.y2) <= top - 2 && Math.max(pl.y1, pl.y2) >= q.bottom);
    const floor = w.platforms.some((pl) => Math.abs(pl.y1 - pl.y2) < 1 && Math.abs(pl.y1 - (q.bottom + C.PLAT_R)) < 1.5 && Math.min(pl.x1, pl.x2) <= q.x1 && Math.max(pl.x1, pl.x2) >= q.x2);
    if (!wallAt(q.x1 - C.PLAT_R)) bad.push({ a: 'pool' + k, b: 'left-wall', gap: 0, need: 1 });
    if (!wallAt(q.x2 + C.PLAT_R)) bad.push({ a: 'pool' + k, b: 'right-wall', gap: 0, need: 1 });
    if (!floor) bad.push({ a: 'pool' + k, b: 'floor', gap: 0, need: 1 });
  });
  for (const A of out) {
    if (A.kind === 'string' || A.kind === 'wall' || A.kind === 'gate' || A.kind === 'rig' || A.kind === 'car' || A.kind === 'pipe' || A.kind === 'handle' || A.kind === 'wing') continue;
    for (const p of A.prims) {
      if (p.stalk) continue;
      const xs = p.k === 'rect' ? [p.x0, p.x1] : [p.ax - p.r, p.bx - p.r, p.ax + p.r, p.bx + p.r];
      const ys = p.k === 'rect' ? [p.y0] : [p.ay - p.r, p.by - p.r];
      const minX = Math.min(...xs), maxX = Math.max(...xs), minY = Math.min(...ys);
      const RW = lv.size ? lv.size.w : 400;
      if (minX < 2 || maxX > RW - 2) { bad.push({ a: A.kind + A.i, b: 'screen-edge', gap: +Math.min(minX - 2, RW - 2 - maxX).toFixed(1), need: 0 }); break; }
      if (A.kind !== 'hook' && A.kind !== 'puppet' && !(A.kind === 'blade' && A.b && A.b.rig != null) && minY < C.BAR_Y + 8) { bad.push({ a: A.kind + A.i, b: 'top-bar', gap: +(minY - C.BAR_Y - 8).toFixed(1), need: 0 }); break; }
    }
  }
  return bad;
}
if (require.main === module) {
  let total = 0;
  L.forEach((lv, n) => {
    if (ids && !ids.includes(lv.id)) return;
    const bad = check(lv);
    total += bad.length;
    if (bad.length || process.argv.includes('--all')) console.log(`${String(n + 1).padStart(2)} ${lv.id} ${lv.name}: ` + (bad.length ? bad.map((x) => `${x.a}~${x.b} ${x.gap}/${x.need}`).join('  ') : 'ok'));
  });
  console.log('problems:', total);
}
module.exports = { check, things };
