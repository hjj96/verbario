// cardshot.js — a test card of canvas operations drawn by a browser's own canvas (Chromium): the reference for the
// native canvas (nitishot card draws the same list with NitiDraw). Writes the canvas pixels as PNG.
// usage: node native/tools/cardshot.js OPS.json OUT.png [W H DPR]
const { chromium } = require('playwright');
const fs = require('fs');
(async () => {
  const [opsFile, out] = process.argv.slice(2, 4);
  const W = +(process.argv[4] || 400), H = +(process.argv[5] || 300), DPR = +(process.argv[6] || 2);
  const ops = JSON.parse(fs.readFileSync(opsFile, 'utf8'));
  const browser = await chromium.launch();
  const page = await browser.newPage();
  await page.setContent('<canvas id="c" width="' + Math.round(W * DPR) + '" height="' + Math.round(H * DPR) + '"></canvas>');
  const data = await page.evaluate((ops) => {
    const objs = {};
    function run(ctx, ops) {
      for (const op of ops) {
        const k = op[0], a = op.slice(1);
        const val = (v) => (typeof v === 'string' && v[0] === '@' ? objs[v.slice(1)] : v);
        switch (k) {
          case 'fillStyle': case 'strokeStyle': ctx[k] = val(a[0]); break;
          case 'lineWidth': case 'lineCap': case 'lineJoin': case 'miterLimit': case 'globalAlpha':
          case 'globalCompositeOperation': case 'lineDashOffset': ctx[k] = a[0]; break;
          case 'setLineDash': ctx.setLineDash(a[0]); break;
          case 'linearGradient': { const g = ctx.createLinearGradient(a[1], a[2], a[3], a[4]); for (const s of a[5]) g.addColorStop(s[0], s[1]); objs[a[0]] = g; break; }
          case 'radialGradient': { const g = ctx.createRadialGradient(a[1], a[2], a[3], a[4], a[5], a[6]); for (const s of a[7]) g.addColorStop(s[0], s[1]); objs[a[0]] = g; break; }
          case 'offscreen': { const o = document.createElement('canvas'); o.width = a[1]; o.height = a[2]; run(o.getContext('2d'), a[3]); objs[a[0]] = o; break; }
          case 'drawImage': ctx.drawImage(objs[a[0]], ...a.slice(1)); break;
          case 'fill': case 'clip': if (a.length) ctx[k](a[0]); else ctx[k](); break;
          default: ctx[k](...a);
        }
      }
    }
    const c = document.getElementById('c');
    run(c.getContext('2d'), ops);
    return c.toDataURL('image/png');
  }, ops);
  fs.writeFileSync(out, Buffer.from(data.split(',')[1], 'base64'));
  await browser.close();
})();
