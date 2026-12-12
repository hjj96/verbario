const { chromium } = require('playwright');
const fs = require('fs'), path = require('path');
(async () => {
  const body = fs.readFileSync(process.env.HTML || path.join(__dirname, '../dist/niti.html'), 'utf8');
  const file = path.join(__dirname, 'wrapped.html');
  fs.writeFileSync(file, '<!doctype html><html><head><meta charset="utf-8"><meta name="viewport" content="width=device-width, initial-scale=1, viewport-fit=cover"></head><body>' + body + '</body></html>');
  const out = process.argv[2];
  const browser = await chromium.launch();
  const page = await browser.newPage({ viewport: { width: 390, height: 844 }, deviceScaleFactor: 1 });
  const errs = [];
  page.on('pageerror', (e) => errs.push(e.message));
  page.on('console', (m) => { if (m.type() === 'error') errs.push(m.text()); });
  await page.goto('file://' + file);
  await page.evaluate((ov) => { window.__nitiNoIntro = true; window.__nitiOverview = ov; }, !!process.env.OVERVIEW);
  await page.waitForTimeout(800);
  await page.screenshot({ path: out + '-title.png' });
  const n = await page.evaluate(() => window.NitiLevels.length);
  const results = [];
  const only = process.env.ONLY ? process.env.ONLY.split(',') : null;
  for (let i = 0; i < n; i++) {
    if (only && !(await page.evaluate((i) => window.NitiLevels[i].id, i) && only.includes(await page.evaluate((i) => window.NitiLevels[i].id, i)))) continue;
    const r = await page.evaluate((i) => new Promise((resolve) => {
      window.__niti.load(i);
      const lv = window.NitiLevels[i];
      const acts = lv.solution.map((a) => ({ t: a[0], ids: a[1], done: false }));
      const t0 = performance.now();
      (function tick() {
        const w = window.__niti.world;
        for (const a of acts) if (!a.done && w.t >= a.t) {
          a.done = true;
          for (const id of a.ids) w.cutAction(id);
        }
        const st = window.__niti.state, res = !document.getElementById('result').hidden;
        if ((st === 'won' && res) || st === 'lost' || performance.now() - t0 > 25000) {
          resolve({ i, name: lv.name, state: st, sparks: w.sparks.filter((s) => s.taken).length, t: +w.t.toFixed(2) });
        } else requestAnimationFrame(tick);
      })();
    }), i);
    results.push(r);
    if (i === 7 || i === 10) await page.screenshot({ path: out + '-won-' + (i + 1) + '.png' });
  }
  console.log(results.map((r) => `${String(r.i + 1).padStart(2)} ${r.name.padEnd(9)} ${r.state} sparks=${r.sparks} t=${r.t}`).join('\n'));
  console.log('errors:', errs);
  await browser.close();
})();
