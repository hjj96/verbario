// close-ups of the pressure plates of some levels, from the built game: before the press, just after, and later
// usage: node lab/v47/plateshot.js id,id,... out.png   (env AT: comma list of offsets from the press, default -0.3,0.04,0.12,0.6)
const { chromium } = require('playwright');
const fs = require('fs'), path = require('path');
(async () => {
  const root = path.join(__dirname, '../..');
  const body = fs.readFileSync(path.join(root, 'dist/niti.html'), 'utf8');
  const file = path.join(__dirname, 'wrapped.html');
  fs.writeFileSync(file, '<!doctype html><html><head><meta charset="utf-8"><meta name="viewport" content="width=device-width, initial-scale=1, viewport-fit=cover"></head><body>' + body + '</body></html>');
  const ids = process.argv[2].split(',');
  const offs = (process.env.AT || '-0.3,0.04,0.12,0.6').split(',').map(Number);
  const browser = await chromium.launch();
  const page = await browser.newPage({ viewport: { width: 390, height: 844 }, deviceScaleFactor: 3 });
  const errs = [];
  page.on('pageerror', (e) => errs.push(e.message));
  page.on('console', (m) => { if (m.type() === 'error') errs.push(m.text()); });
  await page.goto('file://' + file);
  await page.evaluate(() => { window.__nitiNoIntro = true; });
  await page.waitForTimeout(400);
  const shots = [];
  const C = require(path.join(root, 'src/core.js')), L = require(path.join(root, 'src/levels.js'));
  for (const id of ids) {
    const lv = L.find((l) => l.id === id); if (!lv) { errs.push('no level ' + id); continue; }
    // when is the first plate pressed in the solution?
    const w = new C.World(lv); let tp = null, pl = null;
    const acts = lv.solution.slice(); let ai = 0;
    while (w.t < 12 && tp == null && w.status === "play") { while (ai < acts.length && w.t >= acts[ai][0]) { for (const x of acts[ai][1]) w.cutAction(x); ai++; } w.step(); for (const e of w.events) if (e.type === 'press' && tp == null) { tp = w.t; pl = e.pl; } w.events.length = 0; }
    if (tp == null) { errs.push(id + ': no press'); continue; }
    const li = L.indexOf(lv);
    await page.evaluate((li) => { window.__cutDone = new Set(); window.__niti.load(li); }, li);
    for (const o of offs) {
      const at = tp + o;
      const st = await page.evaluate(([sol, at]) => new Promise((resolve) => {
        const t0 = performance.now();
        (function tick() {
          const w = window.__niti.world;
          for (const a of sol) if (w.t >= a[0] && !window.__cutDone.has(a[0])) { window.__cutDone.add(a[0]); for (const x of a[1]) w.cutAction(x); }
          if (w.t >= at || window.__niti.state !== 'play' || performance.now() - t0 > 20000) { resolve(window.__niti.state); return; }
          requestAnimationFrame(tick);
        })();
      }), [lv.solution, at]);
      const p = await page.evaluate((k) => { const q = window.__niti.world.platforms[k]; const a = window.__niti.toScreen((q.x1 + q.x2) / 2, (q.y1 + q.y2) / 2); return a; }, pl);
      const cw = 120, ch = 70;
      shots.push({ label: id + ' ' + (o >= 0 ? '+' : '') + o.toFixed(2) + 's', src: 'data:image/png;base64,' + (await page.screenshot({ clip: { x: Math.max(0, p.x - cw / 2), y: Math.max(0, p.y - ch / 2), width: cw, height: ch } })).toString('base64') });
    }
  }
  const sheet = await browser.newPage({ viewport: { width: 1200, height: 400 } });
  await sheet.setContent('<body style="margin:0;background:#111;color:#ccc;font:12px sans-serif;display:flex;flex-wrap:wrap;gap:6px;padding:6px">' + shots.map((s) => '<div><img src="' + s.src + '" style="width:288px;height:168px;display:block"><div>' + s.label + '</div></div>').join('') + '</body>');
  await sheet.screenshot({ path: process.argv[3], fullPage: true });
  await browser.close();
  console.log('errors', JSON.stringify(errs));
})();
