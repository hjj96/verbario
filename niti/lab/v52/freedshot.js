// a picture of the field of the freed (in the programme), with the levels given as passed and seen before (so all of
// them are out on the field already, none still coming out of the door)
// usage: node lab/v52/freedshot.js out.png [count of first levels passed] [more ids, comma separated]
const { chromium } = require('playwright');
const fs = require('fs'), path = require('path');
(async () => {
  const root = path.join(__dirname, '../..');
  const body = fs.readFileSync(path.join(root, 'dist/niti.html'), 'utf8');
  const file = path.join(__dirname, 'wrapped-freed.html');
  fs.writeFileSync(file, '<!doctype html><html><head><meta charset="utf-8"><meta name="viewport" content="width=device-width, initial-scale=1, viewport-fit=cover"></head><body>' + body + '</body></html>');
  const L = require(path.join(root, 'src/levels.js'));
  const n = +(process.argv[3] || 30), more = (process.argv[4] || '').split(',').filter(Boolean);
  const best = {};
  L.slice(0, n).forEach((lv) => { best[lv.id] = 3; });
  for (const id of more) best[id] = 3;
  const browser = await chromium.launch();
  const page = await browser.newPage({ viewport: { width: 390, height: 844 }, deviceScaleFactor: 2 });
  const errs = [];
  page.on('pageerror', (e) => errs.push(e.message));
  await page.addInitScript((best) => { localStorage.setItem('niti.best', JSON.stringify(best)); localStorage.setItem('niti.seen', JSON.stringify(best)); window.__nitiNoIntro = true; }, best);
  await page.goto('file://' + file);
  await page.waitForTimeout(800);
  await page.evaluate(() => document.getElementById('btn-menu').click());
  await page.waitForTimeout(2500);
  const el = await page.$('#freed');
  await el.screenshot({ path: process.argv[2] });
  await browser.close();
  console.log('errors', JSON.stringify(errs));
})();
