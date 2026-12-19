// soundprints.js — every sound of ui.js as Chromium renders it, printed small for NitiSoundTests to hold NitiSound to:
// a plan of cues for each sound (as soundshot.js plays them), and of Chromium's render its loudness block by block (the
// energy of each 1024 frames, each channel) and three short stretches of its samples (128 frames, each channel: where
// it is loudest, its last audible block, and just after its last cue). With nitisound built (swift build), each plan
// is rendered by NitiSound too: how near it comes is printed, and a hash of its frames is kept, for the Mac to say
// whether it renders the same to the last bit as Linux did.
// Chromium is not quite the same from run to run (its renders differ by about -146 dB), nor is it NitiSound's equal
// to the last bit (the tables of its waves and the echo of the hall are summed by an FFT of its own: about -122 dB at
// worst), so the test holds NitiSound to the prints within a margin, not exactly.
// usage: node native/tools/soundprints.js [path/to/nitisound]
//   writes native/Niti/Tests/NitiSoundTests/Resources/web-sounds.json
const { chromium } = require('playwright');
const { execFileSync } = require('child_process');
const fs = require('fs');
const os = require('os');
const path = require('path');
const { render } = require('./soundshot.js');

const root = path.resolve(__dirname, '..', '..');
const OUT = path.join(root, 'native', 'Niti', 'Tests', 'NitiSoundTests', 'Resources', 'web-sounds.json');
const BLOCK = 1024, WINDOW = 128, Q = 128, SEED = 7;

// the sounds at typical numbers (a cue or a few each), 3 s at 48 kHz; a few again at 44.1 kHz
const at = (s, rate) => Math.round((s * rate) / Q) * Q;
const SOUNDS = {
  pluck: [[0.03, 'pluck', [200, 120]]],
  unpluck: [[0.03, 'unpluck', [200, 280]]],
  pluckHz: [[0.03, 'pluckHz', [440, 200, 0.32]]],
  unpluckHz: [[0.03, 'unpluckHz', [392, 100]]],
  drone: [[0.03, 'drone', [], ['G2', 'D3']], [1.2, 'drone', [], ['E2', 'B2']], [1.5, 'drone', [], ['E2', 'B2']]],
  chord: [[0.03, 'chord', [], ['G4', 'B4', 'D5']]],
  arp: [[0.03, 'arp', [], ['G4', 'B4', 'D5', 'G5']]],
  musicBox: [[0.03, 'musicBox', [], ['G4', 'B4', 'D5', 'G5']]],
  lights: [[0.03, 'lights', []]],
  rewind: [[0.03, 'rewind', [1.2]]],
  chime: [[0.03, 'chime', [2]]],
  thud: [[0.03, 'thud', [900, 150]]],
  boing: [[0.03, 'boing', [210]]],
  tink: [[0.03, 'tink', [90]]],
  shatter: [[0.03, 'shatter', [230]]],
  clink: [[0.03, 'clink', [140, 0.6]]],
  tick: [[0.03, 'tick', [300]]],
  save: [[0.03, 'save', []]],
  fail: [[0.03, 'fail', []]],
  win: [[0.03, 'win', []]],
  snap: [[0.03, 'snap', [200, null]], [0.8, 'snap', [320, 523.25]]],
  curtain: [[0.03, 'curtain', [1]], [1.5, 'curtain', [0]]],
  motif: [[0.03, 'motif', [180]]],
  boom: [[0.03, 'boom', [100]]],
  tug: [[0.03, 'tug', [250]]],
  caught: [[0.03, 'caught', [160]]],
  splash: [[0.03, 'splash', [800, 220]]],
  pour: [[0.03, 'pour', [1, 0]], [0.6, 'pour', [1, 0]], [1.0, 'pour', [1, 1]], [1.8, 'pour', [0, 0]]],
  whoosh: [[0.03, 'whoosh', [20, 380]]],
  hoop: [[0.03, 'hoop', [200]]],
  clasp: [[0.03, 'clasp', [150]], [0.5, 'clasp', [150, 0.45]]],
  pop: [[0.03, 'pop', [210]]],
  trickle: [[0.03, 'trickle', [1]], [1.2, 'trickle', [0]]],
  creak: [[0.03, 'creak', [120]], [0.9, 'creak', [300, 0.026, 0.6]]],
};
const AT_44K = ['pluck', 'drone', 'shatter', 'curtain'];

function plans() {
  const make = (name, rate) => ({
    name: rate === 48000 ? name : name + '@' + rate,
    plan: { rate, frames: at(3.0, rate), seed: SEED, muted: false,
            cues: SOUNDS[name].map(([t, n, args, notes]) => ({ frame: at(t, rate), name: n, args, notes: notes || [] })) },
  });
  return [...Object.keys(SOUNDS).map((k) => make(k, 48000)), ...AT_44K.map((k) => make(k, 44100))];
}

// the energy of each block of each channel (left blocks, then right)
function energy(x, frames) {
  const nb = Math.ceil(frames / BLOCK), e = new Float32Array(2 * nb);
  for (let c = 0; c < 2; c++)
    for (let j = 0; j < nb; j++) {
      let s = 0;
      for (let i = j * BLOCK; i < Math.min(frames, (j + 1) * BLOCK); i++) s += x[c * frames + i] * x[c * frames + i];
      e[c * nb + j] = s;
    }
  return e;
}

