// pictures of a test scene in the built game: the scene is added to the levels, played with its solution, and frozen at
// each of the given moments for a picture of a part of the stage
// usage: node lab/v47/mechshot.js out.png spec.json
// spec: [{ "scene": "path.json", "sol": [[t,[ids]]] (else the scene's), "at": [t, ...], "clip": [x, y, w, h] (world),
//          "label": "...", "dark": false }]
const { chromium } = require('playwright');
const fs = require('fs'), path = require('path');
(async () => {
  const root = path.join(__dirname, '../..');
  const body = fs.readFileSync(path.join(root, 'dist/niti.html'), 'utf8');
  const file = path.join(__dirname, 'wrapped.html');
  fs.writeFileSync(file, '<!doctype html><html><head><meta charset="utf-8"><meta name="viewport" content="width=device-width, initial-scale=1, viewport-fit=cover"></head><body>' + body + '</body></html>');
  const out = process.argv[2], spec = JSON.parse(fs.readFileSync(process.argv[3], 'utf8'));
  const browser = await chromium.launch();
  const page = await browser.newPage({ viewport: { width: 390, height: 844 }, deviceScaleFactor: 3 });
  const errs = [];
  page.on('pageerror', (e) => errs.push(e.message));
  page.on('console', (m) => { if (m.type() === 'error') errs.push(m.text()); });
  await page.goto('file://' + file);
  await page.evaluate(() => { window.__nitiNoIntro = true; });
  await page.waitForTimeout(500);
  const shots = [];
  for (const sp of spec) {
    const lv = JSON.parse(fs.readFileSync(path.resolve(path.dirname(process.argv[3]), sp.scene), 'utf8'));
    if (sp.patch) Object.assign(lv, sp.patch);
    const sol = sp.sol || lv.solution || [];
    await page.evaluate((lv) => {
      const L = window.NitiLevels;
      let i = L.findIndex((q) => q.id === lv.id);
      if (i < 0) { L.push(lv); i = L.length - 1; } else L[i] = lv;
      window.__done = new Set();
      window.__niti.load(i);
      if (window.__niti.state === 'cameo') window.__niti.skipCameo();
      if (window.__niti.state === 'intro') window.__niti.skipIntro();
    }, lv);
    for (const at of sp.at) {
      await page.evaluate(([sol, at]) => new Promise((resolve) => {
        const t0 = performance.now();
        window.__niti.world.acc = 0;
        (function tick() {
          const w = window.__niti.world;
          for (const a of sol) if (w.t >= a[0] && !window.__done.has(a[0])) { window.__done.add(a[0]); for (const x of a[1]) w.cutAction(x); }
          if (w.t >= at || window.__niti.state === 'lost' || window.__niti.state === 'won' || performance.now() - t0 > 20000) { w.acc = -1e9; resolve(); return; }
          requestAnimationFrame(tick);
        })();
      }), [sol, at]);
      await page.waitForTimeout(120);
      const c = (sp.clips && sp.clips[sp.at.indexOf(at)]) || sp.clip || [0, 84, 400, 600];
      const a = await page.evaluate(([x, y]) => window.__niti.toScreen(x, y), [c[0], c[1]]);
      const b = await page.evaluate(([x, y]) => window.__niti.toScreen(x, y), [c[0] + c[2], c[1] + c[3]]);
      const t = await page.evaluate(() => window.__niti.world.t);
      const clip = { x: Math.max(0, a.x), y: Math.max(0, a.y), width: Math.min(390, b.x) - Math.max(0, a.x), height: Math.min(844, b.y) - Math.max(0, a.y) };
      shots.push({ row: sp.title, label: sp.names ? sp.names[sp.at.indexOf(at)] : (sp.label || lv.id) + ' t=' + t.toFixed(2), w: clip.width, h: clip.height, src: 'data:image/png;base64,' + (await page.screenshot({ clip })).toString('base64') });
    }
    // the way back: let the scene run on until it is lost, then pictures while it rewinds
    if (sp.rewind) {
      await page.evaluate(() => { window.__niti.world.acc = 0; });
      await page.evaluate((sol) => new Promise((resolve) => {
        const t0 = performance.now();
        (function w() {
          const wd = window.__niti.world;
          if (window.__niti.state === 'play') for (const a of sol) if (wd.t >= a[0] && !window.__done.has(a[0])) { window.__done.add(a[0]); for (const x of a[1]) wd.cutAction(x); }
          if (window.__niti.state === 'rewind' || performance.now() - t0 > 15000) resolve(); else requestAnimationFrame(w);
        })();
      }), sol);
      let prev = 0;
      for (const ms of sp.rewind) {
        await page.waitForTimeout(ms - prev); prev = ms;
        const c = sp.clip || [0, 84, 400, 600];
        const a = await page.evaluate(([x, y]) => window.__niti.toScreen(x, y), [c[0], c[1]]);
        const b = await page.evaluate(([x, y]) => window.__niti.toScreen(x, y), [c[0] + c[2], c[1] + c[3]]);
        const clip = { x: Math.max(0, a.x), y: Math.max(0, a.y), width: Math.min(390, b.x) - Math.max(0, a.x), height: Math.min(844, b.y) - Math.max(0, a.y) };
        const st = await page.evaluate(() => window.__niti.state);
        shots.push({ label: (sp.label || lv.id) + ' rewind +' + ms + 'ms ' + st, w: clip.width, h: clip.height, src: 'data:image/png;base64,' + (await page.screenshot({ clip })).toString('base64') });
      }
    }
  }
  const sheet = await browser.newPage({ viewport: { width: 1240, height: 400 } });
  const H = +(process.env.SHOT_H || 300);
  const cell = (s) => '<div><img src="' + s.src + '" style="height:' + H + 'px;width:' + Math.round((H * s.w) / s.h) + 'px;display:block"><div style="margin-top:3px">' + s.label + '</div></div>';
  if (spec.some((sp) => sp.title)) {
    // one row for each scene, with its title on the left
    const rows = [];
    for (const s of shots) { if (!rows.length || rows[rows.length - 1].t !== s.row) rows.push({ t: s.row, s: [] }); rows[rows.length - 1].s.push(s); }
    await sheet.setContent('<body style="margin:0;background:#111;color:#bbb;font:15px sans-serif;padding:10px;display:inline-block">' + rows.map((r) => '<div style="display:flex;gap:8px;align-items:flex-start;margin-bottom:12px"><div style="width:120px;color:#eee;font-size:17px;padding-top:6px">' + (r.t || '') + '</div>' + r.s.map(cell).join('') + '</div>').join('') + '</body>');
  } else await sheet.setContent('<body style="margin:0;background:#111;color:#ccc;font:12px sans-serif;display:flex;flex-wrap:wrap;gap:8px;padding:8px">' + shots.map(cell).join('') + '</body>');
  await sheet.screenshot({ path: out, fullPage: true });
  await browser.close();
  console.log('errors', JSON.stringify(errs));
})();
