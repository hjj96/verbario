// pictures of a test scene with the game's clock held in hand: a frame of the game happens only when this script says,
// 1/60 s each, so the moments after an event (glass breaking, the way back) come out the same every time
// usage: node lab/v52/fxshot.js out.png spec.json
// spec: [{ "scene": "path.json", "patch": {...}, "sol": [[t,[ids]]] (else the scene's), "title": "...",
//          "clip": [x, y, w, h] (world), "until": "broken" | t (s of the world), "frames": [k, ...] (frames after it),
//          "rewind": [k, ...] (frames after the way back begins), "names": [...] (one for each picture) }]
const { chromium } = require('playwright');
const fs = require('fs'), path = require('path');
(async () => {
  const root = path.join(__dirname, '../..');
  const body = fs.readFileSync(path.join(root, 'dist/niti.html'), 'utf8');
  const file = path.join(__dirname, 'wrapped-fx.html');
  fs.writeFileSync(file, '<!doctype html><html><head><meta charset="utf-8"><meta name="viewport" content="width=device-width, initial-scale=1, viewport-fit=cover"></head><body>' + body + '</body></html>');
  const out = process.argv[2], spec = JSON.parse(fs.readFileSync(process.argv[3], 'utf8'));
  // sound: with SOUND=1 the sounds are made too (into a silent card), so that an error in them shows
  const browser = await chromium.launch(process.env.SOUND ? { args: ['--autoplay-policy=no-user-gesture-required'] } : {});
  const page = await browser.newPage({ viewport: { width: 390, height: 844 }, deviceScaleFactor: 3 });
  const errs = [];
  page.on('pageerror', (e) => errs.push(e.message));
  page.on('console', (m) => { if (m.type() === 'error') errs.push(m.text()); });
  await page.addInitScript(() => {
    let q = [], now = 0;
    window.requestAnimationFrame = (cb) => { q.push(cb); return q.length; };
    window.__adv = (n) => { for (let i = 0; i < n; i++) { now += 1000 / 60; const r = q; q = []; for (const cb of r) cb(now); } };
    window.__nitiNoIntro = true;
  });
  await page.goto('file://' + file);
  await page.waitForTimeout(400);
  await page.evaluate(() => window.__adv(30));
  if (process.env.SOUND) await page.evaluate(() => { document.getElementById('btn-restart').click(); window.__adv(5); });
  const shots = [];
  // n frames on, cutting what the solution cuts when its moment comes; stop: a test that ends the run early
  const run = (n, stop) => page.evaluate(([n, stop]) => {
    const g = window.__niti;
    let f = 0;
    for (; f < n; f++) {
      const w = g.world;
      if (g.state === 'play' || g.state === 'lost') for (const a of window.__sol) if (w.t >= a[0] && !window.__done.has(a[0])) { window.__done.add(a[0]); for (const x of a[1]) w.cutAction(x); }
      if (stop === 'broken' && w.puppets.some((p) => p.broken)) break;
      if (stop === 'rewind' && g.state === 'rewind') break;
      if (typeof stop === 'number' && w.t >= stop) break;
      window.__adv(1);
    }
    return f;
  }, [n, stop]);
  for (const sp of spec) {
    const lv = JSON.parse(fs.readFileSync(path.resolve(path.dirname(process.argv[3]), sp.scene), 'utf8'));
    if (sp.patch) Object.assign(lv, sp.patch);
    await page.evaluate(([lv, sol]) => {
      const L = window.NitiLevels;
      let i = L.findIndex((q) => q.id === lv.id);
      if (i < 0) { L.push(lv); i = L.length - 1; } else L[i] = lv;
      window.__done = new Set(); window.__sol = sol;
      window.__niti.load(i);
      if (window.__niti.state === 'cameo') window.__niti.skipCameo();
      if (window.__niti.state === 'intro') window.__niti.skipIntro();
    }, [lv, sp.sol || lv.solution || []]);
    await run(4);
    const picture = async (label) => {
      const c = sp.clip || [0, 84, 400, 600];
      const a = await page.evaluate(([x, y]) => window.__niti.toScreen(x, y), [c[0], c[1]]);
      const b = await page.evaluate(([x, y]) => window.__niti.toScreen(x, y), [c[0] + c[2], c[1] + c[3]]);
      const clip = { x: Math.max(0, a.x), y: Math.max(0, a.y), width: Math.min(390, b.x) - Math.max(0, a.x), height: Math.min(844, b.y) - Math.max(0, a.y) };
      shots.push({ row: sp.title, label, w: clip.width, h: clip.height, src: 'data:image/png;base64,' + (await page.screenshot({ clip })).toString('base64') });
    };
    let k = 0, name = 0;
    const nm = (fallback) => (sp.names && sp.names[name++]) || fallback;
    const f0 = await run(1800, sp.until == null ? 'broken' : sp.until);
    const t0 = await page.evaluate(() => window.__niti.world.t);
    for (const at of sp.frames || []) { await run(at - k); k = at; await picture(nm('+' + at + ' frames (t ' + t0.toFixed(2) + ')')); }
    if (sp.rewind) {
      await run(1200, 'rewind');
      k = 0;
      for (const at of sp.rewind) { await run(at - k); k = at; await picture(nm('way back +' + at)); }
    }
    console.log(sp.title || lv.id, 'trigger after', f0, 'frames, t', t0.toFixed(3));
  }
  const sheet = await browser.newPage({ viewport: { width: 1240, height: 400 } });
  const H = +(process.env.SHOT_H || 300);
  const cell = (s) => '<div><img src="' + s.src + '" style="height:' + H + 'px;width:' + Math.round((H * s.w) / s.h) + 'px;display:block"><div style="margin-top:3px">' + s.label + '</div></div>';
  const rows = [];
  for (const s of shots) { if (!rows.length || rows[rows.length - 1].t !== s.row) rows.push({ t: s.row, s: [] }); rows[rows.length - 1].s.push(s); }
  await sheet.setContent('<body style="margin:0;background:#111;color:#bbb;font:15px sans-serif;padding:10px;display:inline-block">' + rows.map((r) => '<div style="display:flex;gap:8px;align-items:flex-start;margin-bottom:12px"><div style="width:120px;color:#eee;font-size:17px;padding-top:6px">' + (r.t || '') + '</div>' + r.s.map(cell).join('') + '</div>').join('') + '</body>');
  await sheet.screenshot({ path: out, fullPage: true });
  await browser.close();
  console.log('errors', JSON.stringify(errs));
})();
