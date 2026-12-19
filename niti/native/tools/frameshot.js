// frameshot.js — frames of the web build's stage that can be drawn again to the last pixel: the page's clock, its
// frames and its dice belong to this tool, so the native stage (`nitishot frames`) can play the same plan and draw the
// same frames for comparison.
//
// usage: node native/tools/frameshot.js PLAN.json OUTDIR
//
// PLAN (JSON): {
//   "level": 0,                      the level's index
//   "w": 390, "h": 844, "dpr": 2,    the window in CSS pixels and its device pixel ratio
//   "seed": 1,                       Math.random is mulberry32 from this seed (the same numbers as Dice in Trace.swift)
//   "frames": 120,                   how many frames are played, 1/60 s apart
//   "shots": [0, 60, 119],           after which frames the stage is taken (OUTDIR/NNNN.png)
//   "acts": { "40": [["down", x, y], ["move", x, y], ["up", x, y], ["key", "1"], ["button", "btn-hint"]] },
//                                    input before a frame: pointer events at points of the world (made screen points
//                                    as the page itself would: x * sc + ox), keys by name, a click on a button of the
//                                    page by its id (btn-hint, btn-again, btn-restart, btn-next; hidden or not)
//   "only": ["drawBar", ...]         optional: of the drawing functions render() calls, only these draw
//   "resultHeight": 212              optional, for nitishot: the height of the result's words (CSS px) that its host
//                                    would tell the native stage; without it nitishot takes it from WEBDIR/shots.json
//   "lessons": true                  optional: once the level is open, the ghost finger of its lesson shows (the
//                                    intro and the curtain call stay off: they begin at the opening, before this)
// }
//
// What is fixed: no intro, no curtain call, no lessons (__nitiNoIntro), the backdrop in 2D (__nitiNoGL; it is on its own
// canvas under the stage and is not taken), no sound (no AudioContext, so it draws no dice), empty storage but the
// level to open. Frame k comes at T0 + k · 1000/60 ms; the first frame sets the page's clock going.
const { chromium } = require('playwright');
const fs = require('fs'), path = require('path');

const T0 = 1000, FRAME = 1000 / 60;
// the drawing functions render() calls (the ones "only" can keep or leave out)
const DRAWS = ['drawBar', 'drawPullHand', 'drawMoverTracks', 'drawDoor', 'drawPlatforms', 'drawRigs', 'drawRewindScene',
  'drawWater', 'drawWings', 'drawGhost', 'drawSparks', 'drawHooks', 'drawPlanks', 'drawFans', 'drawChains', 'drawStrings',
  'drawSnipsFront', 'drawHandsFront', 'drawHarps', 'drawHandles', 'drawCannons', 'drawHoops', 'drawWeights', 'drawPuppet',
  'drawPalms', 'drawReach', 'drawMotes', 'drawTutorial', 'drawLesson', 'eraseFoot', 'drawDark', 'drawFx', 'drawTrails',
  'drawFlies', 'drawLightsUp', 'drawDrape', 'drawAct', 'drawCurtain'];

function page(root, only) {
  const t = fs.readFileSync(path.join(root, 'src/template.html'), 'utf8');
  const inl = (f) => fs.readFileSync(path.join(root, 'src', f), 'utf8').replace(/<\/script/gi, '<\\/script');
  let ui = inl('ui.js');
  if (only) {
    for (const name of DRAWS) {
      if (only.includes(name)) continue;
      // each is declared once (until v54 the programme's drawDoor shadowed the stage's, and the stage had no door)
      const re = new RegExp('function ' + name + '\\(([^)]*)\\) \\{');
      if (!re.test(ui)) throw new Error('no function ' + name + ' in ui.js');
      ui = ui.replace(re, (m) => m + ' return;');
    }
  }
  const body = t.replace('/*CORE*/', () => inl('core.js')).replace('/*LEVELS*/', () => inl('levels.js')).replace('/*UI*/', () => ui);
  return '<!doctype html><html><head><meta charset="utf-8"><meta name="viewport" content="width=device-width, initial-scale=1, viewport-fit=cover"></head><body>' + body + '</body></html>';
}

