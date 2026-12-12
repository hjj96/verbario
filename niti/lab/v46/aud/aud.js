// Level audit, v46. usage: node aud.js <from> <to> [N] > out.jsonl
// For every level: how often random play wins (rand), how often the right moves at random moments win (time),
// whether another order works (order), each action's success window, naive strategies (nothing, rush, one big swipe),
// redundant actions, what the intended play actually touches (events) and what each cut does (verbs).
const C = require('../../../src/core.js');
const L = require('../../../src/levels.js');
const I = C.idx;
const from = +process.argv[2] || 0, to = +(process.argv[3] || L.length), N = +(process.argv[4] || 200);
let seed = 12345;
const rnd = () => { seed = (seed * 16807) % 2147483647; return (seed - 1) / 2147483646; };

function sim(lv, actions, maxT, track) {
  const w = new C.World(lv, { cosmetic: false });
  const acts = actions.map((a) => ({ t: a[0], ids: a[1], done: false })).sort((a, b) => a.t - b.t);
  const ev = {};
  while (w.t < maxT) {
    for (const a of acts) if (!a.done && w.t >= a.t) { a.done = true; for (const id of a.ids) w.cutAction(id); }
    w.step();
    if (w.events) { if (track) for (const e of w.events) ev[e.type] = (ev[e.type] || 0) + 1; w.events.length = 0; }
    if (w.status === 'lost' || w.status === 'won') break;
    if (w.allSafe() && acts.every((a) => a.done)) break;
  }
  const safe = w.allSafe();
  return { safe, all: safe && w.sparks.every((s) => s.taken), t: w.t, sparks: w.sparks.filter((s) => s.taken).length, ev, w };
}
const speed = (p) => { let v = 0; for (const j of [I.LS, I.RS, I.LP, I.RP]) v += Math.hypot(p.x[j] - p.px[j], p.y[j] - p.py[j]); return v / 4 / C.DT; };
// what each action of the intended play does
function verbsOf(lv, maxT) {
  const w = new C.World(lv, { cosmetic: false });
  const acts = lv.solution.map((a) => ({ t: a[0], ids: a[1], done: false }));
  const out = [];
  while (w.t < maxT && out.length < acts.length) {
    for (const a of acts) if (!a.done && w.t >= a.t) {
      a.done = true;
      const vs = [];
      for (const id of a.ids) {
        if (id === 'm') { vs.push('master'); continue; }
        if (typeof id === 'string' && /^[rcag]/.test(id)) { vs.push({ r: w.handles && w.handles[+id.slice(1, id.indexOf('='))] && w.handles[+id.slice(1, id.indexOf('='))].kind || 'ring', c: 'carriage', a: 'aim', g: id.endsWith('!') ? 'harp-release' : 'harp-pull' }[id[0]]); continue; }
        const s = typeof id === 'string' ? w.strings[w.hooks[+id.slice(1)].sid] : w.strings[id];
        if (!s) { vs.push('?'); continue; }
        if (s.pup >= 0 && s.A.t === 'p' && s.B.t === 'p') { vs.push('untie'); continue; }
        if (s.pup < 0) { const wt = s.B.t === 'w' ? w.weights[s.B.id] : null; vs.push(wt && wt.lift ? 'balloon' : wt ? 'bag' : 'other'); continue; }
        const p = w.puppets[s.pup];
        const holdBefore = w.strings.filter((q) => q.alive && w.touches(q, p.id)).length;
        const v = speed(p);
        vs.push((typeof id === 'string' ? 'hook:' : '') + (holdBefore > 1 ? 'loosen' : v > 110 ? 'release-moving' : 'drop'));
      }
      for (const id of a.ids) w.cutAction(id);
      out.push(vs.join('+'));
    }
    w.step();
    if (w.events) w.events.length = 0;
  }
  return out;
}
function permutations(a) {
  if (a.length <= 1) return [a];
  const out = [];
  a.forEach((x, i) => { for (const p of permutations(a.slice(0, i).concat(a.slice(i + 1)))) out.push([x].concat(p)); });
  return out;
}
const r2 = (v) => +v.toFixed(2), r3 = (v) => +v.toFixed(3);

