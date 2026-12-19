// programmeshot.js — the pictures of the web's programme, for the native one to be held to: the ten doors of the acts
// at three moments of their showing, and the tiles of the cast and the props. Each set is one PNG, its pictures side by
// side as the canvases have them (a door: its width in the page × 96 points; a tile: 84 points square; two pixels a
// point), with a JSON of how they were taken.
// usage: node native/tools/programmeshot.js PLAN.json OUTDIR
//   PLAN: { "best": {id: sparks}, "seen": {id: true}, "last": 0, "mid": 34, "end": 120 }
//         (or a programme.json this wrote: the tests' own is native/Niti/Tests/NitiStageTests/Resources/programme.json)
//   OUTDIR/doors-start.png  the doors as the programme opens: those with news as they were when last looked at
//   OUTDIR/doors-mid.png    after `mid` frames of 50 ms (each door with news plays at once, a door later than the one
//                           before it: there is no IntersectionObserver)
//   OUTDIR/doors-end.png    after `end` frames: all shown
//   OUTDIR/legend.png       the tiles, seven to a row (the motion reduced: the sandbag and the wings stand still)
//   OUTDIR/programme.json   the plan, the doors' width, the stage's scale (the legend's puppets are drawn plainer below
//                           a scale), the doors' count lines at each moment
const { chromium } = require('playwright');
const fs = require('fs');
const path = require('path');

function page(root) {
  const t = fs.readFileSync(path.join(root, 'src', 'template.html'), 'utf8');
  const inl = (f) => fs.readFileSync(path.join(root, 'src', f), 'utf8').replace(/<\/script/gi, '<\\/script');
  const body = t.replace('/*CORE*/', () => inl('core.js')).replace('/*LEVELS*/', () => inl('levels.js')).replace('/*UI*/', () => inl('ui.js'));
  return '<!doctype html><html><head><meta charset="utf-8"><meta name="viewport" content="width=device-width, initial-scale=1, viewport-fit=cover"></head><body>' + body + '</body></html>';
}

async function open(browser, file, plan, reduce) {
  const ctx = await browser.newContext({ viewport: { width: 390, height: 844 }, deviceScaleFactor: 2, reducedMotion: reduce ? 'reduce' : 'no-preference' });
  const pg = await ctx.newPage();
  const errs = [];
  pg.on('pageerror', (e) => errs.push(e.message));
  await pg.addInitScript((cfg) => {
    window.__nitiNoIntro = true;
    window.__nitiNoGL = true;
    window.AudioContext = undefined; window.webkitAudioContext = undefined;
    delete window.IntersectionObserver;
    let a = 1;
    Math.random = () => {
      a = (a + 0x6d2b79f5) >>> 0;
      let t = a;
      t = Math.imul(t ^ (t >>> 15), t | 1) >>> 0;
      t = (t ^ ((t + Math.imul(t ^ (t >>> 7), t | 61)) >>> 0)) >>> 0;
      return ((t ^ (t >>> 14)) >>> 0) / 4294967296;
    };
    const q = [];
    window.requestAnimationFrame = (f) => { q.push(f); return q.length; };
    window.cancelAnimationFrame = () => {};
    window.__frame = (ms) => { const fs = q.splice(0); for (const f of fs) f(ms); return fs.length; };
    localStorage.clear();
    localStorage.setItem('niti.last', JSON.stringify(cfg.last || 0));
    localStorage.setItem('niti.best', JSON.stringify(cfg.best || {}));
    localStorage.setItem('niti.seen', JSON.stringify(cfg.seen || {}));
  }, plan);
  await pg.goto('file://' + file);
  await pg.waitForFunction(() => window.__niti && window.__niti.world);
  return { ctx, pg, errs };
}

// the canvases matching `sel`, side by side, `cols` to a row, as one PNG (and the count lines of the doors)
async function sheet(pg, sel, cols, out) {
  const r = await pg.evaluate(([sel, cols]) => {
    const cvs = [...document.querySelectorAll(sel)];
    const w = cvs[0].width, h = cvs[0].height, rows = Math.ceil(cvs.length / cols);
    const s = document.createElement('canvas');
    s.width = w * cols; s.height = h * rows;
    const g = s.getContext('2d');
    g.fillStyle = '#000'; g.fillRect(0, 0, s.width, s.height);
    cvs.forEach((c, i) => g.drawImage(c, (i % cols) * w, Math.floor(i / cols) * h));
    return { png: s.toDataURL('image/png'), w, h, n: cvs.length, css: cvs[0].getBoundingClientRect().width,
      counts: [...document.querySelectorAll('.door .pc')].map((e) => e.textContent) };
  }, [sel, cols]);
  fs.writeFileSync(out, Buffer.from(r.png.split(',')[1], 'base64'));
  delete r.png;
  return r;
}

(async () => {
  const [planFile, out] = process.argv.slice(2, 4);
  // the plan itself, or a programme.json taken before (its plan is taken again)
  const raw = JSON.parse(fs.readFileSync(planFile, 'utf8'));
  const plan = raw.plan || raw;
  const root = path.join(__dirname, '../..');
  fs.mkdirSync(out, { recursive: true });
  const file = path.join(out, 'page.html');
  fs.writeFileSync(file, page(root));
  const browser = await chromium.launch();
  const meta = { plan };
  try {
    // the doors: as the programme opens, partway through their showing, at its end
    {
      const { ctx, pg, errs } = await open(browser, file, plan, false);
      meta.sc = await pg.evaluate(() => window.__niti.toScreen(1, 0).x - window.__niti.toScreen(0, 0).x);
      await pg.evaluate(() => document.getElementById('btn-menu').click());
      const s0 = await sheet(pg, '.door canvas', 2, path.join(out, 'doors-start.png'));
      let ms = 1000;
      for (let k = 0; k < plan.mid; k++) await pg.evaluate((ms) => window.__frame(ms), (ms += 50));
      const s1 = await sheet(pg, '.door canvas', 2, path.join(out, 'doors-mid.png'));
      for (let k = plan.mid; k < plan.end; k++) await pg.evaluate((ms) => window.__frame(ms), (ms += 50));
      const s2 = await sheet(pg, '.door canvas', 2, path.join(out, 'doors-end.png'));
      meta.doors = { w: s0.css, px: [s0.w, s0.h], counts: { start: s0.counts, mid: s1.counts, end: s2.counts } };
      if (errs.length) throw new Error(errs.join('\n'));
      await ctx.close();
    }
    // the cast and the props
    {
      const { ctx, pg, errs } = await open(browser, file, plan, true);
      await pg.evaluate(() => { document.getElementById('btn-menu').click(); document.getElementById('btn-props').click(); });
      const s = await sheet(pg, '#legend-grid canvas', 7, path.join(out, 'legend.png'));
      meta.legend = { n: s.n, px: [s.w, s.h], names: await pg.evaluate(() => [...document.querySelectorAll('#legend-grid figcaption')].map((e) => e.firstChild.textContent + ' / ' + e.querySelector('span').textContent)) };
      if (errs.length) throw new Error(errs.join('\n'));
      await ctx.close();
    }
  } finally {
    await browser.close();
  }
  fs.unlinkSync(file);
  fs.writeFileSync(path.join(out, 'programme.json'), JSON.stringify(meta, null, 1) + '\n');
  console.log(JSON.stringify({ sc: meta.sc, doors: meta.doors, legend: meta.legend.n }));
})();