function windows(x, frames, plan) {
  const e = energy(x, frames), nb = e.length / 2, both = (j) => e[j] + e[nb + j];
  let loud = 0;
  for (let j = 1; j < nb; j++) if (both(j) > both(loud)) loud = j;
  let last = loud;
  for (let j = nb - 1; j > loud; j--) if (both(j) >= 1e-6 * both(loud)) { last = j; break; }
  const mid = (j) => Math.min(frames - WINDOW, j * BLOCK + (BLOCK - WINDOW) / 2);
  const lastCue = Math.max(...plan.cues.map((c) => c.frame));
  return [mid(loud), mid(last), Math.min(frames - WINDOW, lastCue + 2048)];
}

function samples(x, frames, ats) {
  const s = new Float32Array(ats.length * 2 * WINDOW);
  ats.forEach((a, w) => {
    for (let c = 0; c < 2; c++) s.set(x.subarray(c * frames + a, c * frames + a + WINDOW), (2 * w + c) * WINDOW);
  });
  return s;
}

const b64 = (f) => Buffer.from(f.buffer, f.byteOffset, f.byteLength).toString('base64');
const db = (num, den) => (den > 0 ? 10 * Math.log10(num / den) : Infinity);

// FNV-1a, 64 bits, over the bytes of the frames (as SoundTests.swift has it)
function fnv(f) {
  const bytes = new Uint8Array(f.buffer, f.byteOffset, f.byteLength);
  let h = 0xcbf29ce484222325n;
  const P = 0x100000001b3n, M = 0xffffffffffffffffn;
  for (let i = 0; i < bytes.length; i++) h = ((h ^ BigInt(bytes[i])) * P) & M;
  return h.toString(16).padStart(16, '0');
}

async function main() {
  const swift = process.argv[2] || ['release', 'debug'].map((c) => path.join(root, 'native', 'Niti', '.build', c, 'nitisound')).find((p) => fs.existsSync(p));
  const tmp = fs.mkdtempSync(path.join(os.tmpdir(), 'soundprints-'));
  const browser = await chromium.launch();
  const out = { about: 'the sounds of ui.js as Chromium renders them (native/tools/soundprints.js): per sound, its plan; ' +
                       'the energy of each block of ' + BLOCK + ' frames (float32, left blocks then right, base64); ' +
                       'three stretches of ' + WINDOW + ' frames from the frames in "at" (float32, left then right ' +
                       'for each, base64); and a hash (FNV-1a 64) of the frames NitiSound rendered on Linux',
                chromium: await browser.version(), block: BLOCK, window: WINDOW, sounds: [] };
  try {
    for (const { name, plan } of plans()) {
      const x = await render(browser, plan), F = plan.frames;
      const e = energy(x, F), ats = windows(x, F, plan), s = samples(x, F, ats);
      const entry = { name, plan, energy: b64(e), at: ats, samples: b64(s) };
      let line = name.padEnd(16);
      if (swift) {
        const pf = path.join(tmp, 'plan.json'), of = path.join(tmp, 'out.f32');
        fs.writeFileSync(pf, JSON.stringify(plan));
        execFileSync(swift, [pf, of]);
        const buf = fs.readFileSync(of), y = new Float32Array(buf.length / 4);
        new Uint8Array(y.buffer).set(buf);
        entry.linux = fnv(y);
        // how near: the whole render, the envelope, the stretches
        let p = 0, d = 0;
        for (let i = 0; i < x.length; i++) { p += x[i] * x[i]; d += (x[i] - y[i]) ** 2; }
        const ey = energy(y, F);
        let ep = 0, ed = 0;
        for (let i = 0; i < e.length; i++) { ep += e[i]; ed += (Math.sqrt(e[i]) - Math.sqrt(ey[i])) ** 2; }
        const sy = samples(y, F, ats);
        let wp = 0, wd = 0;
        for (let i = 0; i < s.length; i++) { wp += s[i] * s[i]; wd += (s[i] - sy[i]) ** 2; }
        line += `whole ${db(p, d).toFixed(1).padStart(6)} dB   envelope ${db(ed, ep).toFixed(1).padStart(7)} dB   stretches ${db(wp, wd).toFixed(1).padStart(6)} dB`;
      }
      out.sounds.push(entry);
      console.log(line);
    }
  } finally {
    await browser.close();
    fs.rmSync(tmp, { recursive: true, force: true });
  }
  fs.mkdirSync(path.dirname(OUT), { recursive: true });
  fs.writeFileSync(OUT, JSON.stringify(out, null, 0).replace(/\{"name"/g, '\n{"name"') + '\n');
  console.log(`soundprints: ${out.sounds.length} sounds -> ${path.relative(root, OUT)} (${fs.statSync(OUT).size} bytes, ${out.chromium})` +
              (swift ? '' : '; nitisound not built: no hashes'));
}
main().catch((e) => { console.error(e); process.exit(1); });
