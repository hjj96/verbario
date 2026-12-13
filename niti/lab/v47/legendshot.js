// the legend of the programme: a picture of its tiles (the last n of them)
const { chromium } = require('playwright');
const fs = require('fs'), path = require('path');
(async () => {
  const root = path.join(__dirname, '../..');
  const body = fs.readFileSync(path.join(root, 'dist/niti.html'), 'utf8');
  const file = path.join(__dirname, 'wrapped.html');
  fs.writeFileSync(file, '<!doctype html><html><head><meta charset="utf-8"><meta name="viewport" content="width=device-width, initial-scale=1, viewport-fit=cover"></head><body>' + body + '</body></html>');
  const browser = await chromium.launch();
  const page = await browser.newPage({ viewport: { width: 390, height: 844 }, deviceScaleFactor: 2 });
  const errs = [];
  page.on('pageerror', (e) => errs.push(e.message));
  await page.goto('file://' + file);
  await page.evaluate(() => { window.__nitiNoIntro = true; });
  await page.waitForTimeout(500);
  await page.keyboard.press('Escape');
  await page.waitForTimeout(600);
  // the cast and the props are a page of the programme of their own
  await page.click('#btn-props');
  await page.waitForTimeout(400);
  const n = +(process.argv[3] || 8);
  const figs = await page.$$('#legend-grid figure');
  const last = figs.slice(-n);
  await last[0].scrollIntoViewIfNeeded();
  await page.waitForTimeout(300);
  const boxes = [];
  for (const f of last) boxes.push(await f.boundingBox());
  const x0 = Math.min(...boxes.map((b) => b.x)), y0 = Math.min(...boxes.map((b) => b.y)), x1 = Math.max(...boxes.map((b) => b.x + b.width)), y1 = Math.max(...boxes.map((b) => b.y + b.height));
  await page.evaluate((y) => window.scrollBy(0, 0), 0);
  await page.screenshot({ path: process.argv[2], clip: { x: x0 - 4, y: y0 - 4, width: x1 - x0 + 8, height: Math.min(y1 - y0 + 8, 840) } });
  console.log('figures', figs.length, 'errors', JSON.stringify(errs));
  await browser.close();
})();
