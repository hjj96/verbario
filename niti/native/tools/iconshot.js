// iconshot.js — the app's icon, drawn by the game itself: the puppet of the first level hanging by one hand from her
// red thread, in the follow-spot on the velvet. Her pose comes from the engine (the level run for a set number of steps
// from its start, so the picture is the same every time); the cloth is the stage's own shader (BACK_FS), the puppet and
// her shadow the stage's own painters (drawBody, shadowBody). Only the framing is the icon's: the view is close on her,
// and the spot's pool is drawn smaller than on the stage, so that it sits whole inside the square.
// usage: node native/tools/iconshot.js OUT.png [--step N] [--size PX] [--sheet SHEET.png] [--poses DIR] [--look JSON]
//   OUT.png        the icon: SIZE square (1024 by default), opaque RGB (the App Store refuses an alpha channel)
//   --step N       the engine step (1/120 s each) whose pose is drawn
//   --sheet F      also a sheet of the icon at the sizes iOS shows it, under its rounded mask, on a dark and a light ground
//   --poses DIR    instead: the icon at a run of steps, to choose a pose from
//   --look JSON    the framing changed (LOOK below)
const { chromium } = require('playwright');
const fs = require('fs');
const path = require('path');
const zlib = require('zlib');

const ROOT = path.join(__dirname, '..', '..');
const args = process.argv.slice(2);
const opt = (k, d) => { const i = args.indexOf(k); return i >= 0 ? args[i + 1] : d; };
const OUT = args[0] && !args[0].startsWith('--') ? args[0] : null;
const STEP = +opt('--step', 300), SIZE = +opt('--size', 1024), SHEET = opt('--sheet', null), POSES = opt('--poses', null);

function page() {
  const t = fs.readFileSync(path.join(ROOT, 'src', 'template.html'), 'utf8');
  const inl = (f) => fs.readFileSync(path.join(ROOT, 'src', f), 'utf8').replace(/<\/script/gi, '<\\/script');
  // the painters the icon needs, handed out where the page hands out its other hooks
  const ui = inl('ui.js');
  const hook = 'window.__niti = {';
  if (ui.split(hook).length !== 2) throw new Error('ui.js: the hook to hang the painters on is not there once');
  const kit = 'window.__nitiKit = { drawBody, shadowBody, BACK_FS, COL, moodOf, SPOT_SH, paint(g, fn) { const keep = ctx; ctx = g; try { fn(); } finally { ctx = keep; } } };\n  ' + hook;
  const body = t.replace('/*CORE*/', () => inl('core.js')).replace('/*LEVELS*/', () => inl('levels.js')).replace('/*UI*/', () => ui.replace(hook, kit));
  return '<!doctype html><html><head><meta charset="utf-8"><meta name="viewport" content="width=device-width, initial-scale=1"></head><body>' + body + '</body></html>';
}

// in the page: the pose at each of the steps asked for, from a world of the first level of its own
function poses(steps) {
  const C = window.NitiCore, w = new C.World(window.NitiLevels[0]), out = {}, want = new Set(steps), last = Math.max(...steps);
  for (let n = 1; n <= last; n++) {
    w.step();
    if (want.has(n)) out[n] = { X: Array.from(w.puppets[0].x), Y: Array.from(w.puppets[0].y), path: w.stringPath(w.strings[0], 16).map((q) => [q[0], q[1]]) };
  }
  return out;
}