for (let li = from; li < Math.min(to, L.length); li++) {
  const lv = L[li];
  const t0 = Date.now();
  const base = new C.World(lv, { cosmetic: false });
  const sol = lv.solution;
  const solRun = sim(lv, sol, lv.size ? 20 : 16, true);
  const maxT = Math.max(lv.size ? 18 : 12, solRun.t + 3);
  const pool = base.strings.filter((s) => !s.cable).map((s) => s.id).concat(base.hooks.map((h, k) => 'h' + k)).concat(base.master ? ['m'] : []);
  const cuttable = base.strings.filter((s) => !s.cable).map((s) => s.id).concat(base.master ? ['m'] : []);
  const last = sol[sol.length - 1][0];
  const tEnd = Math.max(3, last + 1.2);
  const cars = (lv.rigs || []).map((r, k) => (r.t === 'car' && r.notches ? { k, n: r.notches } : null)).filter(Boolean);
  const handles = base.handles || [];
  // random play: random strings, random grouping, random moments; handles, carriages and gold strings too
  let rWins = 0, rAll = 0, rLost = 0;
  for (let k = 0; k < N; k++) {
    const n = 1 + Math.floor(rnd() * Math.min(5, pool.length));
    const pick = pool.slice().sort(() => rnd() - 0.5).slice(0, n);
    const slots = 1 + Math.floor(rnd() * n);
    const times = Array.from({ length: slots }, () => 0.25 + rnd() * (tEnd - 0.25)).sort((a, b) => a - b);
    const acts = times.map((t) => [t, []]);
    pick.forEach((id, i) => acts[i < slots ? i : Math.floor(rnd() * slots)][1].push(id));
    base.harps.forEach((h, q) => {
      if (rnd() < 0.3) return;
      const t = 0.25 + rnd() * (tEnd - 0.25), d = h.d[Math.floor(rnd() * h.d.length)];
      acts.push([t, ['g' + q + '=' + d]], [t + 0.3 + rnd() * 0.6, ['g' + q + '!']]);
    });
    handles.forEach((h, q) => {
      for (let m = 0; m < 2; m++) { if (rnd() < (m ? 0.6 : 0.25)) continue; acts.push([0.25 + rnd() * (tEnd - 0.25), ['r' + q + '=' + h.notches[Math.floor(rnd() * h.notches.length)]]]); }
    });
    cars.forEach((c) => {
      for (let m = 0; m < 2; m++) { if (rnd() < (m ? 0.6 : 0.25)) continue; acts.push([0.25 + rnd() * (tEnd - 0.25), ['c' + c.k + '=' + c.n[Math.floor(rnd() * c.n.length)]]]); }
    });
    acts.sort((a, b) => a[0] - b[0]);
    const r = sim(lv, acts, maxT);
    if (r.safe) { rWins++; if (r.all) rAll++; } else if (r.w.status === 'lost') rLost++;
  }
  // the right moves in the right order at random moments
  let tWins = 0, tAll = 0;
  const NT = Math.round(N / 2);
  for (let k = 0; k < NT; k++) {
    const times = sol.map(() => 0.25 + rnd() * (tEnd - 0.25)).sort((a, b) => a - b);
    const r = sim(lv, sol.map((a, i) => [times[i], a[1]]), maxT);
    if (r.safe) { tWins++; if (r.all) tAll++; }
  }
  // another order at the same moments
  let orderOk = 0, orderTried = 0;
  if (sol.length >= 2) {
    const groups = sol.map((a) => a[1]);
    for (const p of permutations(groups.map((g, i) => i)).slice(1, 24)) {
      orderTried++;
      if (sim(lv, sol.map((a, i) => [a[0], groups[p[i]]]), maxT).safe) orderOk++;
    }
  }
  // each action's window (the others fixed), for getting through and for all sparks
  const windows = sol.map((a, k) => {
    const ta = a[0], prev = k ? sol[k - 1][0] : 0, next = k < sol.length - 1 ? sol[k + 1][0] : ta + 3;
    const test = (t) => sim(lv, sol.map((b, j) => (j === k ? [t, b[1]] : b)), maxT);
    let lo = ta, hi = ta, loS = ta, hiS = ta, sOn = true;
    const STEP = 0.03;
    for (let t = ta - STEP; t >= Math.max(prev + 0.01, ta - 1.2); t -= STEP) { const r = test(t); if (!r.safe) break; lo = t; if (sOn && r.all) loS = t; else sOn = false; }
    sOn = true;
    for (let t = ta + STEP; t <= Math.min(next - 0.01, ta + 1.2); t += STEP) { const r = test(t); if (!r.safe) break; hi = t; if (sOn && r.all) hiS = t; else sOn = false; }
    const capLo = lo <= Math.max(prev + 0.01, ta - 1.2) + STEP, capHi = hi >= Math.min(next - 0.01, ta + 1.2) - STEP;
    return { t: ta, w: r2(hi - lo + STEP), ws: r2(hiS - loS + STEP), open: capLo && capHi };
  });
  // naive play
  const nothing = sim(lv, [], maxT).safe;
  const rush = sim(lv, sol.map((a, i) => [r2(0.3 + 0.12 * i), a[1]]), maxT);
  let bigSwipe = null;
  for (const T of [0.3, 0.6, 1, 1.5, 2, 3]) if (cuttable.length > 1 && sim(lv, [[T, cuttable]], maxT).safe) { bigSwipe = T; break; }
  const drops = sol.length > 1 ? sol.map((a, k) => { const r = sim(lv, sol.filter((b, j) => j !== k), maxT); return r.safe ? (r.all ? 'free' : 'sparks') : 'need'; }) : [];
  const out = {
    i: li, id: lv.id, ch: lv.ch, name: lv.name, win: lv.win || '',
    sol: { t: r2(solRun.t), safe: solRun.safe, all: solRun.all, first: sol[0][0], last, acts: sol.length, ids: [].concat(...sol.map((a) => a[1])).length },
    pool: pool.length, puppets: lv.puppets.length, sparks: (lv.sparks || []).length,
    rand: r3(rWins / N), randAll: r3(rAll / N), randLost: r3(rLost / N), time: r3(tWins / NT), timeAll: r3(tAll / NT),
    order: orderTried ? r2(orderOk / orderTried) : null,
    windows, minW: windows.length ? Math.min(...windows.filter((x) => !x.open).map((x) => x.w).concat([9])) : 9,
    nothing, rush: rush.safe ? (rush.all ? 'all' : 'safe') : 'no', bigSwipe, drops,
    gap: r2(Math.max(sol[0][0], ...sol.map((a, k) => (k ? a[0] - sol[k - 1][0] : 0)))), tail: r2(solRun.t - last),
    ev: solRun.ev, verbs: verbsOf(lv, maxT), ms: Date.now() - t0,
  };
  console.log(JSON.stringify(out));
}
