// in-game frames of levels from the built game, by id: the start, the middle of the solution and after the last move.
// usage: node lab/v46/idshot.js id,id,... out.png
const { chromium } = require('playwright');
const fs = require('fs'), path = require('path');
(async () => {
  const root = path.join(__dirname, '../..');
  const body = fs.readFileSync(path.join(root, 'dist/niti.html'), 'utf8');
  const file = path.join(__dirname, 'wrapped-id.html');
  fs.writeFileSync(file, '<!doctype html><html><head><meta charset="utf-8"><meta name="viewport" content="width=device-width, initial-scale=1, viewport-fit=cover"></head><body>' + body + '</body></html>');
  const ids = process.argv[2].split(',');
  const browser = await chromium.launch();
  const page = await browser.newPage({ viewport: { width: 390, height: 844 } });
  const errs = [];
  page.on('pageerror', (e) => errs.push(e.message));
  page.on('console', (m) => { if (m.type() === 'error') errs.push(m.text()); });
  await page.goto('file://' + file);
  await page.evaluate(() => { window.__nitiNoIntro = true; });
  await page.waitForTimeout(400);
  const shots = [];
  for (const id of ids) {
    const li = await page.evaluate((id) => window.NitiLevels.findIndex((l) => l.id === id), id);
    if (li < 0) { errs.push('no level ' + id); continue; }
    await page.evaluate((li) => { window.__cutDone = new Set(); window.__niti.load(li); }, li);
    const sol = await page.evaluate((li) => window.NitiLevels[li].solution, li);
    const tl = sol[sol.length - 1][0];
    const all = { start: 0.15, mid: tl / 2, end: tl + 0.7 }; const marks = (process.env.MARKS || 'start,mid,end').split(',').map((k) => all[k]);
    for (const at of marks) {
      const st = await page.evaluate(([sol, at]) => new Promise((resolve) => {
        const t0 = performance.now();
        (function tick() {
          const w = window.__niti.world;
          for (const a of sol) if (w.t >= a[0] && !window.__cutDone.has(a[0])) { window.__cutDone.add(a[0]); for (const x of a[1]) w.cutAction(x); }
          if (w.t >= at || window.__niti.state !== 'play' || performance.now() - t0 > 20000) { resolve(window.__niti.state); return; }
          requestAnimationFrame(tick);
        })();
      }), [sol, at]);
      shots.push({ label: id + ' t=' + at.toFixed(2) + ' ' + st, src: 'data:image/png;base64,' + (await page.screenshot({ clip: { x: 0, y: 40, width: 390, height: 700 } })).toString('base64') });
    }
  }
  const W = +(process.env.W || 195); const sheet = await browser.newPage({ viewport: { width: +(process.env.SW || 1200), height: 400 } });
  await sheet.setContent('<body style="margin:0;background:#222;display:flex;flex-wrap:wrap;gap:3px;font:11px monospace;color:#ccc">' + shots.map((s) => `<div style="width:${W}px"><img src="${s.src}" style="width:${W}px;display:block">${s.label}</div>`).join('') + '</body>');
  await sheet.waitForTimeout(300);
  await sheet.screenshot({ path: process.argv[3], fullPage: true });
  await browser.close();
  console.log('shots', shots.length, 'errors', JSON.stringify(errs));
})();
