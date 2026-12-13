// the programme as ten doors: pictures of its pages and a check of how it is used
// usage: node lab/v53/doorshot.js <out dir> [dpr]
// env: N — how many first levels are passed (48); FRESH — how many of the last of them are news to the programme (3)
const { chromium } = require('playwright');
const fs = require('fs'), path = require('path');
(async () => {
  const root = path.join(__dirname, '../..'), out = path.resolve(process.argv[2] || '.'), dpr = +(process.argv[3] || 2);
  fs.mkdirSync(out, { recursive: true });
  const body = fs.readFileSync(path.join(root, 'dist/niti.html'), 'utf8');
  const file = path.join(__dirname, 'wrapped-doors.html');
  fs.writeFileSync(file, '<!doctype html><html><head><meta charset="utf-8"><meta name="viewport" content="width=device-width, initial-scale=1, viewport-fit=cover"></head><body>' + body + '</body></html>');
  const L = require(path.join(root, 'src/levels.js'));
  const n = +(process.env.N || 48), fresh = +(process.env.FRESH || 3);
  const best = {};
  L.slice(0, n).forEach((lv, i) => { best[lv.id] = i % 4 === 1 ? 2 : 3; });
  const seen = Object.assign({}, best);
  L.slice(Math.max(0, n - fresh), n).forEach((lv) => { delete seen[lv.id]; });
  const browser = await chromium.launch();
  const errs = [], notes = [];
  const say = (k, v) => { notes.push(k + ': ' + v); };
  const open = async (w, h, given) => {
    const page = await browser.newPage({ viewport: { width: w, height: h }, deviceScaleFactor: dpr });
    const g = given || { best, seen };
    page.on('pageerror', (e) => errs.push(e.message));
    await page.addInitScript(([best, seen, n]) => {
      window.__nitiNoIntro = true;
      // the progress is given once, at the first load of the page (a fresh browser context each time)
      if (localStorage.getItem('test.set')) return;
      localStorage.setItem('test.set', '1');
      localStorage.setItem('niti.best', JSON.stringify(best)); localStorage.setItem('niti.seen', JSON.stringify(seen));
      localStorage.setItem('niti.last', JSON.stringify(Math.min(n, 119))); window.__nitiNoIntro = true;
    }, [g.best, g.seen, n]);
    await page.goto('file://' + file);
    await page.waitForTimeout(1200);
    return page;
  };
  // 1. the news: the light rising in a door and the thread of a finished act snipped
  let page = await open(390, 844);
  await page.click('#btn-menu');
  const cell = await page.$$('.door');
  const ci = L[n - 1].ch - 1;
  const box = await cell[ci].boundingBox();
  for (const [k, ms] of [[0, 150], [1, 450], [2, 500], [3, 450], [4, 250], [5, 900]]) {
    await page.waitForTimeout(ms);
    await page.screenshot({ path: path.join(out, 'news-' + k + '.png'), clip: { x: box.x - 6, y: box.y - 4, width: box.width + 12, height: box.height + 8 } });
  }
  say('door count after the news', await page.evaluate((ci) => document.querySelectorAll('.door .pc')[ci].textContent, ci));
  say('free sum', await page.evaluate(() => document.getElementById('free-sum').textContent));
  await page.evaluate(() => { document.getElementById('menu').scrollTop = 0; });
  await page.waitForTimeout(300);
  await page.screenshot({ path: path.join(out, 'doors.png') });
  // 2. an act as a page of its own, with its notes, and the acts on either side
  await page.click('.door >> nth=' + ci);
  await page.waitForTimeout(500);
  await page.screenshot({ path: path.join(out, 'act.png') });
  say('act page', await page.evaluate(() => [document.getElementById('act-page-num').textContent, document.getElementById('act-title').textContent, document.getElementById('act-page-count').textContent, document.querySelectorAll('#act-levels .lvl').length + ' levels', document.activeElement.id].join(' | ')));
  await page.keyboard.press('ArrowRight');
  await page.waitForTimeout(400);
  say('arrow right', await page.evaluate(() => document.getElementById('act-title').textContent));
  // a swipe of a finger to the right turns back; the tap that ends it opens no level
  const sw = await page.evaluate(() => {
    const t = document.querySelector('#act-levels .lvl'), r = t.getBoundingClientRect(), y = r.top + r.height / 2;
    const P = (type, x) => t.dispatchEvent(new PointerEvent(type, { pointerType: 'touch', pointerId: 7, clientX: x, clientY: y, bubbles: true }));
    P('pointerdown', 80); P('pointerup', 300);
    // the tap that ends the swipe: on the row it began on (gone with the old page) and on what is under the finger now
    t.click();
    const under = document.elementFromPoint(300, y);
    if (under) under.click();
    // and on a row of the new page
    document.querySelector('#act-levels .lvl').click();
    return document.getElementById('act-title').textContent + ' | menu open: ' + !document.getElementById('menu').hidden + ' | under the finger: ' + (under ? under.className || under.tagName : 'nothing');
  });
  say('swipe right', sw);
  await page.waitForTimeout(700);
  await page.click('#btn-notes');
  await page.waitForTimeout(300);
  await page.screenshot({ path: path.join(out, 'act-notes.png') });
  await page.evaluate(() => document.getElementById('btn-notes').click());
  // 3. back to the doors with Esc: the door it came from has the focus
  await page.keyboard.press('Escape');
  await page.waitForTimeout(400);
  say('esc from the act', await page.evaluate(() => document.getElementById('menu').dataset.page + ' | focus on: ' + (document.activeElement.getAttribute('aria-label') || document.activeElement.id)));
  // 4. the cast and the props
  await page.click('#btn-props');
  await page.waitForTimeout(500);
  await page.screenshot({ path: path.join(out, 'props.png') });
  say('props figures', await page.evaluate(() => document.querySelectorAll('#legend-grid figure').length));
  await page.evaluate(() => document.getElementById('btn-back').click());
  await page.waitForTimeout(300);
  await page.keyboard.press('Escape');
  await page.waitForTimeout(300);
  say('esc from the doors closes', await page.evaluate(() => document.getElementById('menu').hidden));
  const seenNow = await page.evaluate(() => JSON.parse(localStorage.getItem('niti.seen') || '{}'));
  say('news now seen', L.slice(Math.max(0, n - fresh), n).every((lv) => seenNow[lv.id]));
  // opened again: no news, nothing moves
  await page.evaluate(() => document.getElementById('btn-menu').click());
  await page.waitForTimeout(200);
  say('second opening, doors waiting', await page.evaluate(() => [...document.querySelectorAll('.door .pc')].map((e) => e.textContent).join(', ')));
  await page.close();
  // 5. the whole first page, and the whole of an act's page
  page = await open(390, 844);
  await page.click('#btn-menu');
  await page.waitForTimeout(2600);
  let H = await page.evaluate(() => document.querySelector('.menu-in').scrollHeight + 60);
  await page.setViewportSize({ width: 390, height: H });
  await page.waitForTimeout(500);
  await page.screenshot({ path: path.join(out, 'doors-full.png') });
  say('doors page height', H - 60);
  await page.evaluate((ci) => document.querySelectorAll('.door')[ci].click(), ci);
  await page.waitForTimeout(300);
  H = await page.evaluate(() => document.querySelector('.menu-in').scrollHeight + 60);
  await page.setViewportSize({ width: 390, height: H });
  await page.waitForTimeout(500);
  await page.screenshot({ path: path.join(out, 'act-full.png') });
  say('act page height', H - 60);
  await page.close();
  // 6. the result card when a win finishes an act: the rest of the next act is given as passed (when the page opens:
  // a write to the storage just before a reload can be lost)
  const last = L.findIndex((lv, i) => i >= n && L[i + 1] && L[i + 1].ch !== lv.ch);
  if (last >= 0) {
    const b6 = Object.assign({}, best);
    L.forEach((lv, i) => { if (lv.ch === L[last].ch && i !== last) b6[lv.id] = 3; });
    page = await open(390, 844, { best: b6, seen: Object.assign({}, b6) });
    const r = await page.evaluate((i) => new Promise((resolve) => {
      window.__niti.load(i);
      const lv = window.NitiLevels[i];
      const acts = lv.solution.map((a) => ({ t: a[0], ids: a[1], done: false }));
      const t0 = performance.now();
      (function tick() {
        const w = window.__niti.world;
        if (window.__niti.state === 'intro') window.__niti.skipIntro();
        for (const a of acts) if (!a.done && w.t >= a.t) { a.done = true; for (const id of a.ids) w.cutAction(id); }
        const el = document.getElementById('result');
        if (!el.hidden) resolve(document.getElementById('res-freed').textContent);
        else if (performance.now() - t0 > 25000) resolve('timeout ' + window.__niti.state);
        else requestAnimationFrame(tick);
      })();
    }), last);
    say('result line, level ' + (last + 1), r);
    await page.waitForTimeout(400);
    await page.screenshot({ path: path.join(out, 'result.png') });
  }
  await page.close();
  await browser.close();
  console.log(notes.join('\n'));
  console.log('errors', JSON.stringify(errs));
})();
