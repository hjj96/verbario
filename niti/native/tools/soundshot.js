// soundshot.js — the sounds of the web build as Chromium's own Web Audio renders them, for the native ones (NitiSound)
// to be held to. ui.js's Sound is taken from the source as it is and played into an OfflineAudioContext: init, then
// the plan's cues, each at its frame (the context stops there and is played into, as a page plays into a running one).
// Math.random is the plan's dice (mulberry32, as Dice in Trace.swift), and ui.js's one timer (the old drone stopped
// three seconds on) runs in the hall's time, as Sound.swift has it.
// usage: node native/tools/soundshot.js PLAN.json OUT.f32   (or require it: render(browser, plan) gives the frames)
//   PLAN: { "rate": 48000, "frames": 192000, "seed": 1, "muted": false,
//           "cues": [ { "frame": 0, "name": "pluckHz", "args": [440, 200], "notes": [] }, ... ] }
//         frames (and each cue's) are whole quanta, multiples of 128: where an offline context can stop;
//         "dry": true leaves the echo of the hall out (ui.js plays on without it when a convolver cannot be made)
//   OUT: the left channel then the right, float32, little-endian (the same as nitisound writes)
const { chromium } = require('playwright');
const fs = require('fs');
const path = require('path');

const root = path.resolve(__dirname, '..', '..');
const ui = fs.readFileSync(path.join(root, 'src', 'ui.js'), 'utf8');
const cut = (from, to) => {
  const a = ui.indexOf(from), b = ui.indexOf(to, a);
  if (a < 0 || b < 0) throw new Error('ui.js: cannot find ' + from);
  return ui.slice(a, b);
};
// hz and its table, then the whole of Sound
const code = cut('  const SEMI = {', '  const KEYS = {') + cut('  const Sound = (function () {', '\n  // ---------- canvas geometry') + '\nreturn Sound;';

function check(plan) {
  for (const c of plan.cues) if (c.frame % 128) throw new Error('cue at frame ' + c.frame + ': not a whole quantum');
  if (plan.frames % 128) throw new Error('frames: not a whole quantum');
}

// the plan's frames as Chromium renders them: a Float32Array, the left channel then the right
async function render(browser, plan) {
  check(plan);
  const pg = await browser.newPage();
  try {
    const errs = [];
    pg.on('pageerror', (e) => errs.push(e.message));
    const b64 = await pg.evaluate(async ({ plan, code }) => {
      let a = plan.seed >>> 0;
      Math.random = () => {
        a = (a + 0x6d2b79f5) >>> 0;
        let t = a;
        t = Math.imul(t ^ (t >>> 15), t | 1) >>> 0;
        t = (t ^ ((t + Math.imul(t ^ (t >>> 7), t | 61)) >>> 0)) >>> 0;
        return ((t ^ (t >>> 14)) >>> 0) / 4294967296;
      };
      const ctx = new OfflineAudioContext(2, plan.frames, plan.rate);
      // a plan may ask for the hall without its echo (to tell the echo's roundoff from the rest)
      if (plan.dry) ctx.createConvolver = () => { throw new Error('dry'); };
      window.AudioContext = function () { return ctx; };
      const W = 400, clamp = (v, a, b) => (v < a ? a : v > b ? b : v);
      // ui.js's timer, in the hall's time: what it would stop then is stopped then
      const timer = (fn, ms) => {
        const at = ctx.currentTime + ms / 1000, P = AudioScheduledSourceNode.prototype, stop = P.stop;
        P.stop = function (when) { return stop.call(this, when === undefined ? at : when); };
        try { fn(); } finally { P.stop = stop; }
        return 0;
      };
      const Sound = new Function('W', 'clamp', 'muted', 'setTimeout', code)(W, clamp, !!plan.muted, timer);
      // a key is one object to ui.js (the drone does not start again for the key it plays)
      const keys = new Map(), keyOf = (notes) => keys.get(notes.join()) || keys.set(notes.join(), { drone: notes }).get(notes.join());
      const play = (c) => Sound[c.name](...(c.name === 'drone' ? [keyOf(c.notes)] : ['chord', 'arp', 'musicBox'].includes(c.name) ? [c.notes] : c.args));
      Sound.init();
      const byFrame = new Map();
      for (const c of plan.cues) { if (!byFrame.has(c.frame)) byFrame.set(c.frame, []); byFrame.get(c.frame).push(c); }
      for (const [frame, cs] of byFrame) {
        if (frame === 0) { cs.forEach(play); continue; }
        // (frame + ½) / rate: the context stops at the quantum that frame begins, whatever the rounding
        ctx.suspend((frame + 0.5) / plan.rate).then(() => { cs.forEach(play); ctx.resume(); });
      }
      const buf = await ctx.startRendering();
      const out = new Float32Array(plan.frames * 2);
      out.set(buf.getChannelData(0), 0);
      out.set(buf.getChannelData(1), plan.frames);
      const bytes = new Uint8Array(out.buffer);
      let s = '';
      for (let i = 0; i < bytes.length; i += 0x8000) s += String.fromCharCode.apply(null, bytes.subarray(i, i + 0x8000));
      return btoa(s);
    }, { plan, code });
    if (errs.length) throw new Error('page: ' + errs.join('; '));
    const buf = Buffer.from(b64, 'base64'), out = new Float32Array(buf.length / 4);
    new Uint8Array(out.buffer).set(buf);
    return out;
  } finally {
    await pg.close();
  }
}

async function main() {
  const [planFile, outFile] = process.argv.slice(2);
  if (!planFile || !outFile) throw new Error('usage: soundshot.js PLAN.json OUT.f32');
  const plan = JSON.parse(fs.readFileSync(planFile, 'utf8'));
  check(plan);
  const browser = await chromium.launch();
  try {
    const out = await render(browser, plan);
    fs.writeFileSync(outFile, Buffer.from(out.buffer, out.byteOffset, out.byteLength));
    console.log('soundshot: ' + plan.cues.length + ' cues, ' + plan.frames + ' frames -> ' + outFile + ' (' + (await browser.version()) + ')');
  } finally {
    await browser.close();
  }
}
module.exports = { render };
if (require.main === module) main().catch((e) => { console.error(e); process.exit(1); });