// in the page: the icon for one pose, as RGBA pixels (base64)
function draw(a) {
  const K = window.__nitiKit, N = a.size, pose = a.pose, X = Float64Array.from(pose.X), Y = Float64Array.from(pose.Y);
  // her extent, hand to feet
  let x0 = 1e9, x1 = -1e9, y0 = 1e9, y1 = -1e9;
  for (let i = 0; i < 13; i++) { x0 = Math.min(x0, X[i]); x1 = Math.max(x1, X[i]); y0 = Math.min(y0, Y[i]); y1 = Math.max(y1, Y[i]); }
  // the frame: she fills a.fill of the height (her parts reach a little past her joints), her middle at a.at of it
  const sc = (N * a.fill) / (y1 - y0 + 16), cx = (x0 + x1) / 2, cy = (y0 + y1) / 2;
  // across: her middle in the middle, or (tx) her thread where it is asked to be
  const ox = (a.tx != null ? N * a.tx - pose.path[pose.path.length - 1][0] * sc : N / 2 - cx * sc) + a.dx * N, oy = N * a.at - cy * sc;
  // the pool round her, whole inside the square
  const pr = (N * a.pool) / sc, px = (N / 2 - ox) / sc, py = (N * a.poolAt - oy) / sc;

  // the shadows on the cloth, in the small map the shader reads (red: the spot's)
  const LK = 0.5, lw = Math.ceil(N * LK), lh = lw;
  const sh = document.createElement('canvas'); sh.width = lw; sh.height = lh;
  const S = sh.getContext('2d');
  S.fillStyle = '#000'; S.fillRect(0, 0, lw, lh);
  S.globalCompositeOperation = 'lighter'; S.lineCap = 'round'; S.lineJoin = 'round';
  S.setTransform(sc * LK, 0, 0, sc * LK, (ox + K.SPOT_SH[0] * sc) * LK, (oy + K.SPOT_SH[1] * sc) * LK);
  S.strokeStyle = S.fillStyle = '#f00';
  K.shadowBody(S, X, Y, 1, 0, 0);

  // the cloth, by the stage's own shader
  const gcv = document.createElement('canvas'); gcv.width = N; gcv.height = N;
  const gl = gcv.getContext('webgl', { alpha: false, antialias: false, depth: false, stencil: false, preserveDrawingBuffer: true });
  const fw = gl.getExtension('OES_standard_derivatives');
  const mk = (type, src) => { const s = gl.createShader(type); gl.shaderSource(s, src); gl.compileShader(s); if (!gl.getShaderParameter(s, gl.COMPILE_STATUS)) throw new Error(gl.getShaderInfoLog(s)); return s; };
  const prog = gl.createProgram();
  gl.attachShader(prog, mk(gl.VERTEX_SHADER, 'attribute vec2 p; void main() { gl_Position = vec4(p, 0.0, 1.0); }'));
  gl.attachShader(prog, mk(gl.FRAGMENT_SHADER, (fw ? '#extension GL_OES_standard_derivatives : enable\n#define FW 1\n' : '') + K.BACK_FS));
  gl.linkProgram(prog); gl.useProgram(prog);
  gl.bindBuffer(gl.ARRAY_BUFFER, gl.createBuffer());
  gl.bufferData(gl.ARRAY_BUFFER, new Float32Array([-1, -1, 3, -1, -1, 3]), gl.STATIC_DRAW);
  const ap = gl.getAttribLocation(prog, 'p');
  gl.enableVertexAttribArray(ap); gl.vertexAttribPointer(ap, 2, gl.FLOAT, false, 0, 0);
  gl.bindTexture(gl.TEXTURE_2D, gl.createTexture());
  gl.texParameteri(gl.TEXTURE_2D, gl.TEXTURE_MIN_FILTER, gl.LINEAR); gl.texParameteri(gl.TEXTURE_2D, gl.TEXTURE_MAG_FILTER, gl.LINEAR);
  gl.texParameteri(gl.TEXTURE_2D, gl.TEXTURE_WRAP_S, gl.CLAMP_TO_EDGE); gl.texParameteri(gl.TEXTURE_2D, gl.TEXTURE_WRAP_T, gl.CLAMP_TO_EDGE);
  gl.texImage2D(gl.TEXTURE_2D, 0, gl.RGB, gl.RGB, gl.UNSIGNED_BYTE, sh);
  const U = (k) => gl.getUniformLocation(prog, k);
  gl.uniform1i(U('uSh'), 0);
  gl.viewport(0, 0, N, N);
  gl.uniform2f(U('uRes'), N, N); gl.uniform1f(U('uPx'), 1);
  gl.uniform2f(U('uO'), ox, oy); gl.uniform1f(U('uSc'), sc); gl.uniform2f(U('uCO'), ox + a.cloth * sc, oy);
  gl.uniform2f(U('uShK'), LK / lw, LK / lh); gl.uniform2f(U('uShT'), 1 / lw, 1 / lh);
  gl.uniform1f(U('uT'), a.t); gl.uniform1f(U('uBar'), a.bar); gl.uniform1f(U('uTopCss'), a.bar * sc + oy);
  gl.uniform4f(U('uView'), -ox / sc, -oy / sc, N / sc, N / sc);
  const m = K.moodOf();
  gl.uniform3f(U('uMood'), m[0] / 255, m[1] / 255, m[2] / 255); gl.uniform3f(U('uDoorCol'), 1, 0.975, 0.94);
  gl.uniform4fv(U('uSpot'), new Float32Array([px, py, pr, 1, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0])); gl.uniform1f(U('uNS'), 1);
  gl.uniform4fv(U('uDoor'), new Float32Array(16)); gl.uniform4fv(U('uDoorB'), new Float32Array(16)); gl.uniform1f(U('uND'), 0);
  gl.uniform4fv(U('uDark'), new Float32Array(12)); gl.uniform1f(U('uNK'), 0);
  gl.uniform4f(U('uK'), a.alb, 0, 0, 1);
  gl.drawArrays(gl.TRIANGLES, 0, 3);

  // the puppet and her thread over it, by the stage's own painters
  const out = document.createElement('canvas'); out.width = N; out.height = N;
  const g = out.getContext('2d');
  g.fillStyle = '#000'; g.fillRect(0, 0, N, N);
  g.drawImage(gcv, 0, 0);
  g.setTransform(sc, 0, 0, sc, ox, oy); g.lineCap = 'round'; g.lineJoin = 'round';
  // the thread runs on up out of the picture, as it does to the bar
  const P = pose.path, A = P[0], B = P[1], L = Math.hypot(B[0] - A[0], B[1] - A[1]) || 1, far = 4000;
  g.strokeStyle = K.COL.thread; g.lineWidth = a.thread;
  g.beginPath(); g.moveTo(A[0] - ((B[0] - A[0]) / L) * far, A[1] - ((B[1] - A[1]) / L) * far);
  for (const q of P) g.lineTo(q[0], q[1]);
  g.stroke();
  K.paint(g, () => K.drawBody(X, Y, 1, 1, false, null, false));
  g.setTransform(1, 0, 0, 1, 0, 0);
  const px8 = g.getImageData(0, 0, N, N).data;
  let s = '';
  for (let i = 0; i < px8.length; i += 0x8000) s += String.fromCharCode.apply(null, px8.subarray(i, i + 0x8000));
  return btoa(s);
}