async function shoot(plan, out) {
  const root = path.join(__dirname, '../..');
  fs.mkdirSync(out, { recursive: true });
  const file = path.join(out, 'page.html');
  fs.writeFileSync(file, page(root, plan.only || null));
  const browser = await chromium.launch();
  const errs = [];
  try {
    const pg = await browser.newPage({ viewport: { width: plan.w || 390, height: plan.h || 844 }, deviceScaleFactor: plan.dpr || 2 });
    pg.on('pageerror', (e) => errs.push(e.message));
    await pg.addInitScript((cfg) => {
      window.__nitiNoIntro = true; window.__nitiNoGL = true;
      // no sound: Sound.init finds no AudioContext and every sound returns before it draws a die
      window.AudioContext = undefined; window.webkitAudioContext = undefined;
      let a = cfg.seed >>> 0;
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
      localStorage.setItem('niti.last', JSON.stringify(cfg.level));
    }, { seed: plan.seed == null ? 1 : plan.seed, level: plan.level || 0 });
    await pg.goto('file://' + file);
    await pg.waitForFunction(() => window.__niti && window.__niti.world);
    if (plan.lessons) await pg.evaluate(() => { window.__nitiNoIntro = false; });
    const meta = await pg.evaluate(() => ({ hidden: document.hidden, w: document.getElementById('stage').width, h: document.getElementById('stage').height }));
    if (meta.hidden) throw new Error('the page is hidden: it would not step');
    const shots = new Set(plan.shots || []), acts = plan.acts || {}, log = [];
    for (let k = 0; k < (plan.frames || 1); k++) {
      for (const a of acts[k] || []) {
        await pg.evaluate((a) => {
          const cv = document.getElementById('stage');
          if (a[0] === 'key') { window.dispatchEvent(new KeyboardEvent('keydown', { key: a[1], bubbles: true })); return; }
          if (a[0] === 'button') { document.getElementById(a[1]).click(); return; }
          const p = window.__niti.toScreen(a[1], a[2]);
          const type = { down: 'pointerdown', move: 'pointermove', up: 'pointerup' }[a[0]];
          cv.dispatchEvent(new PointerEvent(type, { clientX: p.x, clientY: p.y, pointerId: a[3] || 1, bubbles: true, cancelable: true, isPrimary: true }));
        }, a);
      }
      const n = await pg.evaluate((ms) => window.__frame(ms), T0 + k * FRAME);
      if (n !== 1) throw new Error('frame ' + k + ': ' + n + ' callbacks waiting, not one');
      if (shots.has(k)) {
        const url = await pg.evaluate(() => document.getElementById('stage').toDataURL('image/png'));
        fs.writeFileSync(path.join(out, String(k).padStart(4, '0') + '.png'), Buffer.from(url.split(',')[1], 'base64'));
        log.push(await pg.evaluate((k) => {
          // res: the height of the result's words when they are up (CSS px); the native stage is told it by its host
          const el = document.getElementById('result');
          return { frame: k, state: window.__niti.state, t: window.__niti.world.t, n: window.__niti.world.n, cam: window.__niti.cam, res: el.hidden ? 0 : el.offsetHeight };
        }, k));
      }
    }
    fs.writeFileSync(path.join(out, 'shots.json'), JSON.stringify({ stage: [meta.w, meta.h], shots: log }, null, 1));
    return { meta, log };
  } finally {
    await browser.close();
    if (errs.length) console.error('page errors:\n  ' + errs.join('\n  '));
  }
}

if (require.main === module) {
  const [planFile, out] = process.argv.slice(2);
  if (!planFile || !out) { console.error('usage: node native/tools/frameshot.js PLAN.json OUTDIR'); process.exit(2); }
  shoot(JSON.parse(fs.readFileSync(planFile, 'utf8')), path.resolve(out)).then((r) => {
    console.log('stage ' + r.meta.w + 'x' + r.meta.h + ', ' + r.log.length + ' shots: ' + r.log.map((s) => s.frame + ' ' + s.state + ' t=' + s.t.toFixed(3)).join(', '));
  }).catch((e) => { console.error(e.stack || String(e)); process.exit(1); });
}
module.exports = { shoot, DRAWS };
