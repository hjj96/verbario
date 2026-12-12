/* The Last Thread — physics core. No DOM: runs in the browser and in Node (level tests). */
(function (root, factory) {
  if (typeof module === 'object' && module.exports) module.exports = factory();
  else root.NitiCore = factory();
})(typeof self !== 'undefined' ? self : this, function () {
  'use strict';

  const W = 400, H = 760, BAR_Y = 84;
  const G = 1100, DT = 1 / 120, DT2 = DT * DT;
  const ITER = 10, PLAT_R = 5, MU = 0.55;

  // skeleton
  const HEAD = 0, LS = 1, RS = 2, LP = 3, RP = 4, LE = 5, LH = 6, RE = 7, RH = 8, LK = 9, LF = 10, RK = 11, RF = 12, NP = 13;
  const PART = { head: HEAD, ls: LS, rs: RS, lp: LP, rp: RP, le: LE, lh: LH, re: RE, rh: RH, lk: LK, lf: LF, rk: RK, rf: RF };

  // poses: origin = torso centre, y down
  const REST = [
    [0, -31],
    [-6, -9], [6, -9], [-5, 9], [5, 9],
    [-24, -9], [-42, -9], [24, -9], [42, -9],
    [-6, 30], [-7, 51], [6, 30], [7, 51],
  ];
  const STAND = [
    [0, -31],
    [-6, -9], [6, -9], [-5, 9], [5, 9],
    [-9.5, 8.6], [-11, 26.5], [9.5, 8.6], [11, 26.5],
    [-6, 30], [-7, 51], [6, 30], [7, 51],
  ];
  const JOY = [
    [0, -31],
    [-6, -9], [6, -9], [-5, 9], [5, 9],
    [-14, -26], [-22, -42], [14, -26], [22, -42],
    [-7, 30], [-9, 51], [7, 30], [9, 51],
  ];
  const RAD = [8, 6, 6, 6, 6, 4.5, 4, 4.5, 4, 4.5, 4, 4.5, 4];
  const MASS = [1.3, 1.5, 1.5, 1.5, 1.5, 0.7, 0.45, 0.7, 0.45, 0.8, 0.5, 0.8, 0.5];
  const BONES = [
    [LS, RS], [LP, RP], [LS, LP], [RS, RP], [LS, RP], [RS, LP],
    [HEAD, LS], [HEAD, RS], [HEAD, LP], [HEAD, RP],
    [LS, LE], [LE, LH], [RS, RE], [RE, RH],
    [LP, LK], [LK, LF], [RP, RK], [RK, RF],
  ];
  const MINS = [[LP, LF, 26], [RP, RF, 26], [LS, LH, 15], [RS, RH, 15], [LF, RF, 7], [LH, RH, 6]];
  const CBONES = [
    [LS, LP, 6], [RS, RP, 6], [LS, RS, 6], [LP, RP, 6],
    [LS, LE, 4], [LE, LH, 4], [RS, RE, 4], [RE, RH, 4],
    [LP, LK, 4], [LK, LF, 4], [RP, RK, 4], [RK, RF, 4],
  ];
  const HANDS = [LH, RH];
  const SNAP_AFTER = 0.32; // a heavy puppet left on a single taut string tears it after this long
  // a porcelain puppet breaks when she hits anything hard faster than this (px/s): a free fall of about her height and a
  // half. A trampoline, a gold string and water give way under her
  const BREAK_V = 560;
  // water: how strongly each joint floats (1: as heavy as the water it pushes aside), and how much a step in water slows
  // what is in it. A puppet floats upright, head and shoulders out: her chest floats, her legs sink a little
  const BUOY = [1, 3.4, 3.4, 0.95, 0.95, 0.9, 0.9, 0.9, 0.9, 0.5, 0.5, 0.5, 0.5];
  const WDRAG = 0.06;

  const clamp = (v, a, b) => (v < a ? a : v > b ? b : v);
  const ease = (u) => (u < 0.5 ? 2 * u * u : 1 - Math.pow(-2 * u + 2, 2) / 2);

  function segHit(ax, ay, bx, by, cx, cy, dx, dy) {
    // returns t along AB (0..1) where AB crosses CD, or -1
    const rX = bx - ax, rY = by - ay, sX = dx - cx, sY = dy - cy;
    const den = rX * sY - rY * sX;
    if (Math.abs(den) < 1e-9) return -1;
    const qx = cx - ax, qy = cy - ay;
    const t = (qx * sY - qy * sX) / den;
    const u = (qx * rY - qy * rX) / den;
    if (t < 0 || t > 1 || u < 0 || u > 1) return -1;
    return t;
  }
  function segHitU(ax, ay, bx, by, cx, cy, dx, dy) {
    // param along CD
    const rX = bx - ax, rY = by - ay, sX = dx - cx, sY = dy - cy;
    const den = rX * sY - rY * sX;
    if (Math.abs(den) < 1e-9) return -1;
    const qx = cx - ax, qy = cy - ay;
    const t = (qx * sY - qy * sX) / den;
    const u = (qx * rY - qy * rX) / den;
    if (t < 0 || t > 1 || u < 0 || u > 1) return -1;
    return u;
  }

  // the closest points of two segments: [s along the first, t along the second]
  function closestSS(p1x, p1y, q1x, q1y, p2x, p2y, q2x, q2y) {
    const d1x = q1x - p1x, d1y = q1y - p1y, d2x = q2x - p2x, d2y = q2y - p2y, rx = p1x - p2x, ry = p1y - p2y;
    const a = d1x * d1x + d1y * d1y || 1e-9, e = d2x * d2x + d2y * d2y || 1e-9, f = d2x * rx + d2y * ry, c = d1x * rx + d1y * ry, b = d1x * d2x + d1y * d2y;
    const den = a * e - b * b;
    let sa = den > 1e-9 ? clamp((b * f - c * e) / den, 0, 1) : 0, t = (b * sa + f) / e;
    if (t < 0) { t = 0; sa = clamp(-c / a, 0, 1); } else if (t > 1) { t = 1; sa = clamp((b - c) / a, 0, 1); }
    return [sa, t];
  }
  // the shortest distance between two segments
  function segSegDist(ax, ay, bx, by, cx, cy, dx, dy) {
    if (segHit(ax, ay, bx, by, cx, cy, dx, dy) >= 0) return 0;
    return Math.min(segDist(ax, ay, bx, by, cx, cy), segDist(ax, ay, bx, by, dx, dy), segDist(cx, cy, dx, dy, ax, ay), segDist(cx, cy, dx, dy, bx, by));
  }
  function segDist(x1, y1, x2, y2, px, py) {
    const dx = x2 - x1, dy = y2 - y1, L2 = dx * dx + dy * dy || 1;
    const t = Math.max(0, Math.min(1, ((px - x1) * dx + (py - y1) * dy) / L2));
    return Math.hypot(px - x1 - dx * t, py - y1 - dy * t);
  }

  function makePuppet(d, id) {
    const s = d.scale || (d.heavy ? 1.22 : d.small ? 0.74 : 1);
    const p = {
      id, s, heavy: !!d.heavy, small: !!d.small || s < 0.9, fragile: !!d.fragile, broken: false,
      x: new Float64Array(NP), y: new Float64Array(NP), px: new Float64Array(NP), py: new Float64Array(NP),
      im: new Float64Array(NP), r: new Float64Array(NP),
      cn: new Uint8Array(NP), cnx: new Float64Array(NP), cny: new Float64Array(NP), cd: new Float64Array(NP),
      cpl: new Int16Array(NP), vpre: new Float64Array(NP), vset: new Uint8Array(NP),
      bones: BONES.map(([a, b]) => [a, b, Math.hypot(REST[a][0] - REST[b][0], REST[a][1] - REST[b][1]) * s]),
      mins: MINS.map(([a, b, m]) => [a, b, m * s]),
      mode: 'phys', free: false, restT: 0, stuck: false, alpha: 1, lastImpact: -1, strain: 0,
      saveT: 0, standX: 0, floorY: 0, walkDur: 0, dir: 1, from: null, door: null, atX: 0, walked: 0, inT: null, doorX0: 0, doorY0: 0,
    };
    const mScale = d.heavy ? s * s * 1.6 : s * s;
    const ang = ((d.angle || 0) * Math.PI) / 180, c = Math.cos(ang), sn = Math.sin(ang);
    for (let i = 0; i < NP; i++) {
      const lx = REST[i][0] * s, ly = REST[i][1] * s;
      p.x[i] = p.px[i] = d.x + lx * c - ly * sn;
      p.y[i] = p.py[i] = d.y + lx * sn + ly * c;
      p.im[i] = 1 / (MASS[i] * mScale);
      p.r[i] = RAD[i] * s;
    }
    return p;
  }

  // a sandbag: one heavy round point
  function makeWeight(d, id) {
    return {
      id, x: d.x, y: d.y, px: d.x, py: d.y, r: d.r || 12, im: 1 / (d.m || 18), lift: d.lift || 0,
      cn: 0, cnx: 0, cny: 0, cd: 0, cpl: 0, vpre: 0, vset: 0, lastImpact: -1, gone: false,
      // a sandbag with a hole: sand runs out of it at sand per second until only empty is left ('sandWait': it starts
      // when a plate tells it to); it gets lighter, and whatever it holds up on the other side of a wheel comes down
      sand: d.sand || 0, m: d.m || 18, m0: d.m || 18, empty: d.empty != null ? d.empty : 3, leak: !!d.sand && !d.sandWait, leakT: d.sand && !d.sandWait ? 0 : -9,
    };
  }

  // a seesaw: a rigid plank turning around a pivot, limited to +-max degrees
  // the pivot sits at fraction f along the plank (0.5 = middle); a pivot near one end makes a catapult
  function makePlank(d, id) {
    // a beam: a free rigid bar between (x1, y1) and (x2, y2) that hangs on strings (a trapeze, a hanging ledge, a balance)
    if (d.beam) {
      const len = Math.hypot(d.x2 - d.x1, d.y2 - d.y1);
      return {
        id, free: true, cx: (d.x1 + d.x2) / 2, cy: (d.y1 + d.y2) / 2, hl: len / 2, f: 0.5, len, max: 9, r: d.r || PLAT_R, im: 1 / (d.m || 4),
        lipA: (d.lips || '').indexOf('l') >= 0, lipB: (d.lips || '').indexOf('r') >= 0, mu: d.mu != null ? d.mu : 0.6, kind: d.kind || 'ledge',
        ax: d.x1, ay: d.y1, bx: d.x2, by: d.y2, pax: d.x1, pay: d.y1, pbx: d.x2, pby: d.y2, hitT: -9, ground: 0,
      };
    }
    const hl = d.len / 2, a = ((d.angle || 0) * Math.PI) / 180, f = d.pivot != null ? d.pivot : 0.5;
    const ax = d.x - Math.cos(a) * d.len * f, ay = d.y - Math.sin(a) * d.len * f;
    const bx = d.x + Math.cos(a) * d.len * (1 - f), by = d.y + Math.sin(a) * d.len * (1 - f);
    return {
      id, cx: d.x, cy: d.y, hl, f, len: d.len, max: ((d.max || 24) * Math.PI) / 180, r: PLAT_R, im: 1 / (d.m || 3),
      lipA: (d.lips || 'lr').indexOf('l') >= 0, lipB: (d.lips || 'lr').indexOf('r') >= 0, mu: d.mu != null ? d.mu : 0.6,
      ax, ay, bx, by, pax: ax, pay: ay, pbx: bx, pby: by, hitT: -9,
    };
  }

  // rigs move anchors with time: a carriage sliding along the bar, a carriage driven once across, a turning wheel
  function smooth(u) { return u * u * (3 - 2 * u); }
  function rigPos(rig, t) {
    const x1 = rig.x1 != null ? rig.x1 : rig.x0;
    const yAt = (u) => (rig.y0 != null ? rig.y0 + (rig.y1 - rig.y0) * u : rig.y != null ? rig.y : BAR_Y);
    if (rig.t === 'slide') {
      const u = 0.5 - 0.5 * Math.cos(2 * Math.PI * (t / rig.T + (rig.ph || 0)));
      return [rig.x0 + (x1 - rig.x0) * u, yAt(u), 0];
    }
    if (rig.t === 'line') {
      const dist = Math.hypot(x1 - rig.x0, rig.y0 != null ? rig.y1 - rig.y0 : 0) || 1, u = clamp((Math.max(0, t - (rig.wait || 0)) * rig.v) / dist, 0, 1);
      return [rig.x0 + (x1 - rig.x0) * smooth(u), yAt(smooth(u)), 0];
    }
    // the puppeteer's hand: the control bar goes round a figure of eight and tilts as it goes
    if (rig.t === 'dance') {
      const ph = 2 * Math.PI * (t / rig.T + (rig.ph || 0));
      return [rig.cx + (rig.ax || 0) * Math.sin(ph), rig.cy + (rig.ay || 0) * Math.sin(2 * ph + (rig.fy || 0)), ((rig.tilt || 0) * Math.PI / 180) * Math.sin(ph + (rig.ft || 0))];
    }
    // a carriage in the player's hand: it stands where it was last led (its live x is kept on the world's copy of it)
    if (rig.t === 'car') return [rig.x != null ? rig.x : rig.x0, rig.y != null ? rig.y : BAR_Y, 0];
    // the vaga jerked from above: a sharp pull up (and aside), held a moment, then let slowly down; once every T seconds
    if (rig.t === 'yank') {
      const s = yankLift(rig, t);
      return [rig.cx + (rig.jx || 0) * s, rig.cy + (rig.jy != null ? rig.jy : -50) * s, 0];
    }
    // scissors: they stand open, then snap shut in T seconds (after 'wait')
    if (rig.t === 'snip') {
      const u = clamp((t - (rig.wait || 0)) / (rig.T || 0.16), 0, 1);
      return [rig.cx, rig.cy, ((rig.open || 34) * Math.PI / 180) * (1 - smooth(u))];
    }
    // wheel
    return [rig.cx, rig.cy, 2 * Math.PI * (t / rig.T + (rig.ph || 0))];
  }
  // how far up a yank is at time t (0 at rest, 1 at the top); the pull starts at full speed, so whatever hangs is thrown
  const YANK_UP = 0.13, YANK_HOLD = 0.07;
  function yankPhase(rig, t) { const T = rig.T || 2.4; return ((((t / T + (rig.ph || 0)) % 1) + 1) % 1) * T; }
  function yankLift(rig, t) {
    const tau = yankPhase(rig, t), tu = rig.tu || YANK_UP, tr = rig.tr || 0.75;
    if (tau < tu) return Math.sin((Math.PI / 2) * (tau / tu));
    if (tau < tu + YANK_HOLD) return 1;
    if (tau < tu + YANK_HOLD + tr) return 1 - smooth((tau - tu - YANK_HOLD) / tr);
    return 0;
  }
  // the cable of a yank: from the vaga the way it is jerked, until a little above the bar (at most 170 long)
  function yankCable(rig, x, y) {
    const jx = rig.jx || 0, jy = rig.jy != null ? rig.jy : -50, L = Math.hypot(jx, jy) || 1, ux = jx / L, uy = jy / L;
    const len = Math.min(170, (y - 7 - BAR_Y + 30) / Math.max(0.3, -uy));
    return [x + ux * len, y - 7 + uy * len];
  }
  // the piston that jerks a vaga: a sleeve that hangs from the bar along the way it pulls, its mouth just beyond the top
  // of the jerk; a rod runs from the vaga up into it. Returns [mouthX, mouthY, topX, topY]
  function yankSleeve(rig) {
    const jx = rig.jx || 0, jy = rig.jy != null ? rig.jy : -50, L = Math.hypot(jx, jy) || 1, ux = jx / L, uy = jy / L;
    const mx = rig.cx + jx + ux * 8, my = rig.cy - 7 + jy + uy * 8;
    const room = uy < -0.2 ? (my - BAR_Y - 1) / -uy : 999, ls = Math.max(12, Math.min(L + 14, room));
    return [mx, my, mx + ux * ls, my + uy * ls];
  }
  function rigAnchor(rig, sd, t) {
    const p = rigPos(rig, t);
    if (rig.t === 'wheel') {
      const a = p[2] + ((sd.ang || 0) * Math.PI) / 180;
      return [rig.cx + Math.cos(a) * rig.r, rig.cy + Math.sin(a) * rig.r];
    }
    if (rig.t === 'dance' && p[2]) {
      const c = Math.cos(p[2]), sn = Math.sin(p[2]), dx = sd.dx || 0, dy = sd.dy || 0;
      return [p[0] + dx * c - dy * sn, p[1] + dx * sn + dy * c];
    }
    return [p[0] + (sd.dx || 0), p[1] + (sd.dy || 0)];
  }

  function makePlatform(d, idx) {
    const x1 = d[0], y1 = d[1], x2 = d[2], y2 = d[3], f = d[4] || '';
    const dx = x2 - x1, dy = y2 - y1, L2 = dx * dx + dy * dy, L = Math.sqrt(L2);
    let nx = -dy / L, ny = dx / L;
    if (ny > 0 || (ny === 0 && nx > 0)) { nx = -nx; ny = -ny; }
    return {
      idx, x1, y1, x2, y2, dx, dy, invL2: 1 / L2, L, nx, ny, r: PLAT_R,
      door: f.indexOf('door') >= 0, pad: f.indexOf('pad') >= 0, slide: f.indexOf('slide') >= 0, bounce: d[5] || 0.92,
      plate: f.indexOf('plate') >= 0, hold: f.indexOf('hold') >= 0, gate: f.indexOf('gate') >= 0, inv: f.indexOf('inv') >= 0, and: f.indexOf('and') >= 0,
      off: false, openT: -9, pressed: false, pressT: -9, load: 0, lastLoad: -9, gates: [], plates: [], rel: [], runs: [], base: -1, face: 1, vx: 0, vy: 0, mover: false,
      mu: f.indexOf('slide') >= 0 ? 0.1 : MU,
      minx: Math.min(x1, x2), maxx: Math.max(x1, x2), miny: Math.min(y1, y2), maxy: Math.max(y1, y2),
      hitT: -9,
    };
  }

  // a gold string: { x1, y1, x2, y2, d: [depths], v, tau } — taut between two pegs, it carries whatever lands on it like a
  // ledge; the player pulls its middle back (it clicks into the depths in d, at the pace v) and, let go, it snaps straight
  // in tau seconds and throws what lies on it, square to itself. kind 'ledge': a grey ledge hung from pegs at height top
  // on two gold springs; it is pulled down and let go the same way. The side it throws to is up (flip: the other side).
  function makeHarp(d, i) {
    const dx = d.x2 - d.x1, dy = d.y2 - d.y1, L = Math.hypot(dx, dy) || 1;
    let nx = -dy / L, ny = dx / L;
    if (ny > 0 || (ny === 0 && nx > 0)) { nx = -nx; ny = -ny; }
    if (d.flip) { nx = -nx; ny = -ny; }
    return { id: i, kind: d.kind || 'string', x1: d.x1, y1: d.y1, x2: d.x2, y2: d.y2, nx, ny, L, top: d.top != null ? d.top : BAR_Y,
      d: (d.d || [20, 40, 60]).slice().sort((a, b) => a - b), v: d.v || 170, tau: d.tau || 0.1, pow: d.pow || 14,
      depth: 0, target: 0, rel: false, snap: -1, from: 0, segs: [], hitT: -9, moving: false };
  }
  // where a gold string runs when pulled back by depth: peg, middle, peg (a ledge on springs: its two ends)
  function harpPts(h, depth) {
    if (h.kind === 'ledge') { const ox = -h.nx * depth, oy = -h.ny * depth; return [[h.x1 + ox, h.y1 + oy], [h.x2 + ox, h.y2 + oy]]; }
    return [[h.x1, h.y1], [(h.x1 + h.x2) / 2 - h.nx * depth, (h.y1 + h.y2) / 2 - h.ny * depth], [h.x2, h.y2]];
  }
  // move a ledge segment, keeping its normal on the given side
  function setSeg(pl, x1, y1, x2, y2, rnx, rny) {
    pl.x1 = x1; pl.y1 = y1; pl.x2 = x2; pl.y2 = y2;
    const dx = x2 - x1, dy = y2 - y1, L2 = dx * dx + dy * dy || 1e-9, L = Math.sqrt(L2);
    let nx = -dy / L, ny = dx / L;
    if (nx * rnx + ny * rny < 0) { nx = -nx; ny = -ny; }
    pl.dx = dx; pl.dy = dy; pl.invL2 = 1 / L2; pl.L = L; pl.nx = nx; pl.ny = ny;
    pl.minx = Math.min(x1, x2); pl.maxx = Math.max(x1, x2); pl.miny = Math.min(y1, y2); pl.maxy = Math.max(y1, y2);
  }
  const ONE_BAND = 18; // a one-sided ledge (a gold string) takes back anything up to this far behind it
  // how far a point was in front of a one-sided ledge a step ago (the ledge has moved by hv since): from behind, it lets
  // things through like a one-way floor; from in front, it holds them however fast it moves
  function prevSd(pl, px, py) {
    const u = clamp(((px - pl.x1) * pl.dx + (py - pl.y1) * pl.dy) * pl.invL2, 0, 1);
    const vx = pl.hv[0] + (pl.hv[2] - pl.hv[0]) * u, vy = pl.hv[1] + (pl.hv[3] - pl.hv[1]) * u;
    return (px - pl.x1 + vx) * pl.nx + (py - pl.y1 + vy) * pl.ny;
  }

  function World(level, opts) {
    opts = opts || {};
    this.level = level;
    // a level may be larger than one screen: taller (a long way down or up) or wider (a long way across)
    this.W = level.size ? level.size.w : W; this.H = level.size ? level.size.h : H;
    this.cosmetic = opts.cosmetic !== false;
    this.t = 0; this.n = 0;
    this.events = [];
    this.status = 'play';
    this.cuts = 0;
    this.puppets = level.puppets.map((d, i) => makePuppet(d, i));
    this.weights = (level.weights || []).map((d, i) => makeWeight(d, i));
    this.planks = (level.planks || []).map((d, i) => makePlank(d, i));
    this.platforms = (level.platforms || []).map((d, i) => makePlatform(d, i));
    // doors stand on platforms flagged 'door'; a level may have several
    const defs = level.doors || (level.door ? [level.door] : []);
    this.doors = defs.map((dd, i) => {
      const cands = this.platforms.filter((q) => q.door && dd.x >= q.minx - 1 && dd.x <= q.maxx + 1);
      const pl = dd.pl != null ? this.platforms[dd.pl] : cands[0] || this.platforms.find((q) => q.door);
      const y = pl.y1 + ((dd.x - pl.x1) / (pl.dx || 1)) * pl.dy - PLAT_R;
      return { id: i, x: dd.x, y, w: 38, h: 66, plat: pl.idx };
    });
    this.door = this.doors[0] || null;
    // wires from a pressure plate: [plate, gate] - a gate opens (or with 'inv' closes) while any of its plates is pressed
    // ('and': only while all of them are); [plate, 's3'] - the plate opens the latch of string 3 (a grey cable no blade
    // of the player can cut); [plate, 'r0'] - rig 0 stands still until the plate is pressed
    for (const wv of level.wires || []) {
      const a = this.platforms[wv[0]];
      if (!a) continue;
      if (typeof wv[1] === 'string') {
        const k = +wv[1].slice(1);
        if (wv[1][0] === 's') a.rel.push(k); else if (wv[1][0] === 'r') a.runs.push(k); else if (wv[1][0] === 'f') (a.fans = a.fans || []).push(k);
        continue;
      }
      const b = this.platforms[wv[1]];
      if (b) { a.gates.push(b.idx); b.plates.push(a.idx); }
    }
    for (const pl of this.platforms) {
      if (pl.gate && pl.inv) pl.off = true;
      if (!pl.plate) continue;
      // the ledge a plate lies on: resting on the plate counts as resting on that ledge (a door ledge too)
      const mx = (pl.x1 + pl.x2) / 2, my = (pl.y1 + pl.y2) / 2;
      let bd = 1e9, up = 1e9;
      for (const q of this.platforms) {
        if (q === pl || q.plate || mx < q.minx - 2 || mx > q.maxx + 2) continue;
        const yq = q.y1 + ((mx - q.x1) / (q.dx || 1)) * q.dy, d = yq - my;
        if (d >= 0 && d < 16 && d < bd) { bd = d; pl.base = q.idx; }
        if (d < 0 && d > -16) up = Math.min(up, -d);
      }
      // a plate under a ledge, with nothing under it, is pressed from below (a balloon pushes it up)
      if (pl.base < 0 && up < 16) pl.face = -1;
    }
    this.hasPlates = this.platforms.some((q) => q.plate);
    // a plate can open the hole of a sandbag: [plate, 'b0']
    for (const wv of level.wires || []) if (typeof wv[1] === 'string' && wv[1][0] === 'b' && this.platforms[wv[0]]) (this.platforms[wv[0]].bags = this.platforms[wv[0]].bags || []).push(+wv[1].slice(1));
    // gold strings lie among the ledges as one-sided segments (two for a string, one for a ledge on springs), after the
    // level's own ledges so that every index a level uses stays the same
    this.harps = (level.harps || []).map((d, i) => makeHarp(d, i));
    for (const h of this.harps) {
      for (let k = 0; k < (h.kind === 'ledge' ? 1 : 2); k++) {
        const pl = makePlatform([h.x1, h.y1, h.x2, h.y2], this.platforms.length);
        pl.harp = h.id; pl.one = true; pl.r = h.kind === 'ledge' ? PLAT_R : 3; pl.mu = 0.9; pl.hv = [0, 0, 0, 0];
        this.platforms.push(pl); h.segs.push(pl.idx);
      }
      this.placeHarp(h);
      for (const k of h.segs) this.platforms[k].hv = [0, 0, 0, 0];
    }
    // a circus hoop: { x, y, r, ang, to }: a ring standing across the stage, seen edge on (ang: the line between the two
    // places its rim crosses the stage, 90 = upright). The rim is hard: two knobs that throw off whatever touches them. A
    // puppet that flies through between them lights it, and it does what a plate does: to [gate, 's' latch, 'r' rig, 'f' fan]
    this.hoops = (level.hoops || []).map((d, i) => {
      const a = ((d.ang != null ? d.ang : 90) * Math.PI) / 180, ux = Math.cos(a), uy = Math.sin(a), r = d.r || 30;
      const h = { id: i, x: d.x, y: d.y, r, ux, uy, ax: d.x - ux * r, ay: d.y - uy * r, bx: d.x + ux * r, by: d.y + uy * r, done: false, doneT: -9, hitT: -9, rims: [], gates: [], rel: [], runs: [], fans: [], bags: [] };
      for (const e of [[h.ax, h.ay], [h.bx, h.by]]) {
        const pl = makePlatform([e[0] + uy * 0.8, e[1] - ux * 0.8, e[0] - uy * 0.8, e[1] + ux * 0.8], this.platforms.length);
        pl.rim = i; pl.r = 3.5; pl.mu = 0.35; this.platforms.push(pl); h.rims.push(pl.idx);
      }
      for (const tg of [].concat(d.to != null ? d.to : [])) {
        if (typeof tg === 'number') { const g = this.platforms[tg]; if (g) { h.gates.push(g.idx); (g.hoops = g.hoops || []).push(i); } }
        else if (tg[0] === 's') h.rel.push(+tg.slice(1)); else if (tg[0] === 'r') h.runs.push(+tg.slice(1)); else if (tg[0] === 'f') h.fans.push(+tg.slice(1)); else if (tg[0] === 'b') h.bags.push(+tg.slice(1));
      }
      return h;
    });
    // a little curtain: { x1, x2, y1, y2, side, n }: cloth hung from a rail at y1 between x1 and x2, down to y2, in n folds
    // that stop whatever runs into them; a white ring (a handle with curtain: k) gathers it towards side ('l' or 'r')
    this.curtains = (level.curtains || []).map((d, i) => {
      const n = d.n || 6, c = { id: i, x1: d.x1, x2: d.x2, y1: d.y1, y2: d.y2, side: d.side === 'l' ? -1 : 1, n, bunch: d.bunch || 3.2, g: 0, folds: [] };
      for (let k = 0; k < n; k++) {
        const pl = makePlatform([d.x1, d.y1 + 3, d.x1, d.y2], this.platforms.length);
        pl.fold = i; pl.r = 3; pl.mu = 0.9; this.platforms.push(pl); c.folds.push(pl.idx);
      }
      return c;
    });
    for (const c of this.curtains) this.placeCurtain(c, 0, true);
    // hook: [x, y, anchorX?, anchorY?] - a red hook hanging on its own string from the bar (or pinned when no anchor)
    // a carriage the player leads by its white ring has a state of its own: each world keeps its own copy of it
    this.rigs = (level.rigs || []).map((r) => (r.t === 'car' ? Object.assign({}, r, { x: r.x0, target: r.x0, moving: false }) : r));
    this.cars = [];
    this.rigs.forEach((r, k) => { if (r.t === 'car') this.cars.push(k); });
    if (!this.cars.length) this.cars = null;
    // a rig wired to a plate waits; its clock starts when the plate goes down
    this.rigT0 = this.rigs.map(() => 0);
    for (const pl of this.platforms) for (const k of pl.runs) if (k < this.rigT0.length) this.rigT0[k] = Infinity;
    for (const h of this.hoops) for (const k of h.runs) if (k < this.rigT0.length) this.rigT0[k] = Infinity;
    // ledges carried by rigs: a lift, a shuttle, a seat on a wheel
    this.movers = (level.movers || []).map((m) => {
      const pl = this.platforms[m.pl], r = this.rigs[m.rig];
      pl.mover = true; r.plat = true;
      return { pl: m.pl, rig: m.rig, ang: m.ang || 0, x1: pl.x1, y1: pl.y1, x2: pl.x2, y2: pl.y2, a0: rigAnchor(r, m, 0) };
    });
    // blades cut any string that runs into them; on a rig they travel (a carriage) or turn (a wheel)
    // on a weight: a knife sticking out of a swinging sandbag, pointing away from the string it hangs on
    this.blades = (level.blades || []).map((b, i) => (Array.isArray(b) ? { id: i, x1: b[0], y1: b[1], x2: b[2], y2: b[3] }
      : { id: i, rig: b.rig, w: b.w, side: b.side || 1, dx: b.dx || 0, dy: b.dy || 0, len: b.len || 26, ang: b.ang != null ? b.ang : 90, at: b.at || 0, r0: b.r0 || 0, ux: 0, uy: 1, x1: 0, y1: 0, x2: 0, y2: 0 }));
    this.wBlades = this.blades.some((b) => b.w != null);
    // the puppeteer's own thread: it holds the hand (a rig); cut it and every string on that hand lets go at once
    this.master = level.master ? { rig: level.master.rig, alive: true, t: -9 } : null;
    this.hooks = (level.hooks || []).map((h, i) => {
      if (!Array.isArray(h) && h.k != null) {
        const b = this.planks[h.k], u = h.u != null ? h.u : 0.5, ax = b.ax + (b.bx - b.ax) * u, ay = b.ay + (b.by - b.ay) * u;
        return { id: i, beam: h.k, bu: u, x: ax, y: ay + h.len, r: 18, ax, ay, len: h.len, state: 'ready', sid: -1, t: -9 };
      }
      if (!Array.isArray(h)) {
        // a hook riding a carriage: { rig, dx, len } — it hangs straight down from the moving anchor
        const a = rigAnchor(this.rigs[h.rig], h, 0);
        return { id: i, rig: h.rig, dx: h.dx || 0, ang: h.ang || 0, x: a[0], y: a[1] + h.len, r: 18, ax: a[0], ay: a[1], len: h.len, state: 'ready', sid: -1, t: -9 };
      }
      // [x, y, anchorX, anchorY, k, rest]: with k the hook hangs on rubber and bounces whoever it catches
      const ax = h[2] != null ? h[2] : h[0], ay = h[3] != null ? h[3] : (h[2] != null ? BAR_Y : h[1]);
      return { id: i, x: h[0], y: h[1], r: 18, ax, ay, len: Math.hypot(h[0] - ax, h[1] - ay), k: h[4] || 0, rest: h[5] || 1, state: 'ready', sid: -1, t: -9 };
    });
    this.sparks = (level.sparks || []).map((s, i) => ({ id: i, x: s[0], y: s[1], r: 13, taken: false, t: -9 }));
    this.strings = [];
    for (const sd of level.strings) this.addStringDef(sd);
    for (const pl of this.platforms) for (const k of pl.rel) if (this.strings[k]) this.strings[k].latch = pl.idx;
    for (const h of this.hoops) for (const k of h.rel) if (this.strings[k]) this.strings[k].latchHoop = h.id;
    // an open palm (puppet 'palm': 'lh' or 'rh'): a small white ring on her hand; a free puppet who flies past takes it,
    // and from then on the two hold hands
    this.palms = [];
    level.puppets.forEach((d, i) => { if (d.palm) this.palms.push({ id: this.palms.length, pid: i, part: PART[d.palm], state: 'open', sid: -1, t: -9 }); });
    // the wings: { y1, y2 }: cloth at both sides of the stage between y1 and y2; whatever flies free off one side
    // comes back in from behind the other
    this.wings = level.wings ? { y1: level.wings.y1 != null ? level.wings.y1 : BAR_Y, y2: level.wings.y2 != null ? level.wings.y2 : this.H, m: 16 } : null;
    // skittles: { x, y, h, m, lean }: one stands on the ledge at height y (its foot at x), h tall; it stands still until
    // something knocks it (a puppet, a sandbag, another skittle), then it falls as a rigid rod, and it can press a plate
    this.pins = (level.pins || []).map((d, i) => {
      const r = d.r || 5.5, h = d.h || 36, a = ((d.lean || 0) * Math.PI) / 180, ax = d.x, ay = d.y - PLAT_R - r, bx = ax + Math.sin(a) * h, by = ay - Math.cos(a) * h;
      return { id: i, ax, ay, bx, by, pax: ax, pay: ay, pbx: bx, pby: by, len: h, r, im: 1 / (d.m || 4), up: true, t: -9, gA: 0, gB: 0, hitT: -9, fell: false };
    });
    this.hardening = this.strings.some((q) => q.hT != null);
    // a wind machine: { x, y, ang, len, w, f }: it blows along ang over a strip len long and w wide, weaker far away;
    // a fan wired to a plate waits for it
    this.fans = (level.fans || []).map((f, i) => {
      const a = ((f.ang || 0) * Math.PI) / 180;
      return { id: i, x: f.x, y: f.y, ux: Math.cos(a), uy: Math.sin(a), len: f.len || 240, w: f.w || 90, f: f.f || 900, on: true, onT: 0 };
    });
    for (const pl of this.platforms) for (const k of pl.fans || []) if (this.fans[k]) this.fans[k].on = false;
    for (const h of this.hoops) for (const k of h.fans) if (this.fans[k]) this.fans[k].on = false;
    // a circus cannon: { x, y, ang, len, power, delay, aim: [from, to] }: a free puppet that drops into its muzzle is
    // loaded, and a moment later fired along the barrel; a white ring on the breech turns it (between from and to)
    this.cannons = (level.cannons || []).map((c, i) => ({ id: i, x: c.x, y: c.y, ang: c.ang, target: c.ang, len: c.len || 52, power: c.power || 720,
      delay: c.delay != null ? c.delay : 0.45, aim: c.aim || null, load: -1, loadT: -9, fired: 0, cool: -9 }));
    // water: { x1, x2, y, bottom }: a pool between two walls of the level; a valve (a handle of kind 'valve', pool: k)
    // lets water in or out, mark by mark: its pull is how far the surface stands above where it began
    this.pools = (level.pools || []).map((q, i) => ({ id: i, x1: q.x1, x2: q.x2, y0: q.y, y: q.y, bottom: q.bottom }));
    // a fly line: a white ring on a rope over wheels; pulling the ring down shortens the strings it is tied to (a hanging
    // ledge goes up), and it stays where it is left. { x, y, strings: [ids], max }
    // the ring clicks into marks (by default: up and all the way down) and runs there at its own pace, whatever the hand
    // a winch (kind 'winch') is the same rope worked by a crank instead of a ring: its marks may also let rope out (below 0)
    this.handles = (level.handles || []).map((h, i) => {
      const notches = h.notches || [0, h.max || 110], gaps = notches.slice(1).map((n, k) => Math.abs(n - notches[k])).filter((d) => d > 0);
      // a winch turns a quarter round for each mark: step is the rope one quarter winds
      return { id: i, kind: h.kind || 'ring', x: h.x, y: h.y, sx: h.sx, sy: h.sy, pipe: h.pipe, strings: h.strings || [], pool: h.pool, curtain: h.curtain, max: h.max || 110, notches, step: h.step || (gaps.length ? Math.min(...gaps) : 25), pull: 0, target: 0, v: h.v || (h.kind === 'valve' ? 46 : 150), moving: false };
    });
    for (const h of this.handles) for (const k of h.strings) { const st = this.strings[k]; if (st) { st.len0 = st.len; st.handle = h.id; } }
    // a pool with a valve can still rise or fall: a puppet waiting in it waits for the water, she is not stuck
    for (const q of this.pools) q.ctl = this.handles.some((h) => h.pool === q.id);
    // darkness: the lights of a dark stage (see lights()); with lightRule a hook catches only while it is lit
    this.lightDefs = level.dark ? [].concat(level.dark) : [];
    this.lanternW = new Set(this.lightDefs.filter((L) => L.weight != null).map((L) => L.weight));
    this.lightRule = !!level.lightRule;
    this.yanks = []; this.yankC = [];
    this.rigs.forEach((r, k) => { if (r.t === 'yank') this.yanks.push(k); });
    if (!this.yanks.length) this.yanks = null;
    this.chains = [];
    this.beamHooks = this.hooks.some((h) => h.beam != null);
    this.settle();
    if (this.beamHooks) this.moveBeamHooks();
    this.placeBlades(0);
    // a plate that something already rests on at the start is pressed from the start, quietly
    if (this.hasPlates) {
      this.checkPlates();
      for (const pl of this.platforms) { if (pl.plate && pl.pressed) pl.pressT = -9; if (pl.plate) pl.r = PLAT_R - plateSink(pl, this.t); if (pl.gate) pl.openT = -9; }
      this.events.length = 0;
    }
  }

  const G2T = (p) => [(p.x[LS] + p.x[RS] + p.x[LP] + p.x[RP]) / 4, (p.y[LS] + p.y[RS] + p.y[LP] + p.y[RP]) / 4];
  // ---- string ends: a fixed anchor, a puppet joint or a sandbag ----
  World.prototype.endOf = function (d) {
    if (d.k != null) return { t: 'k', id: d.k, u: d.u != null ? d.u : 0.5 };
    if (d.w != null) return { t: 'w', id: d.w };
    return { t: 'p', id: d.p, part: PART[d.at] };
  };
  World.prototype.ex = function (e) { if (e.t === 'k') { const b = this.planks[e.id]; return b.ax + (b.bx - b.ax) * e.u; } return e.t === 'a' ? e.x : e.t === 'p' ? this.puppets[e.id].x[e.part] : this.weights[e.id].x; };
  World.prototype.ey = function (e) { if (e.t === 'k') { const b = this.planks[e.id]; return b.ay + (b.by - b.ay) * e.u; } return e.t === 'a' ? e.y : e.t === 'p' ? this.puppets[e.id].y[e.part] : this.weights[e.id].y; };
  World.prototype.ew = function (e) {
    if (e.t === 'a') return 0;
    // a point on a beam: the inverse mass it has there (both ends share the push)
    if (e.t === 'k') { const b = this.planks[e.id], fa = 1 - e.u; return b.im * (fa * fa + e.u * e.u); }
    if (e.t === 'p') { const p = this.puppets[e.id]; return p.mode === 'phys' ? p.im[e.part] : 0; }
    const w = this.weights[e.id];
    return w.gone ? 0 : w.im;
  };
  World.prototype.emove = function (e, dx, dy) {
    if (e.t === 'k') {
      // move that point of the beam by (dx, dy): its two ends share it
      const b = this.planks[e.id], fa = 1 - e.u, fb = e.u, q = 1 / (fa * fa + fb * fb);
      b.ax += dx * fa * q; b.ay += dy * fa * q; b.bx += dx * fb * q; b.by += dy * fb * q;
      return;
    }
    if (e.t === 'p') { const p = this.puppets[e.id]; p.x[e.part] += dx; p.y[e.part] += dy; }
    else if (e.t === 'w') { const w = this.weights[e.id]; w.x += dx; w.y += dy; }
  };
  World.prototype.touches = function (s, pid) {
    return (s.A.t === 'p' && s.A.id === pid) || (s.B.t === 'p' && s.B.id === pid);
  };

  // level string forms:
  //   { p, at, x, y? }                 a puppet joint hangs from the bar (or from x, y)
  //   { w, x, y? }                     a sandbag hangs from the bar
  //   { p, at, p2, at2 } / { w, p2 }   a link between two bodies
  //   { pul: [kx, ky], a: end, b: end } a rope over a pulley wheel
  World.prototype.addStringDef = function (sd) {
    let s;
    if (sd.pul) {
      // a rope from body A up over wheel K, along to wheel K2 and down to body B
      const A = this.endOf(sd.a), B = this.endOf(sd.b), kx = sd.pul[0], ky = sd.pul[1];
      const k2x = sd.pul[2] != null ? sd.pul[2] : kx, k2y = sd.pul[3] != null ? sd.pul[3] : ky;
      const span = Math.hypot(k2x - kx, k2y - ky);
      const len = Math.hypot(this.ex(A) - kx, this.ey(A) - ky) + span + Math.hypot(this.ex(B) - k2x, this.ey(B) - k2y) + (sd.slack || 0);
      s = { kind: 'pulley', A, B, K: { x: kx, y: ky }, K2: { x: k2x, y: k2y }, span, len };
      // which way it lies over the top (for drawing): +1 from left to right; over two wheels, toward the second one
      const ax0 = this.ex(A), bx0 = this.ex(B);
      s.wrap = span > 1 ? (k2x >= kx ? 1 : -1) : ax0 < kx || (ax0 === kx && bx0 > kx) ? 1 : -1;
    } else if (sd.p2 != null || sd.w2 != null) {
      const A = sd.w != null ? { t: 'w', id: sd.w } : this.endOf(sd);
      const B = sd.w2 != null ? { t: 'w', id: sd.w2 } : { t: 'p', id: sd.p2, part: PART[sd.at2] };
      const len = Math.hypot(this.ex(A) - this.ex(B), this.ey(A) - this.ey(B)) + (sd.slack || 0);
      s = { kind: 'link', A, B, len };
    } else {
      let ax = sd.x, ay = sd.y != null ? sd.y : BAR_Y;
      if (sd.rig != null) { const a = rigAnchor(this.rigs[sd.rig], sd, 0); ax = a[0]; ay = a[1]; }
      const A = { t: 'a', x: ax, y: ay }, B = this.endOf(sd);
      const len = Math.hypot(this.ex(B) - A.x, this.ey(B) - A.y) + (sd.slack || 0);
      s = { kind: 'fix', A, B, len };
      if (sd.rig != null) { s.rig = sd.rig; s.rdx = sd.dx || 0; s.rdy = sd.dy || 0; s.ang = sd.ang || 0; }
    }
    // a cable: grey, the player's swipe passes through it; only its latch (or a blade) lets go
    if (sd.cable) s.cable = true;
    // a string that hardens: grey creeps down it from its fixed end, from time hfrom to time harden; only the red part
    // below the grey can be cut, and once the grey reaches the body it is a cable
    if (sd.harden != null) { s.hT = sd.harden; s.h0 = sd.hfrom || 0; }
    // rubber: rests at a fraction of the drawn length and pulls back like a spring
    if (sd.elastic) {
      s.elastic = true;
      s.k = typeof sd.elastic === 'number' ? sd.elastic : 160;
      s.len = s.len * (sd.rest != null ? sd.rest : 1);
    }
    this.pushString(s);
  };
  World.prototype.pushString = function (s) {
    s.id = this.strings.length; s.alive = true; s.t = s.t || 0; if (s.hook == null) s.hook = -1;
    // legacy aliases used by the renderer and tests
    const body = s.B.t === 'p' ? s.B : s.A.t === 'p' ? s.A : null;
    s.pup = body ? body.id : -1; s.part = body ? body.part : 0;
    s.ax = s.kind === 'pulley' ? s.K.x : s.A.t === 'a' ? s.A.x : null;
    s.ay = s.kind === 'pulley' ? s.K.y : s.A.t === 'a' ? s.A.y : null;
    this.strings.push(s);
    return s;
  };

  World.prototype.settle = function () {
    for (let k = 0; k < 300; k++) this.physics(0.9);
    for (let k = 0; k < 2400; k++) {
      this.physics(k < 1600 ? 0.975 : 0.9);
      if (k % 20 === 0) {
        let m = 0;
        for (const p of this.puppets) for (let i = 0; i < NP; i++) m = Math.max(m, Math.abs(p.x[i] - p.px[i]) + Math.abs(p.y[i] - p.py[i]));
        for (const w of this.weights) m = Math.max(m, Math.abs(w.x - w.px) + Math.abs(w.y - w.py));
        for (const b of this.planks) m = Math.max(m, Math.abs(b.ax - b.pax) + Math.abs(b.ay - b.pay));
        if (m < 2e-5) break;
      }
    }
    for (const p of this.puppets) { p.px.set(p.x); p.py.set(p.y); }
    for (const w of this.weights) { w.px = w.x; w.py = w.y; }
    for (const b of this.planks) { b.pax = b.ax; b.pay = b.ay; b.pbx = b.bx; b.pby = b.by; }
  };

  // point (x, y, radius) against a seesaw: the plank itself and a short lip standing up at each end.
  // Each contact says how the push is shared between the plank's two ends (fa, fb).
  const LIP = 12;
  function segContact(x1, y1, x2, y2, x, y, RR, out, fa1, fb1, fa2, fb2) {
    const dx = x2 - x1, dy = y2 - y1, L2 = dx * dx + dy * dy;
    let t = ((x - x1) * dx + (y - y1) * dy) / L2;
    t = t < 0 ? 0 : t > 1 ? 1 : t;
    const cx = x1 + t * dx, cy = y1 + t * dy;
    let nx = x - cx, ny = y - cy;
    const d2 = nx * nx + ny * ny;
    if (d2 >= RR * RR) return;
    let d = Math.sqrt(d2);
    if (d < 1e-6) { const L = Math.sqrt(L2); nx = dy / L; ny = -dx / L; if (ny > 0) { nx = -nx; ny = -ny; } d = 0; } else { nx /= d; ny /= d; }
    out.push({ nx, ny, pen: RR - d, fa: fa1 + (fa2 - fa1) * t, fb: fb1 + (fb2 - fb1) * t, t: fa1 === 1 && fa2 === 1 ? 0 : fb1 === 1 && fb2 === 1 ? 1 : t });
  }
  function plankHits(b, x, y, R, out) {
    out.length = 0;
    const RR = R + b.r;
    if (x < Math.min(b.ax, b.bx) - RR - LIP || x > Math.max(b.ax, b.bx) + RR + LIP || y < Math.min(b.ay, b.by) - RR - LIP || y > Math.max(b.ay, b.by) + RR + LIP) return out;
    segContact(b.ax, b.ay, b.bx, b.by, x, y, RR, out, 1, 0, 0, 1);
    const dx = b.bx - b.ax, dy = b.by - b.ay, L = Math.sqrt(dx * dx + dy * dy) || 1;
    let ux = dy / L, uy = -dx / L;
    if (uy > 0) { ux = -ux; uy = -uy; }
    if (b.lipA) segContact(b.ax, b.ay, b.ax + ux * LIP, b.ay + uy * LIP, x, y, 3 + R, out, 1, 0, 1, 0);
    if (b.lipB) segContact(b.bx, b.by, b.bx + ux * LIP, b.by + uy * LIP, x, y, 3 + R, out, 0, 1, 0, 1);
    return out;
  }
  const HITS = [];
  // a round body (x, y, R) against a skittle: the push out of it, and where along it (u: 0 its foot, 1 its top)
  function pinHit(q, x, y, R) {
    const RR = R + q.r;
    if (x < Math.min(q.ax, q.bx) - RR || x > Math.max(q.ax, q.bx) + RR || y < Math.min(q.ay, q.by) - RR || y > Math.max(q.ay, q.by) + RR) return null;
    const dx = q.bx - q.ax, dy = q.by - q.ay, L2 = dx * dx + dy * dy || 1e-9;
    let u = ((x - q.ax) * dx + (y - q.ay) * dy) / L2;
    u = u < 0 ? 0 : u > 1 ? 1 : u;
    let nx = x - (q.ax + dx * u), ny = y - (q.ay + dy * u);
    const d2 = nx * nx + ny * ny;
    if (d2 >= RR * RR) return null;
    const d = Math.sqrt(d2);
    if (d < 1e-6) { nx = 0; ny = -1; } else { nx /= d; ny /= d; }
    return { nx, ny, pen: RR - d, u };
  }

  World.prototype.physics = function (damp) {
    const g = G * DT2;
    const pups = this.puppets, plats = this.platforms, wts = this.weights, planks = this.planks, pools = this.pools.length ? this.pools : null;
    let i, k, it;
    for (const p of pups) {
      if (p.mode !== 'phys') continue;
      for (i = 0; i < NP; i++) {
        let vx = (p.x[i] - p.px[i]) * damp, vy = (p.y[i] - p.py[i]) * damp, ay = g;
        if (pools) { const f = this.wet(p.x[i], p.y[i], p.r[i]); if (f > 0) { const q = 1 - WDRAG * f; vx *= q; vy *= q; ay = g * (1 - BUOY[i] * f); } }
        p.px[i] = p.x[i]; p.py[i] = p.y[i];
        p.x[i] += vx; p.y[i] += vy + ay;
        p.cn[i] = 0; p.cd[i] = 0; p.vset[i] = 0;
      }
      // centre-of-mass velocity before collisions (used by trampolines)
      let mx = 0, my = 0, ms = 0;
      for (i = 0; i < NP; i++) { const m = 1 / p.im[i]; mx += (p.x[i] - p.px[i]) * m; my += (p.y[i] - p.py[i]) * m; ms += m; }
      p.vcx = mx / ms; p.vcy = my / ms;
      // swept test against platform centre lines (anti-tunnelling)
      for (i = 0; i < NP; i++) {
        const ox = p.px[i], oy = p.py[i], nx0 = p.x[i], ny0 = p.y[i];
        const mv = Math.abs(nx0 - ox) + Math.abs(ny0 - oy);
        if (mv < 4) continue;
        for (const pl of plats) {
          if (pl.off) continue;
          const t = segHit(ox, oy, nx0, ny0, pl.x1, pl.y1, pl.x2, pl.y2);
          if (t < 0) continue;
          if (pl.one && prevSd(pl, ox, oy) < -1) continue;
          const hx = ox + (nx0 - ox) * t, hy = oy + (ny0 - oy) * t;
          const side = pl.one || (ox - pl.x1) * pl.nx + (oy - pl.y1) * pl.ny >= 0 ? 1 : -1;
          const R = p.r[i] + pl.r + 0.5;
          p.x[i] = hx + pl.nx * side * R; p.y[i] = hy + pl.ny * side * R;
          break;
        }
      }
    }
    for (const w of wts) {
      if (w.gone) continue;
      const dmp = w.lift ? damp * 0.93 : damp;
      let vx = (w.x - w.px) * dmp, vy = (w.y - w.py) * dmp, ay = w.lift ? -g * w.lift : g;
      // a sandbag sinks slowly; a balloon pops up
      if (pools) { const f = this.wet(w.x, w.y, w.r); if (f > 0) { const q = 1 - WDRAG * f; vx *= q; vy *= q; ay -= g * (w.lift ? 1.5 : 0.62) * f; } }
      w.px = w.x; w.py = w.y; w.x += vx; w.y += vy + ay;
      w.cn = 0; w.cd = 0; w.vset = 0;
      if (Math.abs(vx) + Math.abs(vy) > 4) {
        for (const pl of plats) {
          if (pl.off) continue;
          const t = segHit(w.px, w.py, w.x, w.y, pl.x1, pl.y1, pl.x2, pl.y2);
          if (t < 0) continue;
          if (pl.one && prevSd(pl, w.px, w.py) < -1) continue;
          const hx = w.px + (w.x - w.px) * t, hy = w.py + (w.y - w.py) * t;
          const side = pl.one || (w.px - pl.x1) * pl.nx + (w.py - pl.y1) * pl.ny >= 0 ? 1 : -1;
          w.x = hx + pl.nx * side * (w.r + pl.r + 0.5); w.y = hy + pl.ny * side * (w.r + pl.r + 0.5);
          break;
        }
      }
    }
    for (const b of planks) {
      const avx = (b.ax - b.pax) * 0.995, avy = (b.ay - b.pay) * 0.995, bvx = (b.bx - b.pbx) * 0.995, bvy = (b.by - b.pby) * 0.995;
      b.pax = b.ax; b.pay = b.ay; b.pbx = b.bx; b.pby = b.by;
      b.ax += avx; b.ay += avy + g; b.bx += bvx; b.by += bvy + g;
    }
    for (const q of this.pins) {
      q.gA = 0; q.gB = 0;
      if (q.up) continue;
      const avx = (q.ax - q.pax) * 0.998, avy = (q.ay - q.pay) * 0.998, bvx = (q.bx - q.pbx) * 0.998, bvy = (q.by - q.pby) * 0.998;
      q.pax = q.ax; q.pay = q.ay; q.pbx = q.bx; q.pby = q.by;
      q.ax += avx; q.ay += avy + g; q.bx += bvx; q.by += bvy + g;
    }
    this.springs();
    if (this.fans.length) this.blow();
    for (it = 0; it < ITER; it++) {
      for (const p of pups) {
        if (p.mode !== 'phys') continue;
        const x = p.x, y = p.y, im = p.im;
        for (const b of p.bones) {
          const a = b[0], c = b[1];
          const dx = x[c] - x[a], dy = y[c] - y[a];
          const d = Math.sqrt(dx * dx + dy * dy) || 1e-9;
          const df = (d - b[2]) / (d * (im[a] + im[c]));
          x[a] += dx * df * im[a]; y[a] += dy * df * im[a];
          x[c] -= dx * df * im[c]; y[c] -= dy * df * im[c];
        }
        for (const b of p.mins) {
          const a = b[0], c = b[1];
          const dx = x[c] - x[a], dy = y[c] - y[a];
          const d = Math.sqrt(dx * dx + dy * dy) || 1e-9;
          if (d >= b[2]) continue;
          const df = (d - b[2]) / (d * (im[a] + im[c]));
          x[a] += dx * df * im[a]; y[a] += dy * df * im[a];
          x[c] -= dx * df * im[c]; y[c] -= dy * df * im[c];
        }
      }
      this.solveStrings();
      this.solvePlanks();
      if (this.pins.length) this.solvePins();
      for (const p of pups) {
        if (p.mode !== 'phys') continue;
        const x = p.x, y = p.y;
        for (const pl of plats) {
          if (pl.off) continue;
          const band = pl.one ? ONE_BAND : 0;
          for (i = 0; i < NP; i++) {
            const R = p.r[i] + pl.r;
            const qx = x[i], qy = y[i];
            if (qx < pl.minx - R - band || qx > pl.maxx + R + band || qy < pl.miny - R - band || qy > pl.maxy + R + band) continue;
            let t = ((qx - pl.x1) * pl.dx + (qy - pl.y1) * pl.dy) * pl.invL2;
            let nx, ny, pen;
            if (pl.one && t > 0 && t < 1) {
              // a gold string has one side: whatever is just behind it is put back on top
              const sd = (qx - pl.x1) * pl.nx + (qy - pl.y1) * pl.ny;
              if (sd >= R || sd < -R - band || (sd < 0 && prevSd(pl, p.px[i], p.py[i]) < -1)) continue;
              nx = pl.nx; ny = pl.ny; pen = R - sd;
            } else {
              t = t < 0 ? 0 : t > 1 ? 1 : t;
              const cx = pl.x1 + t * pl.dx, cy = pl.y1 + t * pl.dy;
              nx = qx - cx; ny = qy - cy;
              const d2 = nx * nx + ny * ny;
              if (d2 >= R * R) continue;
              let d = Math.sqrt(d2);
              if (d < 1e-6) {
                const side = pl.one || (p.px[i] - pl.x1) * pl.nx + (p.py[i] - pl.y1) * pl.ny >= 0 ? 1 : -1;
                nx = pl.nx * side; ny = pl.ny * side; d = 0;
              } else { nx /= d; ny /= d; }
              pen = R - d;
            }
            if (!p.vset[i]) { p.vset[i] = 1; p.vpre[i] = (qx - p.px[i]) * nx + (qy - p.py[i]) * ny; }
            x[i] = qx + nx * pen; y[i] = qy + ny * pen;
            p.cn[i] = 1; p.cnx[i] = nx; p.cny[i] = ny; p.cd[i] += pen; p.cpl[i] = pl.idx;
          }
          // platform ends poking into limbs / torso (a gold string's pegs and bend are too thin to)
          if (pl.harp != null) continue;
          for (let e = 0; e < 2; e++) {
            const ex = e ? pl.x2 : pl.x1, ey = e ? pl.y2 : pl.y1;
            for (const cb of CBONES) {
              const a = cb[0], c = cb[1], R = cb[2] * p.s + pl.r;
              const ax = x[a], ay = y[a], dx = x[c] - ax, dy = y[c] - ay;
              const L2 = dx * dx + dy * dy;
              if (L2 < 1e-6) continue;
              const t = ((ex - ax) * dx + (ey - ay) * dy) / L2;
              if (t <= 0.04 || t >= 0.96) continue;
              const qx = ax + t * dx, qy = ay + t * dy;
              let nx = qx - ex, ny = qy - ey;
              const d2 = nx * nx + ny * ny;
              if (d2 >= R * R) continue;
              const d = Math.sqrt(d2) || 1e-6; nx /= d; ny /= d;
              const pen = R - d, wa = 1 - t, wb = t, q = pen / (wa * wa + wb * wb);
              x[a] += nx * q * wa; y[a] += ny * q * wa; x[c] += nx * q * wb; y[c] += ny * q * wb;
            }
          }
        }
        // puppets on seesaws: both the joint and the plank give way
        for (const b of planks) {
          for (i = 0; i < NP; i++) {
            for (const h of plankHits(b, x[i], y[i], p.r[i], HITS)) {
              const wp = p.im[i], wa = b.im * h.fa, wb = b.im * h.fb, W = wp + wa * h.fa + wb * h.fb;
              const lam = h.pen / W;
              if (!p.vset[i]) { p.vset[i] = 1; p.vpre[i] = (x[i] - p.px[i]) * h.nx + (y[i] - p.py[i]) * h.ny; }
              x[i] += h.nx * lam * wp; y[i] += h.ny * lam * wp;
              b.ax -= h.nx * lam * wa; b.ay -= h.ny * lam * wa; b.bx -= h.nx * lam * wb; b.by -= h.ny * lam * wb;
              p.cn[i] = 1; p.cnx[i] = h.nx; p.cny[i] = h.ny; p.cd[i] += h.pen * wp / W; p.cpl[i] = -1 - b.id;
            }
          }
        }
        // puppets against skittles: a touch knocks a standing one over
        for (const q of this.pins) {
          for (i = 0; i < NP; i++) {
            const h = pinHit(q, x[i], y[i], p.r[i]);
            if (!h) continue;
            if (q.up) this.knock(q, p.id);
            this.pinPush(q, h, p.im[i], (dx, dy) => { x[i] += dx; y[i] += dy; });
          }
        }
      }
      // sandbags against ledges, seesaws and puppets
      for (const w of wts) {
        if (w.gone) continue;
        for (const pl of plats) {
          if (pl.off) continue;
          const R = w.r + pl.r, band = pl.one ? ONE_BAND : 0;
          if (w.x < pl.minx - R - band || w.x > pl.maxx + R + band || w.y < pl.miny - R - band || w.y > pl.maxy + R + band) continue;
          let t = ((w.x - pl.x1) * pl.dx + (w.y - pl.y1) * pl.dy) * pl.invL2;
          let nx, ny, pen;
          if (pl.one && t > 0 && t < 1) {
            const sd = (w.x - pl.x1) * pl.nx + (w.y - pl.y1) * pl.ny;
            if (sd >= R || sd < -R - band || (sd < 0 && prevSd(pl, w.px, w.py) < -1)) continue;
            nx = pl.nx; ny = pl.ny; pen = R - sd;
          } else {
            t = t < 0 ? 0 : t > 1 ? 1 : t;
            const cx = pl.x1 + t * pl.dx, cy = pl.y1 + t * pl.dy;
            nx = w.x - cx; ny = w.y - cy;
            const d2 = nx * nx + ny * ny;
            if (d2 >= R * R) continue;
            let d = Math.sqrt(d2);
            if (d < 1e-6) { nx = pl.nx; ny = pl.ny; d = 0; } else { nx /= d; ny /= d; }
            pen = R - d;
          }
          if (!w.vset) { w.vset = 1; w.vpre = (w.x - w.px) * nx + (w.y - w.py) * ny; }
          w.x += nx * pen; w.y += ny * pen;
          w.cn = 1; w.cnx = nx; w.cny = ny; w.cd += pen; w.cpl = pl.idx;
        }
        for (const b of planks) {
          for (const h of plankHits(b, w.x, w.y, w.r, HITS)) {
            const wa = b.im * h.fa, wb = b.im * h.fb, W = w.im + wa * h.fa + wb * h.fb, lam = h.pen / W;
            if (!w.vset) { w.vset = 1; w.vpre = (w.x - w.px) * h.nx + (w.y - w.py) * h.ny; }
            w.x += h.nx * lam * w.im; w.y += h.ny * lam * w.im;
            b.ax -= h.nx * lam * wa; b.ay -= h.ny * lam * wa; b.bx -= h.nx * lam * wb; b.by -= h.ny * lam * wb;
            w.cn = 1; w.cnx = h.nx; w.cny = h.ny; w.cd += h.pen * w.im / W; w.cpl = -1 - b.id;
          }
        }
        for (const p of pups) {
          if (p.mode !== 'phys') continue;
          for (i = 0; i < NP; i++) {
            const dx = p.x[i] - w.x, dy = p.y[i] - w.y, R = w.r + p.r[i], d2 = dx * dx + dy * dy;
            if (d2 >= R * R || d2 < 1e-9) continue;
            const d = Math.sqrt(d2), df = (R - d) / (d * (w.im + p.im[i]));
            p.x[i] += dx * df * p.im[i]; p.y[i] += dy * df * p.im[i];
            w.x -= dx * df * w.im; w.y -= dy * df * w.im;
          }
        }
        for (const q of this.pins) {
          const h = pinHit(q, w.x, w.y, w.r);
          if (!h) continue;
          if (q.up) this.knock(q, -1);
          this.pinPush(q, h, w.im, (dx, dy) => { w.x += dx; w.y += dy; });
        }
      }
      // puppet vs puppet
      for (let a = 0; a < pups.length; a++) {
        const A = pups[a];
        if (A.mode !== 'phys') continue;
        for (let b = a + 1; b < pups.length; b++) {
          const B = pups[b];
          if (B.mode !== 'phys') continue;
          for (i = 0; i < NP; i++) {
            for (k = 0; k < NP; k++) {
              const dx = B.x[k] - A.x[i], dy = B.y[k] - A.y[i], R = A.r[i] + B.r[k];
              const d2 = dx * dx + dy * dy;
              if (d2 >= R * R || d2 < 1e-9) continue;
              const d = Math.sqrt(d2), df = (d - R) / (d * (A.im[i] + B.im[k]));
              A.x[i] += dx * df * A.im[i]; A.y[i] += dy * df * A.im[i];
              B.x[k] -= dx * df * B.im[k]; B.y[k] -= dy * df * B.im[k];
            }
          }
        }
      }
    }
    // friction, impacts, trampolines
    for (const p of pups) {
      if (p.mode !== 'phys') continue;
      let pad = null, padVin = 0, padX = 0, padY = 0, breakAt = -1;
      for (i = 0; i < NP; i++) {
        if (!p.cn[i]) continue;
        const nx = p.cnx[i], ny = p.cny[i];
        const onPlank = p.cpl[i] < 0, pl = onPlank ? null : plats[p.cpl[i]];
        let vx = p.x[i] - p.px[i], vy = p.y[i] - p.py[i];
        // friction acts on the velocity relative to the surface (a seesaw moves)
        let sx = 0, sy = 0;
        if (pl && (pl.mover || pl.fold != null)) { sx = pl.vx; sy = pl.vy; }
        else if (pl && pl.hv) {
          // a gold string moves most at its bend, not at all at its pegs
          const u = clamp(((p.x[i] - pl.x1) * pl.dx + (p.y[i] - pl.y1) * pl.dy) * pl.invL2, 0, 1);
          sx = pl.hv[0] + (pl.hv[2] - pl.hv[0]) * u; sy = pl.hv[1] + (pl.hv[3] - pl.hv[1]) * u;
        }
        if (onPlank) {
          const b = planks[-1 - p.cpl[i]];
          const dx = b.bx - b.ax, dy = b.by - b.ay, L2 = dx * dx + dy * dy;
          const t = clamp(((p.x[i] - b.ax) * dx + (p.y[i] - b.ay) * dy) / L2, 0, 1);
          sx = (b.ax - b.pax) * (1 - t) + (b.bx - b.pbx) * t; sy = (b.ay - b.pay) * (1 - t) + (b.by - b.pby) * t;
        }
        const rx = vx - sx, ry = vy - sy;
        const vn = rx * nx + ry * ny;
        const tx = rx - vn * nx, ty = ry - vn * ny, vt = Math.sqrt(tx * tx + ty * ty);
        const vin = p.vpre[i];
        if (pl && pl.pad) {
          vx = tx * 0.995 + vn * nx; vy = ty * 0.995 + vn * ny;
          if (vin < padVin) { pad = pl; padVin = vin; padX = p.x[i]; padY = p.y[i]; }
        } else {
          const mu = pl ? pl.mu : planks[-1 - p.cpl[i]].mu;
          const fr = mu * p.cd[i], q = vt > fr ? (vt - fr) / vt : 0;
          vx = sx + tx * q + vn * nx; vy = sy + ty * q + vn * ny;
          if (vin < -3.2 && this.t - p.lastImpact > 0.12 && this.n > 0) {
            p.lastImpact = this.t;
            this.events.push({ type: 'impact', x: p.x[i], y: p.y[i], v: -vin / DT, id: p.id, pl: p.cpl[i] });
            if (pl && pl.harp != null) this.harps[pl.harp].hitT = this.t;
          }
          if (p.fragile && -vin / DT > BREAK_V && this.n > 0 && !(pl && pl.harp != null) && breakAt < 0) breakAt = i;
        }
        p.px[i] = p.x[i] - vx; p.py[i] = p.y[i] - vy;
      }
      if (breakAt >= 0) { this.shatter(p, breakAt); continue; }
      // a trampoline throws the whole body, not just the limb that touched it
      if (pad && this.t - (p.padT || -9) > 0.15) {
        const vn0 = p.vcx * pad.nx + p.vcy * pad.ny;
        if (vn0 < -1.2) {
          p.padT = this.t; pad.hitT = this.t;
          const e = pad.bounce, bx = p.vcx - (1 + e) * vn0 * pad.nx, by = p.vcy - (1 + e) * vn0 * pad.ny;
          let mx = 0, my = 0, ms = 0;
          for (i = 0; i < NP; i++) { const m = 1 / p.im[i]; mx += (p.x[i] - p.px[i]) * m; my += (p.y[i] - p.py[i]) * m; ms += m; }
          mx /= ms; my /= ms;
          for (i = 0; i < NP; i++) {
            const rx = (p.x[i] - p.px[i]) - mx, ry = (p.y[i] - p.py[i]) - my;
            p.px[i] = p.x[i] - (bx + rx * 0.4); p.py[i] = p.y[i] - (by + ry * 0.4);
          }
          this.events.push({ type: 'bounce', x: padX, y: padY, v: -vn0 / DT, id: p.id, pad: pad.idx });
        }
      }
    }
    for (const w of wts) {
      if (w.gone || !w.cn) continue;
      const mp = w.cpl >= 0 && plats[w.cpl].mover ? plats[w.cpl] : null, hp = w.cpl >= 0 && plats[w.cpl].hv ? plats[w.cpl] : null;
      let sx = mp ? mp.vx : 0, sy = mp ? mp.vy : 0;
      if (hp) { const u = clamp(((w.x - hp.x1) * hp.dx + (w.y - hp.y1) * hp.dy) * hp.invL2, 0, 1); sx = hp.hv[0] + (hp.hv[2] - hp.hv[0]) * u; sy = hp.hv[1] + (hp.hv[3] - hp.hv[1]) * u; }
      const vx = w.x - w.px - sx, vy = w.y - w.py - sy, vn = vx * w.cnx + vy * w.cny;
      const tx = vx - vn * w.cnx, ty = vy - vn * w.cny, vt = Math.sqrt(tx * tx + ty * ty);
      const fr = (w.lift ? 0.08 : 0.6) * w.cd, q = vt > fr ? (vt - fr) / vt : 0;
      w.px = w.x - (sx + tx * q + vn * w.cnx); w.py = w.y - (sy + ty * q + vn * w.cny);
      if (w.vpre < -3 && this.t - w.lastImpact > 0.15 && this.n > 0) {
        w.lastImpact = this.t;
        this.events.push({ type: 'impact', x: w.x, y: w.y + w.r, v: -w.vpre / DT * 1.3, weight: w.id, nx: w.cnx, ny: w.cny });
      }
    }
    for (const w of wts) if (!w.gone && (w.y > this.H + 200 || w.y < -160)) w.gone = true;
    // a skittle's end on a ledge does not slide: it turns about it as it falls, and lies still once both are down
    for (const q of this.pins) {
      if (q.up) continue;
      if (q.gA) { q.pax = q.ax - (q.ax - q.pax) * 0.35; q.pay = q.ay - (q.ay - q.pay) * 0.35; }
      if (q.gB) { q.pbx = q.bx - (q.bx - q.pbx) * 0.35; q.pby = q.by - (q.by - q.pby) * 0.35; }
      if (q.gB && !q.fell) { q.fell = true; q.hitT = this.t; this.events.push({ type: 'pinfall', id: q.id, x: q.bx, y: q.by }); }
    }
    for (const b of planks) {
      if (!b.free || !b.ground) continue;
      b.ground--;
      b.pax = b.ax - (b.ax - b.pax) * 0.8; b.pay = b.ay - (b.ay - b.pay) * 0.8; b.pbx = b.bx - (b.bx - b.pbx) * 0.8; b.pby = b.by - (b.by - b.pby) * 0.8;
    }
  };

  // the wind of every fan that is on: a push along its axis, strongest near it; balloons fly with it, bags hardly move
  World.prototype.blow = function () {
    for (const fn of this.fans) {
      if (!fn.on) continue;
      const half = fn.w / 2, push = (x, y) => {
        const dx = x - fn.x, dy = y - fn.y, al = dx * fn.ux + dy * fn.uy;
        if (al < 0 || al > fn.len) return 0;
        const ac = Math.abs(-dx * fn.uy + dy * fn.ux);
        if (ac > half) return 0;
        return fn.f * (1 - 0.65 * (al / fn.len)) * (1 - 0.5 * (ac / half) * (ac / half)) * DT2;
      };
      for (const p of this.puppets) {
        if (p.mode !== 'phys') continue;
        for (let i = 0; i < NP; i++) { const k = push(p.x[i], p.y[i]); if (k) { p.x[i] += fn.ux * k; p.y[i] += fn.uy * k; } }
      }
      for (const w of this.weights) {
        if (w.gone) continue;
        const k = push(w.x, w.y) * (w.lift ? 2.4 : 0.25);
        if (k) { w.x += fn.ux * k; w.y += fn.uy * k; }
      }
      for (const b of this.planks) {
        if (!b.free) continue;
        for (const e of [0, 1]) { const x = e ? b.bx : b.ax, y = e ? b.by : b.ay, k = push(x, y) * 0.3; if (!k) continue; if (e) { b.bx += fn.ux * k; b.by += fn.uy * k; } else { b.ax += fn.ux * k; b.ay += fn.uy * k; } }
      }
    }
  };
  // rubber pulls like a spring (force k per pixel of stretch), with a little damping along its length
  World.prototype.springs = function () {
    for (const s of this.strings) {
      if (!s.alive || !s.elastic || s.kind === 'pulley') continue;
      const wa = s.A.t === 'a' ? 0 : this.ew(s.A), wb = this.ew(s.B);
      if (wa + wb === 0) continue;
      const ax = s.A.t === 'a' ? s.A.x : this.ex(s.A), ay = s.A.t === 'a' ? s.A.y : this.ey(s.A);
      const dx = this.ex(s.B) - ax, dy = this.ey(s.B) - ay, d = Math.sqrt(dx * dx + dy * dy) || 1e-9;
      if (d <= s.len) continue;
      const nx = dx / d, ny = dy / d;
      // relative speed along the band (px per step) for damping
      let rv = 0;
      if (s.B.t === 'p') { const p = this.puppets[s.B.id]; rv += (p.x[s.B.part] - p.px[s.B.part]) * nx + (p.y[s.B.part] - p.py[s.B.part]) * ny; }
      if (s.A.t === 'p') { const p = this.puppets[s.A.id]; rv -= (p.x[s.A.part] - p.px[s.A.part]) * nx + (p.y[s.A.part] - p.py[s.A.part]) * ny; }
      const f = (s.k * (d - s.len) + 18 * rv / DT) * DT2;
      this.emove(s.B, -nx * f * wb, -ny * f * wb);
      if (wa) this.emove(s.A, nx * f * wa, ny * f * wa);
    }
  };

  // ropes: a fixed string, a link between two bodies, or a rope over a pulley
  World.prototype.solveStrings = function () {
    for (const s of this.strings) {
      if (!s.alive) continue;
      if (s.kind === 'fix') {
        const B = s.B;
        if (this.ew(B) === 0) continue;
        const bx = this.ex(B), by = this.ey(B), dx = bx - s.A.x, dy = by - s.A.y, d = Math.sqrt(dx * dx + dy * dy);
        const lim = s.elastic ? s.len * 2.5 : s.len;
        if (d > lim) { const q = lim / d; this.emove(B, s.A.x + dx * q - bx, s.A.y + dy * q - by); }
      } else if (s.kind === 'link') {
        const wa = this.ew(s.A), wb = this.ew(s.B);
        if (wa + wb === 0) continue;
        const ax = this.ex(s.A), ay = this.ey(s.A), bx = this.ex(s.B), by = this.ey(s.B);
        const dx = bx - ax, dy = by - ay, d = Math.sqrt(dx * dx + dy * dy) || 1e-9;
        const lim = s.elastic ? s.len * 2.5 : s.len;
        if (d <= lim) continue;
        const df = (d - lim) / (d * (wa + wb));
        this.emove(s.A, dx * df * wa, dy * df * wa);
        this.emove(s.B, -dx * df * wb, -dy * df * wb);
      } else {
        const wa = this.ew(s.A), wb = this.ew(s.B);
        if (wa + wb === 0) continue;
        const ax = this.ex(s.A) - s.K.x, ay = this.ey(s.A) - s.K.y, bx = this.ex(s.B) - s.K2.x, by = this.ey(s.B) - s.K2.y;
        const da = Math.sqrt(ax * ax + ay * ay) || 1e-9, db = Math.sqrt(bx * bx + by * by) || 1e-9;
        const c = da + db + s.span - s.len;
        if (c <= 0) continue;
        const lam = c / (wa + wb);
        this.emove(s.A, (-ax / da) * lam * wa, (-ay / da) * lam * wa);
        this.emove(s.B, (-bx / db) * lam * wb, (-by / db) * lam * wb);
      }
    }
  };

  World.prototype.solvePlanks = function () {
    for (const b of this.planks) {
      // rigid length
      let dx = b.bx - b.ax, dy = b.by - b.ay, d = Math.sqrt(dx * dx + dy * dy) || 1e-9;
      const df = (d - b.len) / d / 2;
      b.ax += dx * df; b.ay += dy * df; b.bx -= dx * df; b.by -= dy * df;
      if (b.free) { this.beamOnLedges(b); continue; }
      // pinned at the pivot
      const mx = b.ax + (b.bx - b.ax) * b.f - b.cx, my = b.ay + (b.by - b.ay) * b.f - b.cy;
      b.ax -= mx; b.ay -= my; b.bx -= mx; b.by -= my;
      // limited tilt: stop dead at the limit
      dx = b.bx - b.ax; dy = b.by - b.ay;
      const a = Math.atan2(dy, dx);
      if (Math.abs(a) > b.max) {
        const lim = Math.sign(a) * b.max, c = Math.cos(lim), s = Math.sin(lim);
        b.ax = b.cx - c * b.len * b.f; b.ay = b.cy - s * b.len * b.f; b.bx = b.cx + c * b.len * (1 - b.f); b.by = b.cy + s * b.len * (1 - b.f);
        if (!b.atLimit) { b.atLimit = true; b.hitT = this.t; }
        b.pax = b.ax; b.pay = b.ay; b.pbx = b.bx; b.pby = b.by;
      } else if (Math.abs(a) < b.max - 0.02) b.atLimit = false;
    }
  };

  // a beam meets the ledges: points along it are pushed out of every ledge it touches; it rubs along them
  World.prototype.beamOnLedges = function (b) {
    const dx = b.bx - b.ax, dy = b.by - b.ay, n = Math.max(2, Math.ceil(b.len / 9));
    for (const pl of this.platforms) {
      if (pl.off || pl.plate || pl.harp != null) continue;
      const R = b.r + pl.r;
      if (Math.max(b.ax, b.bx) < pl.minx - R || Math.min(b.ax, b.bx) > pl.maxx + R || Math.max(b.ay, b.by) < pl.miny - R || Math.min(b.ay, b.by) > pl.maxy + R) continue;
      for (let k = 0; k <= n; k++) {
        const u = k / n, qx = b.ax + dx * u, qy = b.ay + dy * u;
        let t = ((qx - pl.x1) * pl.dx + (qy - pl.y1) * pl.dy) * pl.invL2;
        t = t < 0 ? 0 : t > 1 ? 1 : t;
        const cx = pl.x1 + t * pl.dx, cy = pl.y1 + t * pl.dy;
        let nx = qx - cx, ny = qy - cy;
        const d2 = nx * nx + ny * ny;
        if (d2 >= R * R) continue;
        let d = Math.sqrt(d2);
        if (d < 1e-6) { nx = pl.nx; ny = pl.ny; d = 0; } else { nx /= d; ny /= d; }
        const pen = R - d, fa = 1 - u, fb = u, q = pen / (fa * fa + fb * fb);
        b.ax += nx * q * fa; b.ay += ny * q * fa; b.bx += nx * q * fb; b.by += ny * q * fb;
        b.ground = 2;
      }
    }
  };

  World.prototype.stringPath = function (s, N) {
    N = N || 14;
    const ax = s.kind === 'pulley' ? this.ex(s.A) : s.A.t === 'a' ? s.A.x : this.ex(s.A);
    const ay = s.kind === 'pulley' ? this.ey(s.A) : s.A.t === 'a' ? s.A.y : this.ey(s.A);
    const bx = this.ex(s.B), by = this.ey(s.B);
    if (s.kind === 'pulley') {
      // straight runs: up to the first wheel, across to the second, down to the other body
      const pts = [], h = Math.max(2, N >> 1);
      for (let k = 0; k <= h; k++) pts.push([ax + ((s.K.x - ax) * k) / h, ay + ((s.K.y - ay) * k) / h]);
      if (s.span > 1) for (let k = 1; k <= h; k++) pts.push([s.K.x + ((s.K2.x - s.K.x) * k) / h, s.K.y + ((s.K2.y - s.K.y) * k) / h]);
      for (let k = 1; k <= h; k++) pts.push([s.K2.x + ((bx - s.K2.x) * k) / h, s.K2.y + ((by - s.K2.y) * k) / h]);
      return pts;
    }
    return sagPath(ax, ay, bx, by, s.len, N);
  };
  function sagPath(ax, ay, bx, by, len, N) {
    const dx = bx - ax, dy = by - ay, d = Math.sqrt(dx * dx + dy * dy);
    const pts = [];
    if (d >= len - 0.5) {
      for (let k = 0; k <= N; k++) pts.push([ax + (dx * k) / N, ay + (dy * k) / N]);
    } else {
      const sag = (Math.sqrt(Math.max(0, len * len - d * d)) / 2) * 0.85;
      const cx = ax + dx / 2, cy = ay + dy / 2 + 2 * sag;
      for (let k = 0; k <= N; k++) {
        const u = k / N, v = 1 - u;
        pts.push([v * v * ax + 2 * v * u * cx + u * u * bx, v * v * ay + 2 * v * u * cy + u * u * by]);
      }
    }
    return pts;
  }

  // for the hooks a puppet is free when nothing holds her up: a lantern she carries does not
  World.prototype.heldUp = function (pid, noGrip) {
    for (const s of this.strings) {
      if (!s.alive || !this.touches(s, pid)) continue;
      const o = s.A.t === 'p' && s.A.id === pid ? s.B : s.A;
      if (o.t === 'w' && this.lanternW.has(o.id)) continue;
      // holding hands with someone: held up only if she is (one step: a chain of hands is not followed further)
      if (s.hand) { if (!noGrip && this.heldUp(o.id, true)) return true; continue; }
      return true;
    }
    return false;
  };
  World.prototype.hasStrings = function (pid) {
    for (const s of this.strings) if (s.alive && !s.hand && this.touches(s, pid)) return true;
    return false;
  };
  // the puppets holding hands with p (alive grips)
  World.prototype.handsOf = function (pid) {
    const out = [];
    for (const s of this.strings) if (s.alive && s.hand && this.touches(s, pid)) out.push(s.A.t === 'p' && s.A.id === pid ? s.B.id : s.A.id);
    return out;
  };
  // how much of a hardening string is grey at time t: the fraction of its length from the fixed end
  World.prototype.grey = function (s, t) {
    if (s.cable) return 1;
    if (s.hT == null) return 0;
    return clamp(((t == null ? this.t : t) - s.h0) / Math.max(1e-6, s.hT - s.h0), 0, 1);
  };
  World.prototype.stringActive = function (s) {
    // two hands holding each other are not a string to cut
    if (!s.alive || s.hand) return false;
    if (s.A.t === 'p' && this.puppets[s.A.id].mode !== 'phys') return false;
    if (s.B.t === 'p' && this.puppets[s.B.id].mode !== 'phys') return false;
    return true;
  };

  // swipe from (x1,y1) to (x2,y2): cuts every string it crosses
  World.prototype.cutSegment = function (x1, y1, x2, y2) {
    const cut = [];
    if (this.status !== 'play') return cut;
    if (this.master && this.master.alive) {
      const ln = this.masterLine();
      if (segHitU(x1, y1, x2, y2, ln[0], ln[1], ln[2], ln[3]) >= 0) this.cutMaster();
    }
    for (const s of this.strings) {
      if (!this.stringActive(s) || s.hand) continue;
      if (s.cable) {
        // a cable shrugs the blade off: just a clink where the swipe crossed it
        const cp = this.stringPath(s, 12);
        for (let k = 0; k < cp.length - 1; k++) {
          const u = segHitU(x1, y1, x2, y2, cp[k][0], cp[k][1], cp[k + 1][0], cp[k + 1][1]);
          if (u >= 0) { this.events.push({ type: 'clink', x: cp[k][0] + (cp[k + 1][0] - cp[k][0]) * u, y: cp[k][1] + (cp[k + 1][1] - cp[k][1]) * u, id: s.id }); break; }
        }
        continue;
      }
      const pts = this.stringPath(s, 18);
      let total = 0;
      const segL = [];
      for (let k = 0; k < pts.length - 1; k++) {
        const l = Math.hypot(pts[k + 1][0] - pts[k][0], pts[k + 1][1] - pts[k][1]);
        segL.push(l); total += l;
      }
      let acc = 0;
      const gr = s.hT != null ? this.grey(s) : 0;
      for (let k = 0; k < pts.length - 1; k++) {
        const u = segHitU(x1, y1, x2, y2, pts[k][0], pts[k][1], pts[k + 1][0], pts[k + 1][1]);
        if (u >= 0) {
          const hx = pts[k][0] + (pts[k + 1][0] - pts[k][0]) * u, hy = pts[k][1] + (pts[k + 1][1] - pts[k][1]) * u;
          const at = (acc + segL[k] * u) / (total || 1);
          // the grey part of a hardening string is already cable
          if (at < gr) { this.events.push({ type: 'clink', x: hx, y: hy, id: s.id }); break; }
          this.cut(s, at, pts, hx, hy);
          cut.push(s);
          break;
        }
        acc += segL[k];
      }
    }
    if (cut.length) this.afterCut();
    return cut;
  };

  // where the master thread runs: from above the screen down to the wrist of the hand
  World.prototype.masterLine = function () {
    const p = rigPos(this.rigs[this.master.rig], this.rigT(this.master.rig, this.t));
    return [p[0], -60, p[0], p[1] - 34];
  };
  World.prototype.cutMaster = function () {
    const m = this.master;
    if (!m || !m.alive || this.status !== 'play') return false;
    m.alive = false; m.t = this.t; this.cuts++;
    const ln = this.masterLine();
    this.events.push({ type: 'master', x: ln[0], y: ln[3] });
    for (const s of this.strings) if (s.alive && s.rig === m.rig) this.cutString(s.id, 0.02, 'release');
    for (const hk of this.hooks) if (hk.rig === m.rig && hk.state === 'ready') hk.state = 'spent';
    this.afterCut();
    return true;
  };
  // a player's action: a string id, 'h<k>' for the string a hook holds, 'm' for the master thread
  World.prototype.cutAction = function (id) {
    if (typeof id === 'string') {
      if (id === 'm') return this.cutMaster();
      if (id[0] === 'r') { const m = /^r(\d+)=(-?[\d.]+)$/.exec(id); return !!(m && this.setHandle(+m[1], +m[2])); }
      if (id[0] === 'a') { const m = /^a(\d+)=(-?[\d.]+)$/.exec(id); return !!(m && this.setAim(+m[1], +m[2])); }
      // a carriage in hand: 'c0=250' leads it to the mark nearest to x = 250
      if (id[0] === 'c') { const m = /^c(\d+)=(-?[\d.]+)$/.exec(id); return !!(m && this.setCar(+m[1], +m[2])); }
      // a gold string: 'g0=40' pulls it back to that mark, 'g0!' lets it go
      if (id[0] === 'g') { const m = /^g(\d+)(?:=(-?[\d.]+)|(!))$/.exec(id); return !!(m && (m[3] ? this.releaseHarp(+m[1]) : this.setHarp(+m[1], +m[2]))); }
      const hk = this.hooks[+id.slice(1)];
      return !!(hk && hk.sid >= 0 && this.cutString(hk.sid));
    }
    return this.cutString(id);
  };
  // for tests: cut string by id at a fraction along it
  World.prototype.cutString = function (id, frac, why) {
    const s = this.strings[id];
    if (!s || !s.alive || (s.cable && why !== 'release')) return false;
    const pts = this.stringPath(s, 18);
    // a hardening string is cut low, below its grey; where it is already grey, the cut does nothing
    const f = frac == null ? (s.hT != null ? 0.9 : 0.5) : frac;
    if (s.hT != null && why !== 'release' && f < this.grey(s)) { this.events.push({ type: 'clink', x: pts[9][0], y: pts[9][1], id: s.id }); return false; }
    const k = Math.min(pts.length - 2, Math.floor(f * (pts.length - 1)));
    this.cut(s, f, pts, pts[k][0], pts[k][1], why);
    this.afterCut();
    return true;
  };

  World.prototype.afterCut = function () {
    let any = false;
    for (const p of this.puppets) if (p.mode === 'phys' && this.hasStrings(p.id)) { any = true; break; }
    if (!any) this.events.push({ type: 'lastcut' });
  };

  World.prototype.cut = function (s, frac, pts, hx, hy, why) {
    s.alive = false; s.t = this.t;
    if (why !== 'snap' && why !== 'release' && why !== 'pop') this.cuts++;
    if (s.hook >= 0) this.hooks[s.hook].state = 'spent';
    this.events.push({ type: why === 'snap' || why === 'release' || why === 'pop' ? why : 'cut', len: s.len, x: hx, y: hy, id: s.id });
    if (!this.cosmetic) return;
    // resample the path into two dangling pieces
    const cum = [0];
    for (let k = 1; k < pts.length; k++) cum.push(cum[k - 1] + Math.hypot(pts[k][0] - pts[k - 1][0], pts[k][1] - pts[k - 1][1]));
    const total = cum[cum.length - 1] || 1;
    const at = (dist) => {
      let k = 1;
      while (k < cum.length - 1 && cum[k] < dist) k++;
      const u = (dist - cum[k - 1]) / ((cum[k] - cum[k - 1]) || 1);
      return [pts[k - 1][0] + (pts[k][0] - pts[k - 1][0]) * u, pts[k - 1][1] + (pts[k][1] - pts[k - 1][1]) * u];
    };
    const cutD = frac * total;
    const mk = (d0, d1) => {
      const L = Math.max(d1 - d0, 1), n = Math.max(2, Math.round(L / 9) + 1), out = [];
      for (let k = 0; k < n; k++) out.push(at(d0 + (L * k) / (n - 1)));
      return out;
    };
    // first piece hangs from end A (an anchor, a body, or for a pulley the body on side A), second from end B
    const A = s.A, B = s.B;
    if (cutD > 4) this.addChain(mk(0, cutD), A, null, [pts[0][0] - hx, pts[0][1] - hy], s.cable, s.elastic);
    if (total - cutD > 4) {
      const last = pts[pts.length - 1];
      this.addChain(mk(cutD, total), null, B, [last[0] - hx, last[1] - hy], s.cable, s.elastic);
    }
  };

  // cosmetic dangling thread; pinA holds its first point, pinB its last
  World.prototype.addChain = function (pts, pinA, pinB, recoil, cable, elastic) {
    const n = pts.length;
    const c = {
      n, x: new Float64Array(n), y: new Float64Array(n), px: new Float64Array(n), py: new Float64Array(n),
      seg: 0, pinA, pinB, alpha: 1, fade: false, cable: !!cable, elastic: !!elastic,
      // a loose end that trails from a body fades away after a moment; ends hanging from the bar stay
      tail: !(pinA && pinA.t === 'a'), born: this.t,
    };
    let L = 0;
    for (let k = 0; k < n; k++) {
      c.x[k] = c.px[k] = pts[k][0]; c.y[k] = c.py[k] = pts[k][1];
      if (k) L += Math.hypot(pts[k][0] - pts[k - 1][0], pts[k][1] - pts[k - 1][1]);
    }
    c.seg = L / (n - 1);
    const rl = Math.hypot(recoil[0], recoil[1]) || 1, rx = recoil[0] / rl, ry = recoil[1] / rl;
    for (let k = 0; k < n; k++) {
      const w = pinA ? k / (n - 1) : 1 - k / (n - 1);
      c.px[k] -= rx * 3.2 * w; c.py[k] -= ry * 3.2 * w;
    }
    this.chains.push(c);
  };

  World.prototype.pinLive = function (e) {
    if (!e) return false;
    if (e.t === 'a' || e.t === 'k') return true;
    if (e.t === 'p') return this.puppets[e.id].mode === 'phys' || this.puppets[e.id].mode === 'lost';
    return !this.weights[e.id].gone;
  };

  World.prototype.chainOnLedges = function (c) {
    let x0 = Infinity, x1 = -Infinity, y0 = Infinity, y1 = -Infinity;
    for (let k = 0; k < c.n; k++) { if (c.x[k] < x0) x0 = c.x[k]; if (c.x[k] > x1) x1 = c.x[k]; if (c.y[k] < y0) y0 = c.y[k]; if (c.y[k] > y1) y1 = c.y[k]; }
    const R = 1.4;
    for (const pl of this.platforms) {
      if (pl.off || pl.rim != null || pl.fold != null) continue;
      const m = pl.r + R;
      if (Math.max(pl.x1, pl.x2) + m < x0 || Math.min(pl.x1, pl.x2) - m > x1 || Math.max(pl.y1, pl.y2) + m < y0 || Math.min(pl.y1, pl.y2) - m > y1) continue;
      const vx = pl.x2 - pl.x1, vy = pl.y2 - pl.y1, L2 = vx * vx + vy * vy || 1e-9;
      for (let k = 0; k < c.n; k++) {
        if ((k === 0 && c.pinA) || (k === c.n - 1 && c.pinB)) continue;
        let t = ((c.x[k] - pl.x1) * vx + (c.y[k] - pl.y1) * vy) / L2;
        t = t < 0 ? 0 : t > 1 ? 1 : t;
        const qx = pl.x1 + vx * t, qy = pl.y1 + vy * t;
        let dx = c.x[k] - qx, dy = c.y[k] - qy, d = Math.sqrt(dx * dx + dy * dy);
        if (d >= m) continue;
        if (d < 1e-6) { dx = pl.nx; dy = pl.ny; d = 1; }
        c.x[k] = qx + (dx / d) * m; c.y[k] = qy + (dy / d) * m;
        // it drags a little along the ledge instead of sliding off at once
        c.px[k] += (c.x[k] - c.px[k]) * 0.35;
      }
    }
  };
  World.prototype.stepChains = function () {
    const g = G * 0.75 * DT2;
    for (const c of this.chains) {
      for (let k = 0; k < c.n; k++) {
        const vx = (c.x[k] - c.px[k]) * 0.986, vy = (c.y[k] - c.py[k]) * 0.986;
        c.px[k] = c.x[k]; c.py[k] = c.y[k];
        c.x[k] += vx; c.y[k] += vy + g;
      }
      if (c.pinA && !this.pinLive(c.pinA)) { c.pinA = null; c.fade = true; }
      if (c.pinB && !this.pinLive(c.pinB)) { c.pinB = null; c.fade = true; }
      for (let it = 0; it < 6; it++) {
        if (c.pinA) { c.x[0] = this.ex(c.pinA); c.y[0] = this.ey(c.pinA); }
        if (c.pinB) { c.x[c.n - 1] = this.ex(c.pinB); c.y[c.n - 1] = this.ey(c.pinB); }
        for (let k = 0; k < c.n - 1; k++) {
          const dx = c.x[k + 1] - c.x[k], dy = c.y[k + 1] - c.y[k];
          const d = Math.sqrt(dx * dx + dy * dy) || 1e-9, df = (d - c.seg) / d;
          const wa = (k === 0 && c.pinA) ? 0 : 0.5, wb = (k + 1 === c.n - 1 && c.pinB) ? 0 : 0.5;
          const sum = wa + wb || 1;
          c.x[k] += dx * df * (wa / sum); c.y[k] += dy * df * (wa / sum);
          c.x[k + 1] -= dx * df * (wb / sum); c.y[k + 1] -= dy * df * (wb / sum);
        }
        // a loose thread lies on the ledges it falls onto, it does not pass through them
        if (it >= 3) this.chainOnLedges(c);
      }
      if (c.fade || (c.tail && this.t - c.born > 0.9)) c.alpha -= DT / (c.quick ? 0.35 : 0.8);
    }
    this.chains = this.chains.filter((c) => c.alpha > 0 && c.y[0] < this.H + 400);
  };

  // a porcelain puppet hit too hard: she breaks; whatever held her lets go, and the scene is lost
  World.prototype.shatter = function (p, i) {
    let vx = 0, vy = 0;
    for (let k = 0; k < NP; k++) { vx += p.x[k] - p.px[k]; vy += p.y[k] - p.py[k]; }
    for (const s of this.strings) if (s.alive && this.touches(s, p.id)) this.cutString(s.id, 0.5, 'release');
    p.mode = 'lost'; p.broken = true;
    this.events.push({ type: 'shatter', id: p.id, x: p.x[i], y: p.y[i], vx: vx / NP / DT, vy: vy / NP / DT });
    if (this.status === 'play') { this.status = 'lost'; this.events.push({ type: 'lost', id: p.id, broken: true }); }
  };
  World.prototype.taut = function (s) {
    if (s.kind === 'pulley') {
      return Math.hypot(this.ex(s.A) - s.K.x, this.ey(s.A) - s.K.y) + s.span + Math.hypot(this.ex(s.B) - s.K2.x, this.ey(s.B) - s.K2.y) >= s.len - 0.8;
    }
    const ax = s.A.t === 'a' ? s.A.x : this.ex(s.A), ay = s.A.t === 'a' ? s.A.y : this.ey(s.A);
    return Math.hypot(this.ex(s.B) - ax, this.ey(s.B) - ay) >= s.len - 0.8;
  };
  // how far a string is stretched past its rest length (1 = resting)
  World.prototype.stretch = function (s) {
    if (s.kind === 'pulley') return 1;
    const ax = s.A.t === 'a' ? s.A.x : this.ex(s.A), ay = s.A.t === 'a' ? s.A.y : this.ey(s.A);
    return Math.hypot(this.ex(s.B) - ax, this.ey(s.B) - ay) / s.len;
  };

  World.prototype.updateGates = function () {
    for (const g of this.platforms) {
      if (!g.gate) continue;
      let on = false;
      const hs = g.hoops || [];
      if (g.and) { on = g.plates.length + hs.length > 0; for (const k of g.plates) if (!this.platforms[k].pressed) on = false; for (const k of hs) if (!this.hoops[k].done) on = false; }
      else { for (const k of g.plates) if (this.platforms[k].pressed) on = true; for (const k of hs) if (this.hoops[k].done) on = true; }
      const off = g.inv ? !on : on;
      if (off !== g.off) {
        g.off = off; g.openT = this.t;
        this.events.push({ type: 'gate', x: (g.x1 + g.x2) / 2, y: (g.y1 + g.y2) / 2, open: off });
      }
    }
  };
  // how far a plate's cap has gone in: pressed, it goes in with a click (a short overshoot) and stays in; a 'hold' plate
  // comes out again when let go. What rests on it goes in with it: its edge, PLAT_R out from its line, comes in as far
  function plateSink(pl, t) {
    const ago = t - pl.pressT;
    if (pl.pressed) { const k = clamp(ago / 0.1, 0, 1); return 2.6 * (k < 1 ? k * k * (3 - 2 * k) * 1.12 : 1 + 0.12 * Math.exp(-(ago - 0.1) * 30) * Math.cos((ago - 0.1) * 60)); }
    const k = clamp(ago / 0.16, 0, 1);
    return pl.pressT > -1 ? 2.6 * (1 - k * k * (3 - 2 * k)) : 0;
  }
  // pressure plates: anything resting on one presses it; a plain plate stays pressed, a 'hold' plate only while loaded
  World.prototype.checkPlates = function () {
    {
      for (const pl of this.platforms) if (pl.plate) pl.load = 0;
      for (const p of this.puppets) {
        if (p.mode !== 'phys') continue;
        for (let i = 0; i < NP; i++) if (p.cn[i] && p.cpl[i] >= 0 && this.platforms[p.cpl[i]].plate) this.platforms[p.cpl[i]].load = 1;
      }
      for (const w of this.weights) if (!w.gone && w.cn && w.cpl >= 0 && this.platforms[w.cpl].plate) this.platforms[w.cpl].load = 1;
      for (const q of this.pins) {
        if (q.up) continue;
        for (const pl of this.platforms) if (pl.plate && segSegDist(q.ax, q.ay, q.bx, q.by, pl.x1, pl.y1, pl.x2, pl.y2) < q.r + PLAT_R + 1.2) pl.load = 1;
      }
      let changed = false;
      for (const pl of this.platforms) {
        if (!pl.plate) continue;
        if (pl.load) {
          pl.lastLoad = this.t;
          if (!pl.pressed) {
            pl.pressed = true; pl.pressT = this.t; changed = true;
            this.events.push({ type: 'press', x: (pl.x1 + pl.x2) / 2, y: (pl.y1 + pl.y2) / 2, pl: pl.idx });
            for (const k of pl.runs) if (this.rigT0[k] === Infinity) { this.rigT0[k] = this.t; this.events.push({ type: 'start', rig: k }); }
            for (const k of pl.fans || []) { const fn = this.fans[k]; if (fn && !fn.on) { fn.on = true; fn.onT = this.t; this.events.push({ type: 'fan', id: k, x: fn.x, y: fn.y }); } }
            for (const k of pl.rel) this.cutString(k, 0.02, 'release');
            for (const k of pl.bags || []) this.openBag(k);
          }
        } else if (pl.hold && pl.pressed && this.t - pl.lastLoad > 0.12) { pl.pressed = false; pl.pressT = this.t; changed = true; }
        pl.r = PLAT_R - plateSink(pl, this.t);
      }
      if (changed) this.updateGates();
    }
  };
  World.prototype.checks = function () {
    if (this.hasPlates) this.checkPlates();
    if (this.hardening) {
      for (const s of this.strings) {
        if (!s.alive || s.cable || s.hT == null || this.t < s.hT) continue;
        s.cable = true;
        this.events.push({ type: 'harden', id: s.id, x: this.ex(s.B), y: this.ey(s.B) });
      }
    }
    if (this.yanks) {
      for (const k of this.yanks) {
        const rig = this.rigs[k], rt = this.rigT(k, this.t), c = Math.floor(rt / (rig.T || 2.4) + (rig.ph || 0));
        if (this.yankC[k] != null && c > this.yankC[k] && rt > 0) { const p = rigPos(rig, rt); this.events.push({ type: 'yank', rig: k, x: p[0], y: p[1] }); }
        this.yankC[k] = c;
      }
    }
    // blades cut every string that touches them
    if (this.blades.length) {
      for (const b of this.blades) {
        if (b.off) continue;
        for (const s of this.strings) {
          if (!this.stringActive(s) || s.hand) continue;
          const pts = this.stringPath(s, 10);
          for (let k = 0; k < pts.length - 1; k++) {
            const u = segHitU(b.x1, b.y1, b.x2, b.y2, pts[k][0], pts[k][1], pts[k + 1][0], pts[k + 1][1]);
            if (u < 0) continue;
            const hx = pts[k][0] + (pts[k + 1][0] - pts[k][0]) * u, hy = pts[k][1] + (pts[k + 1][1] - pts[k][1]) * u;
            this.events.push({ type: 'blade', x: hx, y: hy, id: s.id });
            this.cut(s, (k + u) / (pts.length - 1), pts, hx, hy, 'blade');
            this.afterCut();
            break;
          }
        }
      }
    }
    // a balloon that touches a blade bursts; whatever hung on it falls
    if (this.blades.length) {
      for (const w of this.weights) {
        if (w.gone || !w.lift) continue;
        let hit = false;
        for (const b of this.blades) if (!b.off && segDist(b.x1, b.y1, b.x2, b.y2, w.x, w.y) < w.r + 1) { hit = true; break; }
        if (!hit) continue;
        w.gone = true; w.popT = this.t; w.freed = true;
        this.events.push({ type: 'popped', x: w.x, y: w.y, r: w.r, weight: w.id });
        for (const s of this.strings) {
          if (!s.alive || !((s.A.t === 'w' && s.A.id === w.id) || (s.B.t === 'w' && s.B.id === w.id))) continue;
          const pts = this.stringPath(s, 18), atA = s.A.t === 'w' && s.A.id === w.id;
          this.cut(s, atA ? 0.02 : 0.98, pts, w.x, w.y, 'pop');
        }
        this.afterCut();
      }
    }
    // a sandbag or balloon that has left the scene lets go of whatever it was tied to
    for (const w of this.weights) {
      if (!w.gone || w.freed) continue;
      w.freed = true;
      let any = false;
      for (const s of this.strings) {
        if (!s.alive || !((s.A.t === 'w' && s.A.id === w.id) || (s.B.t === 'w' && s.B.id === w.id))) continue;
        this.cut(s, s.A.t === 'w' && s.A.id === w.id ? 0.02 : 0.98, this.stringPath(s, 18), w.x, w.y, 'pop');
        any = true;
      }
      if (any) this.afterCut();
    }
    // hooks catch hands of free puppets (on a stage where light is the rule, only a hook in the light is awake)
    for (const hk of this.hooks) {
      if (hk.state !== 'ready') continue;
      if (this.lightRule && !this.lit(hk.x, hk.y)) continue;
      for (const p of this.puppets) {
        if (p.mode !== 'phys' || this.heldUp(p.id)) continue;
        let caught = false;
        for (const j of HANDS) {
          const d = Math.hypot(p.x[j] - hk.x, p.y[j] - hk.y);
          if (d < hk.r) {
            const len = hk.len > 1 ? hk.len : Math.min(d, 9);
            const sd = hk.beam != null ? { kind: 'link', A: { t: 'k', id: hk.beam, u: hk.bu }, B: { t: 'p', id: p.id, part: j }, len, hook: hk.id, t: this.t }
              : { kind: 'fix', A: { t: 'a', x: hk.ax, y: hk.ay }, B: { t: 'p', id: p.id, part: j }, len, hook: hk.id, t: this.t };
            if (hk.rig != null) { sd.rig = hk.rig; sd.rdx = hk.dx; sd.rdy = 0; sd.ang = hk.ang || 0; }
            if (hk.k) { sd.elastic = true; sd.k = hk.k; sd.len = len * hk.rest; }
            const s = this.pushString(sd);
            hk.state = 'holding'; hk.sid = s.id; hk.t = this.t;
            p.restT = 0; p.stuck = false;
            this.events.push({ type: 'hook', x: hk.x, y: hk.y });
            caught = true;
            break;
          }
        }
        if (caught) break;
      }
    }
    // an open palm: a free puppet whose hand comes past it takes it
    for (const q of this.palms) {
      if (q.state !== 'open') continue;
      const P = this.puppets[q.pid];
      if (P.mode !== 'phys') continue;
      const qx = P.x[q.part], qy = P.y[q.part];
      for (const p of this.puppets) {
        if (p === P || p.mode !== 'phys' || this.heldUp(p.id)) continue;
        let j0 = -1, best = 16;
        for (const j of HANDS) { const d = Math.hypot(p.x[j] - qx, p.y[j] - qy); if (d < best) { best = d; j0 = j; } }
        if (j0 < 0) continue;
        const s = this.pushString({ kind: 'link', A: { t: 'p', id: P.id, part: q.part }, B: { t: 'p', id: p.id, part: j0 }, len: Math.max(3, Math.min(best, 6)), hand: true, palm: q.id, t: this.t });
        q.state = 'held'; q.sid = s.id; q.t = this.t; p.restT = 0; p.stuck = false;
        this.events.push({ type: 'grip', id: q.id, x: (qx + p.x[j0]) / 2, y: (qy + p.y[j0]) / 2 });
        break;
      }
    }
    // a hoop: a free puppet whose middle passes between the knobs of its rim lights it
    if (this.hoops.length) {
      for (const p of this.puppets) {
        if (p.mode !== 'phys') { p.hp = null; continue; }
        const c = G2T(p), o = p.hp || c;
        p.hp = c;
        if (this.heldUp(p.id)) continue;
        for (const h of this.hoops) {
          if (h.done) continue;
          const u = segHitU(o[0], o[1], c[0], c[1], h.ax, h.ay, h.bx, h.by);
          if (u > 0.04 && u < 0.96) this.hoopDone(h, p);
        }
      }
    }
    // sand runs out of a bag with a hole
    for (const w of this.weights) {
      if (!w.leak || w.gone || w.m <= w.empty) continue;
      w.m = Math.max(w.empty, w.m - w.sand * DT); w.im = 1 / w.m;
      if (w.m <= w.empty) this.events.push({ type: 'emptied', weight: w.id, x: w.x, y: w.y });
    }
    // heavy puppets tear a string they hang on alone
    for (const p of this.puppets) {
      if (!p.heavy || p.mode !== 'phys') continue;
      let only = null, count = 0;
      for (const s of this.strings) if (s.alive && this.touches(s, p.id)) { count++; only = s; }
      if (count === 1 && !only.elastic && !only.cable && this.taut(only)) {
        p.strain += DT;
        p.strainS = only.id;
        if (p.strain >= SNAP_AFTER) { p.strain = 0; this.cutString(only.id, 0.5, 'snap'); }
      } else { p.strain = 0; p.strainS = -1; }
    }
    // sparks
    for (const sp of this.sparks) {
      if (sp.taken) continue;
      for (const p of this.puppets) {
        if (p.mode !== 'phys') continue;
        let hit = false;
        for (let i = 0; i < NP; i++) {
          const R = sp.r + p.r[i], dx = p.x[i] - sp.x, dy = p.y[i] - sp.y;
          if (dx * dx + dy * dy < R * R) { hit = true; break; }
        }
        if (hit) {
          sp.taken = true; sp.t = this.t;
          this.events.push({ type: 'spark', x: sp.x, y: sp.y, n: this.sparks.filter((q) => q.taken).length });
          break;
        }
      }
    }
    // the wings: what flies free off one side of the stage comes back in from behind the other
    if (this.wings) this.wingsWrap();
    // puppets: saved, lost, stuck
    for (const p of this.puppets) {
      if (p.mode !== 'phys') continue;
      p.free = !this.hasStrings(p.id) && !this.heldUp(p.id);
      const cx = (p.x[LS] + p.x[RS] + p.x[LP] + p.x[RP]) / 4, cy = (p.y[LS] + p.y[RS] + p.y[LP] + p.y[RP]) / 4;
      if (!p.free) { p.restT = 0; continue; }
      if (cy > this.H + 90 || cx < -320 || cx > this.W + 320) {
        p.mode = 'lost';
        if (this.status === 'play') { this.status = 'lost'; this.events.push({ type: 'lost', id: p.id }); }
        continue;
      }
      let entered = null;
      for (const d of this.doors) if (!this.platforms[d.plat].off && Math.abs(cx - d.x) < d.w / 2 + 4 && cy > d.y - d.h - 6 && cy < d.y + 6 && !(this.pools.length && this.flooded(d))) { entered = d; break; }
      // porcelain dropping too fast does not get through the door: she meets its threshold (sliding in along the
      // ledge is fine: only a blow across a surface breaks her)
      if (entered && p.fragile) {
        let vy = 0;
        for (const k of [LS, RS, LP, RP]) vy += p.y[k] - p.py[k];
        if (vy / 4 / DT > BREAK_V) entered = null;
      }
      if (entered) { this.beginSave(p, entered.x, entered); continue; }
      let vs = 0;
      for (let i = 0; i < NP; i++) vs += Math.abs(p.x[i] - p.px[i]) + Math.abs(p.y[i] - p.py[i]);
      vs /= NP;
      p.restT = vs < 0.35 ? p.restT + DT : 0;
      // afloat: where the water has come up to the top of a door's ledge and she is beside it, she climbs out; until then
      // she is waiting for the water, not stuck
      if (this.pools.length && this.wet(cx, cy, 12) > 0) {
        const dk = this.dockFor(cx, cy);
        if (dk && dk[2] <= 24) { this.beginSave(p, dk[1], dk[0]); continue; }
        // a ledge of a door at the waterline a little way off: she swims to it
        if (dk) { const s = dk[3] * SWIM * DT; for (let i = 0; i < NP; i++) { p.x[i] += s; p.px[i] += s; } }
        // pinned under a ledge in still water with no door in reach, she is stuck like anywhere else
        const pq = this.poolAt(cx, cy);
        if (dk || !pq || pq.ctl) p.restT = 0;
      }
      let onDoor = null;
      for (let i = 0; i < NP && !onDoor; i++) {
        if (!p.cn[i] || p.cpl[i] < 0 || p.cny[i] >= -0.5) continue;
        let cp = p.cpl[i];
        if (this.platforms[cp].plate && this.platforms[cp].base >= 0) cp = this.platforms[cp].base;
        let bestD = 1e9;
        for (const d of this.doors) if (d.plat === cp && Math.abs(d.x - cx) < bestD && !(this.pools.length && this.flooded(d))) { bestD = Math.abs(d.x - cx); onDoor = d; }
      }
      if (onDoor && p.restT > 0.22) { this.beginSave(p, cx, onDoor); continue; }
      // resting on a seesaw is waiting for a launch, not being stuck
      let onPlank = false;
      for (let i = 0; i < NP; i++) {
        if (!p.cn[i]) continue;
        const q = p.cpl[i] < 0 ? null : this.platforms[p.cpl[i]];
        if (!q || q.gate || q.mover || q.harp != null) { onPlank = true; break; }
      }
      if (!onDoor && !onPlank && p.restT > 1.5 && !p.stuck && this.cuts > 0) { p.stuck = true; this.events.push({ type: 'stuck', id: p.id }); }
    }
    if (this.status === 'play' && this.puppets.every((p) => p.mode === 'gone')) {
      this.status = 'won';
      this.events.push({ type: 'won' });
    }
  };

  // water: how far a round body (x, y, r) is in it: 0 out of it, 1 all under
  World.prototype.wet = function (x, y, r) {
    for (const q of this.pools) {
      if (x < q.x1 || x > q.x2 || y < q.y - r || y > q.bottom + r) continue;
      const f = (y - q.y + r) / (2 * r);
      return f > 1 ? 1 : f;
    }
    return 0;
  };
  World.prototype.poolAt = function (x, y) {
    for (const q of this.pools) if (x >= q.x1 && x <= q.x2 && y <= q.bottom + 20) return q;
    return null;
  };
  // a door under water is dark: nobody goes in until the water is let out again
  World.prototype.flooded = function (d) {
    for (const q of this.pools) if (d.x > q.x1 && d.x < q.x2 && q.y < d.y - 3 && d.y < q.bottom + 2) return true;
    return false;
  };
  // a door whose ledge she can climb out onto from the water: the surface at its top (give or take a little), she beside
  // it or over it, not under it, and no further off than she would swim. Returns [door, where she stands on the ledge,
  // how far off its end she is, which way to swim]
  const SWIM = 42, SWIM_TO = 96;
  // the lights of a dark stage, each { x, y, r, kind }: a spot that follows a puppet ({ follow: k }), a spot that wanders
  // between two points ({ path: [a, b], T, ph }), a lantern hung on a sandbag ({ weight: k }), a lamp at a place
  // ({ at: [x, y] }) - burning all the time, or lit by a plate ({ plate: k, dur }) for dur seconds (for good without dur)
  const LIT = 0.75; // the full light reaches 0.71 of the radius, the half light 0.78: a hook wakes inside 0.75
  World.prototype.lights = function () {
    const out = [];
    for (const L of this.lightDefs) {
      if (L.follow != null) {
        const p = this.puppets[L.follow];
        if (!p || p.mode === 'gone') continue;
        out.push({ x: (p.x[LS] + p.x[RS] + p.x[LP] + p.x[RP]) / 4, y: (p.y[LS] + p.y[RS] + p.y[LP] + p.y[RP]) / 4, r: L.r || 110, kind: 'spot' });
      } else if (L.path) {
        const u = 0.5 - 0.5 * Math.cos(2 * Math.PI * (this.t / (L.T || 4) + (L.ph || 0)));
        const a = L.path[0], b = L.path[1];
        out.push({ x: a[0] + (b[0] - a[0]) * u, y: a[1] + (b[1] - a[1]) * u, r: L.r || 95, kind: 'spot' });
      } else if (L.rig != null) {
        // a spotlight on a carriage: its beam falls straight down, and its pool lies at depth y; lead the carriage
        // and the light goes with it
        const k = L.rig, rig = this.rigs[k];
        if (!rig) continue;
        const p = rigPos(rig, this.rigT(k, this.t));
        out.push({ x: p[0] + (L.dx || 0), y: L.y, r: L.r || 100, kind: 'beam', fx: p[0] + (L.dx || 0), fy: p[1] });
      } else if (L.weight != null) {
        const w = this.weights[L.weight];
        if (!w || w.gone) continue;
        out.push({ x: w.x, y: w.y, r: L.r || 90, kind: 'lantern' });
      } else if (L.at) {
        let on = 1;
        if (L.plate != null) {
          const pl = this.platforms[L.plate];
          on = pl && pl.pressed ? (L.dur ? clamp((L.dur - (this.t - pl.pressT)) / 0.25, 0, 1) : 1) : 0;
        }
        if (on > 0) out.push({ x: L.at[0], y: L.at[1], r: (L.r || 100) * (0.6 + 0.4 * on), kind: 'lamp', on });
      }
    }
    return out;
  };
  World.prototype.lit = function (x, y) {
    for (const L of this.lights()) if (Math.hypot(x - L.x, y - L.y) <= L.r * LIT) return true;
    return false;
  };
  World.prototype.dockFor = function (cx, cy) {
    const q = this.poolAt(cx, cy);
    if (!q) return null;
    let best = null;
    for (const d of this.doors) {
      const pl = this.platforms[d.plat];
      if (pl.off || this.flooded(d) || Math.abs(q.y - d.y) > 8 || cy > q.y + 30) continue;
      const off = cx < pl.minx ? pl.minx - cx : cx > pl.maxx ? cx - pl.maxx : 0;
      if (off > SWIM_TO || (best && off >= best[2])) continue;
      best = [d, clamp(cx, pl.minx + 14, pl.maxx - 14), off, cx < pl.minx ? 1 : -1];
    }
    return best;
  };
  // splashes: something comes down into the water fast
  World.prototype.splashes = function () {
    for (const p of this.puppets) {
      if (p.mode !== 'phys') { p.inW = false; continue; }
      // the first of her to touch the water: the lowest joint
      let lo = 0;
      for (let i = 1; i < NP; i++) if (p.y[i] > p.y[lo]) lo = i;
      const q = this.poolAt(p.x[lo], p.y[lo]), inW = !!q && p.y[lo] > q.y;
      if (inW && !p.inW) {
        const vy = (p.y[lo] - p.py[lo]) / DT;
        if (vy > 90) this.events.push({ type: 'splash', x: p.x[lo], y: q.y, v: vy, id: p.id });
      }
      p.inW = inW;
    }
    for (const w of this.weights) {
      if (w.gone) continue;
      const q = this.poolAt(w.x, w.y), inW = !!q && w.y > q.y;
      if (inW && !w.inW && (w.y - w.py) / DT > 90) this.events.push({ type: 'splash', x: w.x, y: q.y, v: (w.y - w.py) / DT, weight: w.id });
      w.inW = inW;
    }
  };
  World.prototype.allSafe = function () {
    return this.puppets.every((p) => p.mode === 'save' || p.mode === 'gone');
  };

  World.prototype.beginSave = function (p, x, d) {
    d = d || this.door;
    const pl = this.platforms[d.plat];
    p.mode = 'save'; p.saveT = this.t; p.door = d; p.doorX0 = d.x; p.doorY0 = d.y;
    p.from = { x: Float64Array.from(p.x), y: Float64Array.from(p.y) };
    p.standX = clamp(x, pl.minx + 14, pl.maxx - 14);
    // the door is taken: she gets to her feet where she will wait her turn, on the side she came from
    const k = this.doorAhead(p);
    if (k) p.standX = this.waitSpot(p, d, k, (p.x[LS] + p.x[RS] + p.x[LP] + p.x[RP]) / 4);
    p.floorY = pl.y1 + ((p.standX - pl.x1) / (pl.dx || 1)) * pl.dy - PLAT_R;
    p.walkDur = Math.abs(d.x - p.standX) / 64;
    p.dir = d.x >= p.standX ? 1 : -1;
    this.events.push({ type: 'save', id: p.id, x: p.standX, y: p.floorY, safe: this.allSafe() });
    for (const s of this.strings) if (s.alive && s.hand && this.touches(s, p.id)) { s.alive = false; s.t = this.t; this.events.push({ type: 'letgo', x: this.ex(s.A), y: this.ey(s.A), id: s.id }); }
    for (const c of this.chains) {
      // what still hung from her drops away and is gone at once, so no loose ends scrawl across the stage after her
      if (c.pinA && c.pinA.t === 'p' && c.pinA.id === p.id) { c.pinA = null; c.fade = true; c.quick = true; }
      if (c.pinB && c.pinB.t === 'p' && c.pinB.id === p.id) { c.pinB = null; c.fade = true; c.quick = true; }
    }
  };

  const T_STAND = 0.55, T_JOY = 0.8, T_FADE = 0.75, WALK_V = 64, QUEUE_GAP = 32;
  // two at one door go in one after the other, never as one white blot: the one who came later waits half a step aside
  // and goes in when the one ahead is nearly through. How many are still ahead of p at its door (0: the way is clear)
  World.prototype.doorAhead = function (p) {
    let k = 0, busy = false;
    for (const q of this.puppets) {
      if (q === p || q.mode !== 'save' || q.door !== p.door) continue;
      if (q.saveT > p.saveT || (q.saveT === p.saveT && q.id > p.id)) continue;
      k++;
      if (q.inT == null || this.t - q.inT < T_JOY + 0.4 * T_FADE) busy = true;
    }
    return busy ? k : 0;
  };
  // where she waits her turn: k places from the door on the side she came from, or on the other side if her own side of
  // the ledge is too short
  World.prototype.waitSpot = function (p, d, k, fromX) {
    const pl = this.platforms[d.plat], gap = QUEUE_GAP * p.s * k, lo = pl.minx + 12, hi = pl.maxx - 12, x0 = fromX == null ? p.standX : fromX;
    const side = x0 < d.x - 0.5 ? -1 : x0 > d.x + 0.5 ? 1 : (hi - d.x >= d.x - lo ? 1 : -1);
    for (const sd of [side, -side]) { const x = d.x + sd * gap; if (x >= lo && x <= hi) return x; }
    return clamp(d.x + side * gap, lo, hi);
  };
  World.prototype.animate = function () {
    for (const p of this.puppets) {
      if (p.mode !== 'save') continue;
      const d = p.door || this.door;
      const t = this.t - p.saveT, s = p.s;
      // a door on a moving ledge carries her with it: she stands and walks on the ledge, wherever it has gone since
      const carX = d.x - p.doorX0, carY = d.y - p.doorY0;
      const base = p.floorY - 55 * s + carY;
      let cx = p.standX + carX, cy = base, pose = STAND, from = null, u = 1, alpha = 1;
      if (t < T_STAND) {
        u = ease(t / T_STAND); from = p.from; p.atX = p.standX;
      } else if (p.inT == null) {
        // on her feet: she walks to the door, or to where she waits her turn, and goes in once she is there and it is free
        const k = this.doorAhead(p), goal = (k ? this.waitSpot(p, d, k) : d.x) - carX, dx = goal - p.atX;
        if (Math.abs(dx) > 1e-6) {
          const mv = Math.sign(dx) * Math.min(Math.abs(dx), WALK_V * DT);
          p.atX += mv; p.walked += Math.abs(mv); p.dir = Math.sign(dx);
          const ph = (p.walked / (21 * s)) * Math.PI;
          cy = base - 1.6 * s * Math.abs(Math.cos(ph));
          pose = walkPose(Math.sin(ph), p.dir, Math.cos(ph));
        } else if (!k) p.inT = this.t;
        cx = p.atX + carX;
      }
      if (p.inT != null) {
        cx = d.x;
        const tj = this.t - p.inT;
        const k = clamp(tj / 0.22, 0, 1);
        pose = mixPose(STAND, JOY, ease(k));
        const hop = clamp((tj - 0.12) / 0.42, 0, 1);
        cy = base - 13 * s * Math.sin(Math.PI * hop);
        if (tj > T_JOY) {
          const f = clamp((tj - T_JOY) / T_FADE, 0, 1);
          alpha = 1 - f;
          cy -= 22 * ease(f);
          if (f >= 1) { p.mode = 'gone'; alpha = 0; }
        }
      }
      for (let i = 0; i < NP; i++) {
        let x = cx + pose[i][0] * s, y = cy + pose[i][1] * s;
        if (from) { x = from.x[i] + (x - from.x[i]) * u; y = from.y[i] + (y - from.y[i]) * u; }
        p.x[i] = p.px[i] = x; p.y[i] = p.py[i] = y;
      }
      p.alpha = alpha;
    }
  };

  function mixPose(a, b, k) {
    const out = [];
    for (let i = 0; i < NP; i++) out.push([a[i][0] + (b[i][0] - a[i][0]) * k, a[i][1] + (b[i][1] - a[i][1]) * k]);
    return out;
  }
  function walkPose(sw, dir, cs) {
    const p = STAND.map((q) => [q[0], q[1]]);
    const lift = (v) => Math.max(0, v) * 5;
    p[LF] = [-7 + dir * 8 * sw, 51 - lift(cs)];
    p[RF] = [7 - dir * 8 * sw, 51 - lift(-cs)];
    p[LK] = [(-5 + p[LF][0]) / 2 + dir * 3, 30 - lift(cs) * 0.5];
    p[RK] = [(5 + p[RF][0]) / 2 + dir * 3, 30 - lift(-cs) * 0.5];
    p[LH] = [-11 - dir * 6 * sw, 25.5];
    p[RH] = [11 + dir * 6 * sw, 25.5];
    p[LE] = [-9.5 - dir * 2.5 * sw, 8.6];
    p[RE] = [9.5 + dir * 2.5 * sw, 8.6];
    return p;
  }

  // a rig's own clock: world time, or the time since its plate started it
  World.prototype.rigT = function (k, t) {
    const t0 = this.rigT0[k];
    return t0 ? Math.max(0, t - t0) : t;
  };
  World.prototype.placeBlades = function (t) {
    for (const b of this.blades) {
      if (b.w != null) {
        const wt = this.weights[b.w];
        if (!wt || wt.gone) { b.x1 = b.x2 = -9999; b.y1 = b.y2 = -9999; continue; }
        // along the string it hangs on (kept when the string is gone)
        for (const s of this.strings) {
          if (!s.alive || s.kind !== 'fix' || s.B.t !== 'w' || s.B.id !== b.w) continue;
          const dx = wt.x - s.A.x, dy = wt.y - s.A.y, d = Math.hypot(dx, dy);
          if (d > 1) { b.ux = dx / d; b.uy = dy / d; }
          break;
        }
        const c = Math.cos((b.ang || 0) * Math.PI / 180), sn = Math.sin((b.ang || 0) * Math.PI / 180);
        const ux = b.ux * c - b.uy * sn, uy = b.ux * sn + b.uy * c;
        b.x1 = wt.x + ux * (wt.r + 1); b.y1 = wt.y + uy * (wt.r + 1); b.x2 = b.x1 + ux * b.len; b.y2 = b.y1 + uy * b.len;
        continue;
      }
      if (b.rig == null) continue;
      const rig = this.rigs[b.rig], p = rigPos(rig, this.rigT(b.rig, t));
      if (rig.t === 'snip') {
        // open scissors only show where the cut will be; they bite when they shut
        const a = ((rig.ang || 0) * Math.PI) / 180 + b.side * p[2];
        b.x1 = rig.cx; b.y1 = rig.cy; b.x2 = rig.cx + Math.cos(a) * b.len; b.y2 = rig.cy + Math.sin(a) * b.len;
        b.off = p[2] > 0.02;
        continue;
      }
      if (rig.t === 'wheel') {
        const a = p[2] + (b.at * Math.PI) / 180;
        b.x1 = rig.cx + Math.cos(a) * b.r0; b.y1 = rig.cy + Math.sin(a) * b.r0;
        b.x2 = rig.cx + Math.cos(a) * (b.r0 + b.len); b.y2 = rig.cy + Math.sin(a) * (b.r0 + b.len);
      } else {
        const a = (b.ang * Math.PI) / 180;
        b.x1 = p[0] + b.dx; b.y1 = p[1] + b.dy; b.x2 = b.x1 + Math.cos(a) * b.len; b.y2 = b.y1 + Math.sin(a) * b.len;
      }
    }
  };
  World.prototype.moveRigs = function (t) {
    if (!this.rigs.length) return;
    for (const m of this.movers) {
      const pl = this.platforms[m.pl], a = rigAnchor(this.rigs[m.rig], m, this.rigT(m.rig, t));
      const ddx = a[0] - m.a0[0], ddy = a[1] - m.a0[1];
      pl.vx = m.x1 + ddx - pl.x1; pl.vy = m.y1 + ddy - pl.y1;
      pl.x1 = m.x1 + ddx; pl.y1 = m.y1 + ddy; pl.x2 = m.x2 + ddx; pl.y2 = m.y2 + ddy;
      pl.minx = Math.min(pl.x1, pl.x2); pl.maxx = Math.max(pl.x1, pl.x2); pl.miny = Math.min(pl.y1, pl.y2); pl.maxy = Math.max(pl.y1, pl.y2);
    }
    if (this.movers.length) for (const d of this.doors) { const pl = this.platforms[d.plat]; if (pl.mover) { d.x += pl.vx; d.y += pl.vy; } }
    this.placeBlades(t);
    for (const s of this.strings) {
      if (s.rig == null) continue;
      const a = rigAnchor(this.rigs[s.rig], { dx: s.rdx, dy: s.rdy, ang: s.ang }, this.rigT(s.rig, t));
      s.A.x = a[0]; s.A.y = a[1]; s.ax = a[0]; s.ay = a[1];
    }
    for (const hk of this.hooks) {
      if (hk.rig == null) continue;
      const a = rigAnchor(this.rigs[hk.rig], hk, this.rigT(hk.rig, t));
      hk.ax = a[0]; hk.ay = a[1]; hk.x = a[0]; hk.y = a[1] + hk.len;
    }
  };
  // a cannon's aiming handle: a ring standing up from the middle of the barrel (on its upper side)
  // the handle stays on one side of the barrel for the whole of its range (the upper side at the middle of the range)
  function aimSide(c) { const m = c.aim ? (c.aim[0] + c.aim[1]) / 2 : c.ang; return Math.cos((m * Math.PI) / 180) >= 0 ? -1 : 1; }
  function aimHandle(c, a) {
    const L = c.len * 0.55, b = a + (aimSide(c) * Math.PI) / 2;
    return [c.x + Math.cos(a) * L + Math.cos(b) * 16, c.y + Math.sin(a) * L + Math.sin(b) * 16];
  }
  // the barrel angle (degrees) that puts the handle under a finger at (px, py)
  function aimFromPointer(c, px, py) {
    const d = Math.atan2(aimSide(c) * 16, c.len * 0.55);
    let a = ((Math.atan2(py - c.y, px - c.x) - d) * 180) / Math.PI;
    // keep it next to where the barrel is now (no jump across -180/180)
    while (a - c.ang > 180) a -= 360;
    while (a - c.ang < -180) a += 360;
    return a;
  }
  // where a cannon's muzzle is, and which way it points
  World.prototype.muzzle = function (c) {
    const a = (c.ang * Math.PI) / 180;
    return [c.x + Math.cos(a) * c.len, c.y + Math.sin(a) * c.len, Math.cos(a), Math.sin(a)];
  };
  // a player's hand on a cannon's ring: turn it toward this angle (within its range)
  // the barrel clicks into marks every 10 degrees within its range
  World.prototype.setAim = function (k, ang) {
    const c = this.cannons[k];
    if (!c || !c.aim || this.status !== 'play') return false;
    const lo = Math.ceil(Math.min(c.aim[0], c.aim[1]) / 10) * 10, hi = Math.floor(Math.max(c.aim[0], c.aim[1]) / 10) * 10;
    c.target = clamp(Math.round(ang / 10) * 10, lo, hi);
    return true;
  };
  World.prototype.moveCannons = function () {
    for (const c of this.cannons) {
      if (c.target !== c.ang) c.ang += clamp(c.target - c.ang, -100 * DT, 100 * DT);
      if (c.load >= 0) {
        if (this.t - c.loadT < c.delay) continue;
        // fire: she comes out of the muzzle, tucked, at full speed along the barrel
        const p = this.puppets[c.load], m = this.muzzle(c), vx = m[2] * c.power * DT, vy = m[3] * c.power * DT;
        const cx = m[0] + m[2] * 14, cy = m[1] + m[3] * 14, a = Math.atan2(m[3], m[2]) + Math.PI / 2, cs = Math.cos(a), sn = Math.sin(a);
        for (let i = 0; i < NP; i++) {
          const q = REST[i], qx = q[0] * 0.55, qy = q[1] * 0.55;
          p.x[i] = cx + qx * cs - qy * sn; p.y[i] = cy + qx * sn + qy * cs; p.px[i] = p.x[i] - vx; p.py[i] = p.y[i] - vy;
        }
        p.mode = 'phys';
        c.load = -1; c.fired++; c.cool = this.t + 0.5;
        this.events.push({ type: 'boom', id: c.id, x: m[0], y: m[1], ux: m[2], uy: m[3] });
        continue;
      }
      if (this.t < c.cool) continue;
      const m = this.muzzle(c);
      for (const p of this.puppets) {
        if (p.mode !== 'phys' || this.hasStrings(p.id)) continue;
        const t = G2T(p);
        if (Math.hypot(t[0] - m[0], t[1] - m[1]) > 24) continue;
        p.mode = 'cannon'; c.load = p.id; c.loadT = this.t;
        this.events.push({ type: 'load', id: c.id, x: m[0], y: m[1] });
        break;
      }
    }
  };
  // hooks hanging under a beam follow it
  World.prototype.moveBeamHooks = function () {
    for (const hk of this.hooks) {
      if (hk.beam == null) continue;
      const b = this.planks[hk.beam];
      hk.ax = b.ax + (b.bx - b.ax) * hk.bu; hk.ay = b.ay + (b.by - b.ay) * hk.bu; hk.x = hk.ax; hk.y = hk.ay + hk.len;
    }
  };
  // fly lines follow their rings at a hand's pace
  World.prototype.moveHandles = function () {
    for (const h of this.handles) {
      const d = clamp(h.target - h.pull, -h.v * DT, h.v * DT);
      const was = h.moving;
      h.moving = Math.abs(d) > 1e-6;
      if (!h.moving) continue;
      if (!was) this.events.push({ type: h.pool != null ? 'valve' : 'rope', id: h.id, x: h.x, y: h.y + h.pull });
      const p0 = h.pull;
      h.pull += d;
      // a valve: the water follows it; a click at every mark the surface passes
      if (h.pool != null && this.pools[h.pool]) {
        this.pools[h.pool].y = this.pools[h.pool].y0 - h.pull;
        for (const n of h.notches) if ((p0 < n && h.pull >= n) || (p0 > n && h.pull <= n)) this.events.push({ type: 'mark', id: h.id, n, x: h.x, y: h.y });
      }
      // a string may be tied to more than one ring: it is shortened by all of them
      for (const k of h.strings) {
        const st = this.strings[k];
        if (!st || !st.alive) continue;
        let sum = 0;
        for (const q of this.handles) if (q.strings.indexOf(k) >= 0) sum += q.pull;
        st.len = Math.max(12, st.len0 - sum);
      }
    }
  };
  // a player's hand on a ring: pull it to this depth (0 .. max)
  World.prototype.setHandle = function (k, pull) {
    const h = this.handles[k];
    if (!h || this.status !== 'play') return false;
    let best = h.notches[0];
    for (const n of h.notches) if (Math.abs(n - pull) < Math.abs(best - pull)) best = n;
    h.target = best;
    return true;
  };
  // carriages in hand run along the bar to their mark at a hand's pace, whatever the hand does
  World.prototype.moveCars = function () {
    for (const k of this.cars) {
      const r = this.rigs[k], d = clamp(r.target - r.x, -(r.v || 150) * DT, (r.v || 150) * DT), was = r.moving;
      r.moving = Math.abs(d) > 1e-6;
      if (!r.moving) continue;
      if (!was) this.events.push({ type: 'rope', id: k, x: r.x, y: r.y != null ? r.y : BAR_Y });
      const x0 = r.x;
      r.x += d;
      for (const n of r.notches || [r.x0]) if ((x0 < n && r.x >= n) || (x0 > n && r.x <= n)) this.events.push({ type: 'notch', car: k, x: n });
    }
  };
  // a player's hand on a carriage's ring: lead it toward x (it clicks into the nearest of its marks)
  World.prototype.setCar = function (k, x) {
    const r = this.rigs[k];
    if (!r || r.t !== 'car' || this.status !== 'play') return false;
    const marks = r.notches || [r.x0];
    let best = marks[0];
    for (const n of marks) if (Math.abs(n - x) < Math.abs(best - x)) best = n;
    r.target = best;
    return true;
  };
  // gold strings: the hand pulls one back at its own pace, mark by mark; let go, it snaps straight (fastest at the end)
  World.prototype.placeHarp = function (h) {
    const P = this.platforms, pts = harpPts(h, h.depth);
    if (h.kind === 'ledge') {
      const pl = P[h.segs[0]];
      pl.hv = [pts[0][0] - pl.x1, pts[0][1] - pl.y1, pts[1][0] - pl.x2, pts[1][1] - pl.y2];
      setSeg(pl, pts[0][0], pts[0][1], pts[1][0], pts[1][1], h.nx, h.ny);
      return;
    }
    const a = P[h.segs[0]], b = P[h.segs[1]], vx = pts[1][0] - a.x2, vy = pts[1][1] - a.y2;
    a.hv = [0, 0, vx, vy]; b.hv = [vx, vy, 0, 0];
    setSeg(a, pts[0][0], pts[0][1], pts[1][0], pts[1][1], h.nx, h.ny);
    setSeg(b, pts[1][0], pts[1][1], pts[2][0], pts[2][1], h.nx, h.ny);
  };
  World.prototype.moveHarps = function () {
    for (const h of this.harps) {
      const was = h.depth;
      if (h.snap >= 0) {
        const u = (this.t - h.snap) / h.tau;
        if (u >= 1) {
          h.depth = 0; h.snap = -1; h.hitT = this.t;
          const m = harpPts(h, 0)[h.kind === 'ledge' ? 0 : 1];
          this.events.push({ type: 'twang', id: h.id, x: m[0], y: m[1] });
          this.throwFrom(h);
        } else h.depth = h.from * Math.cos((Math.PI / 2) * u);
      } else {
        const d = clamp(h.target - h.depth, -h.v * DT, h.v * DT);
        h.moving = Math.abs(d) > 1e-6;
        h.depth += d;
        // a click at every mark it reaches
        if (h.moving) for (const n of h.d) if ((was < n && h.depth >= n) || (was > n && h.depth <= n)) this.events.push({ type: 'notch', id: h.id, n });
        if (h.rel && !h.moving) {
          h.rel = false;
          if (h.depth > 0.5) { h.snap = this.t; h.from = h.depth; h.target = 0; this.events.push({ type: 'loose', id: h.id, d: h.depth }); }
        }
      }
      this.placeHarp(h);
    }
  };
  // the string straightens and throws the whole of whatever lies on it, square to itself, as fast as it came back
  World.prototype.throwFrom = function (h) {
    const v = h.from * h.pow * DT, on = (k) => h.segs.indexOf(k) >= 0;
    for (const p of this.puppets) {
      if (p.mode !== 'phys') continue;
      let touch = false;
      for (let i = 0; i < NP && !touch; i++) if (p.cn[i] && on(p.cpl[i])) touch = true;
      if (!touch) continue;
      let mx = 0, my = 0, ms = 0;
      for (let i = 0; i < NP; i++) { const m = 1 / p.im[i]; mx += (p.x[i] - p.px[i]) * m; my += (p.y[i] - p.py[i]) * m; ms += m; }
      mx /= ms; my /= ms;
      // she goes square to the string at its speed, and hardly turns
      const bx = h.nx * v, by = h.ny * v;
      for (let i = 0; i < NP; i++) {
        const rx = (p.x[i] - p.px[i]) - mx, ry = (p.y[i] - p.py[i]) - my;
        p.px[i] = p.x[i] - (bx + rx * 0.25); p.py[i] = p.y[i] - (by + ry * 0.25);
      }
      p.restT = 0;
      this.events.push({ type: 'thrown', id: p.id, harp: h.id });
    }
    for (const w of this.weights) {
      if (w.gone || !w.cn || !on(w.cpl)) continue;
      w.px = w.x - h.nx * v; w.py = w.y - h.ny * v;
    }
  };
  // a player's hand on a gold string: pull it back toward this depth (it clicks into the nearest mark, or straight)
  World.prototype.setHarp = function (k, depth) {
    const h = this.harps[k];
    if (!h || this.status !== 'play' || h.snap >= 0) return false;
    let best = 0;
    for (const n of h.d) if (Math.abs(n - depth) < Math.abs(best - depth)) best = n;
    h.target = best; h.rel = false;
    return true;
  };
  // the hand lets go: it snaps once it has come to its mark; let go unpulled, it only sounds (a pluck)
  World.prototype.releaseHarp = function (k) {
    const h = this.harps[k];
    if (!h || this.status !== 'play' || h.snap >= 0) return false;
    if (h.target <= 0 && h.depth <= 0.5) { h.hitT = this.t; this.events.push({ type: 'pluck', id: h.id }); return true; }
    h.rel = true;
    return true;
  };
  // skittles: a standing one is knocked over by the first touch
  World.prototype.knock = function (q, by) {
    if (!q.up) return;
    q.up = false; q.t = this.t;
    q.pax = q.ax; q.pay = q.ay; q.pbx = q.bx; q.pby = q.by;
    this.events.push({ type: 'knock', id: q.id, x: (q.ax + q.bx) / 2, y: (q.ay + q.by) / 2, by });
  };
  // push a body point (inverse mass im, moved by mv) and a skittle apart along a contact h (u: where along the skittle)
  World.prototype.pinPush = function (q, h, im, mv) {
    const fa = 1 - h.u, fb = h.u, wa = q.im * fa, wb = q.im * fb, W = im + wa * fa + wb * fb, lam = h.pen / (W || 1e-9);
    mv(h.nx * lam * im, h.ny * lam * im);
    q.ax -= h.nx * lam * wa; q.ay -= h.ny * lam * wa; q.bx -= h.nx * lam * wb; q.by -= h.ny * lam * wb;
  };
  World.prototype.solvePins = function () {
    const P = this.pins;
    for (const q of P) {
      if (q.up) continue;
      // rigid
      const dx = q.bx - q.ax, dy = q.by - q.ay, d = Math.sqrt(dx * dx + dy * dy) || 1e-9, df = (d - q.len) / d / 2;
      q.ax += dx * df; q.ay += dy * df; q.bx -= dx * df; q.by -= dy * df;
      // against the ledges (plates and the rims of hoops too; not the gold strings)
      const n = Math.max(2, Math.ceil(q.len / 5));
      for (const pl of this.platforms) {
        if (pl.off || pl.harp != null) continue;
        const R = q.r + pl.r;
        if (Math.max(q.ax, q.bx) < pl.minx - R || Math.min(q.ax, q.bx) > pl.maxx + R || Math.max(q.ay, q.by) < pl.miny - R || Math.min(q.ay, q.by) > pl.maxy + R) continue;
        for (let k = 0; k <= n; k++) {
          const u = k / n, qx = q.ax + (q.bx - q.ax) * u, qy = q.ay + (q.by - q.ay) * u;
          let t = ((qx - pl.x1) * pl.dx + (qy - pl.y1) * pl.dy) * pl.invL2;
          t = t < 0 ? 0 : t > 1 ? 1 : t;
          const cx = pl.x1 + t * pl.dx, cy = pl.y1 + t * pl.dy;
          let nx = qx - cx, ny = qy - cy;
          const d2 = nx * nx + ny * ny;
          if (d2 >= R * R) continue;
          let dd = Math.sqrt(d2);
          if (dd < 1e-6) { nx = pl.nx; ny = pl.ny; dd = 0; } else { nx /= dd; ny /= dd; }
          const pen = R - dd, fa = 1 - u, fb = u, c = pen / (fa * fa + fb * fb);
          q.ax += nx * c * fa; q.ay += ny * c * fa; q.bx += nx * c * fb; q.by += ny * c * fb;
          if (u < 0.34) q.gA = 1;
          if (u > 0.66) q.gB = 1;
        }
      }
    }
    // skittle against skittle: a falling one knocks the next
    for (let a = 0; a < P.length; a++) for (let b = a + 1; b < P.length; b++) {
      const A = P[a], B = P[b];
      if (A.up && B.up) continue;
      const st = closestSS(A.ax, A.ay, A.bx, A.by, B.ax, B.ay, B.bx, B.by);
      const ax = A.ax + (A.bx - A.ax) * st[0], ay = A.ay + (A.by - A.ay) * st[0], bx = B.ax + (B.bx - B.ax) * st[1], by = B.ay + (B.by - B.ay) * st[1];
      let nx = bx - ax, ny = by - ay;
      const d = Math.sqrt(nx * nx + ny * ny), R = A.r + B.r;
      if (d >= R) continue;
      if (A.up) this.knock(A, -2); if (B.up) this.knock(B, -2);
      if (d < 1e-6) { nx = 1; ny = 0; } else { nx /= d; ny /= d; }
      const pen = R - d, ua = st[0], ub = st[1];
      const wa1 = A.im * (1 - ua), wa2 = A.im * ua, wb1 = B.im * (1 - ub), wb2 = B.im * ub;
      const W = wa1 * (1 - ua) + wa2 * ua + wb1 * (1 - ub) + wb2 * ub, lam = pen / (W || 1e-9);
      A.ax -= nx * lam * wa1; A.ay -= ny * lam * wa1; A.bx -= nx * lam * wa2; A.by -= ny * lam * wa2;
      B.ax += nx * lam * wb1; B.ay += ny * lam * wb1; B.bx += nx * lam * wb2; B.by += ny * lam * wb2;
    }
  };

  // a hoop flown through: it lights, and opens or starts what it is wired to
  World.prototype.hoopDone = function (h, p) {
    h.done = true; h.doneT = this.t;
    this.events.push({ type: 'hoop', id: h.id, x: h.x, y: h.y, pid: p ? p.id : -1 });
    for (const k of h.runs) if (this.rigT0[k] === Infinity) { this.rigT0[k] = this.t; this.events.push({ type: 'start', rig: k }); }
    for (const k of h.fans) { const fn = this.fans[k]; if (fn && !fn.on) { fn.on = true; fn.onT = this.t; this.events.push({ type: 'fan', id: k, x: fn.x, y: fn.y }); } }
    for (const k of h.rel) this.cutString(k, 0.02, 'release');
    for (const k of h.bags) this.openBag(k);
    if (h.gates.length) this.updateGates();
  };
  // a sandbag's hole opens: the sand starts to run
  World.prototype.openBag = function (k) {
    const w = this.weights[k];
    if (!w || !w.sand || w.leak) return;
    w.leak = true; w.leakT = this.t;
    this.events.push({ type: 'leak', weight: k, x: w.x, y: w.y });
  };
  // the folds of a curtain, gathered by g (0 spread out .. 1 bunched at its side)
  World.prototype.placeCurtain = function (c, g, first) {
    c.g = g;
    const n = c.n, full = (c.x2 - c.x1) / (n - 1), sp = full + (c.bunch - full) * g;
    for (let k = 0; k < n; k++) {
      const pl = this.platforms[c.folds[k]], x = c.side > 0 ? c.x2 - (n - 1 - k) * sp : c.x1 + k * sp, x0 = pl.x1;
      setSeg(pl, x, c.y1 + 3, x, c.y2, 1, 0);
      pl.vx = first ? 0 : x - x0; pl.vy = 0;
    }
  };
  World.prototype.moveCurtains = function () {
    for (const c of this.curtains) {
      let g = 0;
      for (const h of this.handles) if (h.curtain === c.id) g = Math.max(g, h.pull / (h.max || 1));
      if (Math.abs(g - c.g) > 1e-9) this.placeCurtain(c, clamp(g, 0, 1), false);
      else for (const k of c.folds) this.platforms[k].vx = 0;
    }
  };
  // the wings: a free puppet (with whoever holds her hand) or a free sandbag that has gone off one side, between the
  // wings' heights, is put back in behind the other side, as fast as it went
  World.prototype.wingsWrap = function () {
    const wg = this.wings, m = wg.m, W = this.W, span = W + 2 * m;
    const moved = new Set();
    for (const p of this.puppets) {
      if (p.mode !== 'phys' || moved.has(p.id) || this.hasStrings(p.id) || this.heldUp(p.id)) continue;
      const c = G2T(p);
      if (c[1] < wg.y1 || c[1] > wg.y2) continue;
      const dx = c[0] < -m ? span : c[0] > W + m ? -span : 0;
      if (!dx) continue;
      const group = [p.id].concat(this.handsOf(p.id));
      for (const id of group) {
        if (moved.has(id)) continue;
        moved.add(id);
        const q = this.puppets[id];
        for (let i = 0; i < NP; i++) { q.x[i] += dx; q.px[i] += dx; }
        q.hp = null;
        this.shiftChains('p', id, dx);
      }
      this.events.push({ type: 'wing', side: dx > 0 ? 'l' : 'r', y: c[1], id: p.id, ids: group });
    }
    for (const w of this.weights) {
      if (w.gone || w.y < wg.y1 || w.y > wg.y2) continue;
      let tied = false;
      for (const s of this.strings) if (s.alive && ((s.A.t === 'w' && s.A.id === w.id) || (s.B.t === 'w' && s.B.id === w.id))) { tied = true; break; }
      if (tied) continue;
      const dx = w.x < -m ? span : w.x > W + m ? -span : 0;
      if (!dx) continue;
      w.x += dx; w.px += dx;
      this.shiftChains('w', w.id, dx);
      this.events.push({ type: 'wing', side: dx > 0 ? 'l' : 'r', y: w.y, weight: w.id });
    }
  };

  // the loose ends of cut strings that trail from a body go round with it
  World.prototype.shiftChains = function (t, id, dx) {
    const on = (e) => !!e && e.t === t && e.id === id;
    for (const c of this.chains) {
      if (!on(c.pinA) && !on(c.pinB)) continue;
      for (let k = 0; k < c.n; k++) { c.x[k] += dx; c.px[k] += dx; }
    }
  };

  World.prototype.step = function () {
    if (this.status === 'won') return;
    if (this.handles.length) this.moveHandles();
    if (this.curtains.length) this.moveCurtains();
    if (this.harps.length) this.moveHarps();
    if (this.cars) this.moveCars();
    this.moveRigs(this.t + DT);
    this.physics(0.9993);
    if (this.beamHooks) this.moveBeamHooks();
    if (this.cannons.length) this.moveCannons();
    if (this.wBlades) this.placeBlades(this.t + DT);
    this.t += DT; this.n++;
    if (this.pools.length) this.splashes();
    if (this.status !== 'lost') this.checks();
    this.animate();
    if (this.cosmetic) this.stepChains();
  };

  // ---- tests: play a scripted solution ----
  // actions: [[timeSeconds, [stringIds...]], ...] ; ids index strings in creation order (hook strings get later ids)
  function simulate(level, actions, opts) {
    opts = opts || {};
    const w = new World(level, { cosmetic: false });
    const maxT = opts.maxT || 16;
    const acts = (actions || []).map((a) => ({ t: a[0], ids: a[1], done: false }));
    while (w.t < maxT) {
      for (const a of acts) {
        if (!a.done && w.t >= a.t) {
          a.done = true;
          for (const id of a.ids) w.cutAction(id);
        }
      }
      w.step();
      if (w.status === 'lost' || w.status === 'won') break;
      if (w.allSafe() && acts.every((a) => a.done)) break;
    }
    return {
      status: w.allSafe() ? 'safe' : w.status,
      t: +w.t.toFixed(2),
      sparks: w.sparks.filter((s) => s.taken).length,
      of: w.sparks.length,
      world: w,
    };
  }

  return {
    W, H, BAR_Y, DT, PLAT_R, LIP, BREAK_V, World, simulate, PART, sagPath, rigPos, rigAnchor, yankCable, yankSleeve, aimHandle, aimFromPointer, harpPts, plateSink,
    poses: { REST, STAND, JOY }, mixPose, walkPose,
    idx: { HEAD, LS, RS, LP, RP, LE, LH, RE, RH, LK, LF, RK, RF, NP },
  };
});