// an opaque PNG (colour type 2) from RGBA pixels
function png(rgba, n) {
  const raw = Buffer.alloc((n * 3 + 1) * n);
  for (let y = 0; y < n; y++) {
    raw[y * (n * 3 + 1)] = 0;
    for (let x = 0; x < n; x++) {
      const i = (y * n + x) * 4, o = y * (n * 3 + 1) + 1 + x * 3;
      raw[o] = rgba[i]; raw[o + 1] = rgba[i + 1]; raw[o + 2] = rgba[i + 2];
    }
  }
  const crcT = new Int32Array(256).map((_, k) => { let c = k; for (let j = 0; j < 8; j++) c = c & 1 ? 0xedb88320 ^ (c >>> 1) : c >>> 1; return c; });
  const crc = (b) => { let c = -1; for (const v of b) c = crcT[(c ^ v) & 255] ^ (c >>> 8); return (c ^ -1) >>> 0; };
  const chunk = (type, data) => {
    const len = Buffer.alloc(4); len.writeUInt32BE(data.length);
    const td = Buffer.concat([Buffer.from(type, 'ascii'), data]), c = Buffer.alloc(4); c.writeUInt32BE(crc(td));
    return Buffer.concat([len, td, c]);
  };
  const ihdr = Buffer.alloc(13); ihdr.writeUInt32BE(n, 0); ihdr.writeUInt32BE(n, 4); ihdr[8] = 8; ihdr[9] = 2;
  return Buffer.concat([Buffer.from([137, 80, 78, 71, 13, 10, 26, 10]), chunk('IHDR', ihdr), chunk('IDAT', zlib.deflateSync(raw, { level: 9 })), chunk('IEND', Buffer.alloc(0))]);
}

// the framing: how much of the height she fills and where her middle is; where her thread is across (or, with no tx,
// her middle); the pool's radius and its centre (against the size); the width of her thread (world units: the stage draws it 1.5); the cloth's moment; the bar's height; how much
// light the cloth gives back (the stage's 0.3); how far the cloth is drawn aside (world units), to choose where its folds
// fall behind her. --look '{...}' changes any of them
const LOOK = Object.assign({ fill: 0.6, at: 0.57, dx: 0, tx: 0.5, pool: 0.38, poolAt: 0.555, thread: 3.2, t: 2, bar: 84, alb: 0.33, cloth: 14 }, JSON.parse(opt('--look', '{}')));

(async () => {
  const tmp = fs.mkdtempSync(path.join(process.env.TMPDIR || require('os').tmpdir(), 'iconshot-'));
  const file = path.join(tmp, 'page.html');
  fs.writeFileSync(file, page());
  const browser = await chromium.launch({ args: ['--use-gl=angle', '--use-angle=swiftshader', '--enable-unsafe-swiftshader'] });
  const pg = await browser.newPage({ viewport: { width: 400, height: 400 }, deviceScaleFactor: 1 });
  const errs = [];
  pg.on('pageerror', (e) => errs.push(e.message));
  await pg.addInitScript(() => { window.__nitiNoIntro = true; window.__nitiNoGL = true; window.AudioContext = undefined; window.webkitAudioContext = undefined; localStorage.clear(); });
  await pg.goto('file://' + file);
  await pg.waitForFunction(() => window.__nitiKit && window.NitiCore && window.NitiLevels);
  const steps = POSES ? [60, 90, 120, 150, 180, 210, 240, 300, 360, 480, 600, 900] : [STEP];
  const ps = await pg.evaluate(poses, steps);
  const shots = [];
  for (const n of steps) {
    const b64 = await pg.evaluate(draw, Object.assign({ size: SIZE, pose: ps[n] }, LOOK));
    const rgba = Buffer.from(b64, 'base64');
    const f = POSES ? path.join(POSES, 'icon-' + String(n).padStart(4, '0') + '.png') : OUT;
    if (POSES) fs.mkdirSync(POSES, { recursive: true });
    fs.writeFileSync(f, png(rgba, SIZE));
    shots.push(f);
    console.log('icon', f, 'step', n);
  }
  if (SHEET && OUT) {
    // the icon as iOS shows it: the rounded mask, at the sizes of the home screen, Spotlight and Settings
    const src = 'data:image/png;base64,' + fs.readFileSync(OUT).toString('base64');
    await pg.setViewportSize({ width: 900, height: 560 });
    await pg.setContent('<body style="margin:0;background:#000"><canvas id="c" width="900" height="560"></canvas></body>');
    await pg.evaluate(async (src) => {
      const img = new Image(); img.src = src; await img.decode();
      const g = document.getElementById('c').getContext('2d');
      const grounds = [['#1c1c22', '#2c2a3a'], ['#e9e6ef', '#cfd8e6']];
      grounds.forEach((gr, k) => {
        const y0 = k * 280, lg = g.createLinearGradient(0, y0, 900, y0 + 280);
        lg.addColorStop(0, gr[0]); lg.addColorStop(1, gr[1]); g.fillStyle = lg; g.fillRect(0, y0, 900, 280);
        let x = 30;
        for (const s of [240, 120, 87, 60, 40, 29]) {
          const y = y0 + 140 - s / 2, r = s * 0.225;
          g.save(); g.beginPath(); g.roundRect(x, y, s, s, r); g.clip();
          g.imageSmoothingQuality = 'high'; g.drawImage(img, x, y, s, s); g.restore();
          x += s + 34;
        }
      });
    }, src);
    await pg.screenshot({ path: SHEET });
    console.log('sheet', SHEET);
  }
  await browser.close();
  fs.rmSync(tmp, { recursive: true, force: true });
  if (errs.length) { console.error('page errors:', errs.join(' | ')); process.exit(1); }
})();
