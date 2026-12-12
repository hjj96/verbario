/* The Last Thread — rendering, input, sound, menus. */
(function () {
  'use strict';
  const C = window.NitiCore, LEVELS = window.NitiLevels;
  const I = C.idx, W = C.W, H = C.H, BAR = C.BAR_Y;
  const $ = (id) => document.getElementById(id);
  const cv = $('stage'), stageCtx = cv.getContext('2d');
  let ctx = stageCtx;
  const reduced = !!(window.matchMedia && window.matchMedia('(prefers-reduced-motion: reduce)').matches);

  // black void, white puppets, red strings of control, one flat grey for every object of the theatre. Everything that is
  // not alive takes its grey from one ramp of seven steps, and from nowhere else:
  //   0 the void · 1 the dark of the flies, slots · 2 rails, stalks, tracks · 3 the bodies of things ·
  //   4 cables, cranks, what is pressed in · 5 light parts that move, caps, membranes, balloons · 6 steel
  const GREY = ['#000000', '#1a1a1a', '#2a2a2a', '#4a4a4a', '#6e6e6e', '#9a9a9a', '#c4c4c4'];
  const COL = {
    void: GREY[0], ink: '#ffffff', limb: '#828282', joint: '#bdbdbd', thread: '#ec2f26',
    faint: GREY[1], bar: GREY[2], thing: GREY[3], cable: GREY[4], light: GREY[5], steel: GREY[6],
    gold: '#e3b04b',
  };
  const GOLD = '227,176,75';
  const RED = '236,47,38';
  const CATCH_T = 0.34; // the finale: how long the puppeteer's hand falls before another thread catches it
  const PI2 = Math.PI * 2;
  const clamp = (v, a, b) => (v < a ? a : v > b ? b : v);

  // ---------- storage (per-viewer convenience only) ----------
  const store = {
    get(k, d) { try { const v = localStorage.getItem('niti.' + k); return v == null ? d : JSON.parse(v); } catch (e) { return d; } },
    set(k, v) { try { localStorage.setItem('niti.' + k, JSON.stringify(v)); } catch (e) { /* storage unavailable */ } },
  };
  let best = store.get('best', {});
  let muted = store.get('muted', false);
  let ghostOn = store.get('ghost', true);

  // short taps of vibration where the device allows it (Android); silently ignored elsewhere
  function buzz(ms) { try { if (navigator.vibrate) navigator.vibrate(ms); } catch (e) { /* not allowed */ } }

  // ---------- music: every string is a note; a chapter is one melody in one key ----------
  const SEMI = { C: 0, D: 2, E: 4, F: 5, G: 7, A: 9, B: 11 };
  function hz(name) {
    const m = /^([A-G])(#|b)?(\d)$/.exec(name);
    if (!m) return 440;
    const midi = (+m[3] + 1) * 12 + SEMI[m[1]] + (m[2] === '#' ? 1 : m[2] === 'b' ? -1 : 0);
    return 440 * Math.pow(2, (midi - 69) / 12);
  }
  const KEYS = {
    1: { scale: ['G3', 'A3', 'B3', 'D4', 'E4', 'G4', 'A4', 'B4', 'D5', 'E5', 'G5'], triad: ['G4', 'B4', 'D5'], arp: ['G4', 'B4', 'D5', 'G5'], drone: ['G2', 'D3'] },
    2: { scale: ['E3', 'G3', 'A3', 'B3', 'D4', 'E4', 'G4', 'A4', 'B4', 'D5', 'E5'], triad: ['E4', 'G4', 'B4'], arp: ['E4', 'G4', 'B4', 'E5'], drone: ['E2', 'B2'] },
    3: { scale: ['A3', 'B3', 'C#4', 'E4', 'F#4', 'A4', 'B4', 'C#5', 'E5', 'F#5', 'A5'], triad: ['A4', 'C#5', 'E5'], arp: ['A4', 'C#5', 'E5', 'A5'], drone: ['A2', 'E3'] },
    4: { scale: ['D3', 'E3', 'F#3', 'A3', 'B3', 'D4', 'E4', 'F#4', 'A4', 'B4', 'D5'], triad: ['D4', 'F#4', 'A4'], arp: ['D4', 'F#4', 'A4', 'D5'], drone: ['D2', 'A2'] },
    5: { scale: ['B2', 'D3', 'E3', 'F#3', 'A3', 'B3', 'D4', 'E4', 'F#4', 'A4', 'B4'], triad: ['B3', 'D4', 'F#4'], arp: ['B3', 'D4', 'F#4', 'B4'], drone: ['B1', 'F#2'] },
    6: { scale: ['C3', 'D3', 'E3', 'G3', 'A3', 'C4', 'D4', 'E4', 'G4', 'A4', 'C5'], triad: ['C4', 'E4', 'G4'], arp: ['C4', 'E4', 'G4', 'C5'], drone: ['C2', 'G2'] },
    7: { scale: ['F#3', 'A3', 'B3', 'C#4', 'E4', 'F#4', 'A4', 'B4', 'C#5', 'E5', 'F#5'], triad: ['F#4', 'A4', 'C#5'], arp: ['F#4', 'A4', 'C#5', 'F#5'], drone: ['F#2', 'C#3'] },
  };
  function keyOf(lv) { return KEYS[(lv && lv.ch) || 1] || KEYS[1]; }
  // the note a string sings: written into the level, or by its length inside the chapter's scale
  function stringHz(lv, s) {
    const k = s.hook >= 0 ? 'h' + s.hook : String(s.id);
    if (lv.notes && lv.notes[k]) return hz(lv.notes[k]);
    const sc = keyOf(lv).scale;
    return hz(sc[Math.round(clamp(1 - (s.len - 50) / 450, 0, 1) * (sc.length - 1))]);
  }

  // a gold string sings by its length, in the chapter's key
  function harpHz(h) {
    const sc = keyOf(level).scale;
    return hz(sc[Math.round(clamp(1 - (h.L - 60) / 160, 0, 1) * (sc.length - 1))]);
  }

  // ---------- sound: everything is synthesised ----------
  const Sound = (function () {
    let ac = null, master = null, noise = null, steady = null, pourN = null, verbIn = null, trickleN = null;
    const cache = new Map();
    // G major pentatonic, low to high: a short string sings higher
    const SCALE = [196.0, 220.0, 246.94, 293.66, 329.63, 392.0, 440.0, 493.88, 587.33, 659.25, 783.99];
    function init() {
      try {
        if (ac) { if (ac.state === 'suspended') ac.resume(); return; }
        const AC = window.AudioContext || window.webkitAudioContext;
        if (!AC) return;
        ac = new AC();
        master = ac.createGain();
        master.gain.value = muted ? 0 : 0.6;
        const comp = ac.createDynamicsCompressor();
        master.connect(comp); comp.connect(ac.destination);
        const len = Math.floor(ac.sampleRate * 0.25);
        noise = ac.createBuffer(1, len, ac.sampleRate);
        const d = noise.getChannelData(0);
        for (let i = 0; i < len; i++) d[i] = (Math.random() * 2 - 1) * (1 - i / len);
        // a steady noise for whatever runs on (pouring water)
        const l2 = Math.floor(ac.sampleRate * 1.5);
        steady = ac.createBuffer(1, l2, ac.sampleRate);
        const d2 = steady.getChannelData(0);
        for (let i = 0; i < l2; i++) d2[i] = Math.random() * 2 - 1;
        // the hall: every sound is heard in a large quiet room, a little way off
        try {
          const verb = ac.createConvolver(), wet = ac.createGain();
          verb.buffer = hallIR(); wet.gain.value = 0.9;
          verbIn = ac.createGain();
          verbIn.connect(verb); verb.connect(wet); wet.connect(master);
        } catch (e) { verbIn = null; }
        roomTone();
        if (droneKey) { const k = droneKey; droneKey = null; drone(k); }
      } catch (e) { ac = null; }
    }
    // the answer of the hall to a clap: a short gap, a few early reflections off the walls, then a tail that darkens as it
    // dies away (about two seconds); each ear hears it a little differently
    function hallIR() {
      const sr = ac.sampleRate, len = Math.floor(sr * 2.4), buf = ac.createBuffer(2, len, sr), pre = Math.floor(sr * 0.018);
      for (let c = 0; c < 2; c++) {
        const d = buf.getChannelData(c);
        let seed = c ? 4242 : 1717, y = 0, e = 0;
        const rnd = () => { seed = (seed * 16807) % 2147483647; return (seed / 2147483647) * 2 - 1; };
        for (let i = pre; i < len; i++) {
          const t = (i - pre) / sr, a = 0.85 * Math.exp(-t / 0.5) + 0.1;
          y += a * (rnd() - y);
          d[i] = y * Math.exp(-t / 0.42) * Math.min(1, t / 0.008);
        }
        for (const [ms, g] of [[23, 0.5], [31, 0.36], [47, 0.3], [59, 0.22], [73, 0.16]]) {
          const i = Math.floor((sr * (ms + (c ? 3.1 : 0))) / 1000);
          if (i < len) d[i] += g * (c ? -1 : 1);
        }
        for (let i = 0; i < len; i++) e += d[i] * d[i];
        const k = 1 / Math.sqrt(e || 1);
        for (let i = 0; i < len; i++) d[i] *= k;
      }
      return buf;
    }
    // the quiet of a full house: a faint low air that never quite stops, breathing very slowly
    function roomTone() {
      if (!steady) return;
      const src = ac.createBufferSource(), lp = ac.createBiquadFilter(), hp = ac.createBiquadFilter(), g = ac.createGain(), lfo = ac.createOscillator(), lg = ac.createGain();
      src.buffer = steady; src.loop = true;
      lp.type = 'lowpass'; lp.frequency.value = 380; hp.type = 'highpass'; hp.frequency.value = 70;
      g.gain.value = 0.0032; lfo.frequency.value = 0.06; lg.gain.value = 0.0012;
      lfo.connect(lg); lg.connect(g.gain);
      src.connect(lp); lp.connect(hp); hp.connect(g); g.connect(master);
      src.start(); lfo.start();
    }
    // a quiet bed under each chapter: root and fifth, breathing slowly
    let droneNodes = null, droneKey = null;
    function drone(key) {
      if (!ac) { droneKey = key; return; }
      if (droneKey === key && droneNodes) return;
      droneKey = key;
      const t = ac.currentTime;
      if (droneNodes) {
        const old = droneNodes;
        old.g.gain.cancelScheduledValues(t); old.g.gain.setTargetAtTime(0.0001, t, 0.5);
        setTimeout(() => { try { old.o1.stop(); old.o2.stop(); old.lfo.stop(); } catch (e) { /* already stopped */ } }, 3000);
      }
      const g = ac.createGain(), f = ac.createBiquadFilter(), o1 = ac.createOscillator(), o2 = ac.createOscillator(), lfo = ac.createOscillator(), lg = ac.createGain();
      g.gain.setValueAtTime(0.0001, t); g.gain.setTargetAtTime(0.024, t, 1.4);
      f.type = 'lowpass'; f.frequency.value = 380;
      o1.type = 'sine'; o1.frequency.value = hz(key.drone[0]);
      o2.type = 'triangle'; o2.frequency.value = hz(key.drone[1]); o2.detune.value = 5;
      lfo.frequency.value = 0.07; lg.gain.value = 0.009;
      lfo.connect(lg); lg.connect(g.gain);
      o1.connect(f); o2.connect(f); f.connect(g); g.connect(master);
      o1.start(t); o2.start(t); lfo.start(t);
      droneNodes = { g, o1, o2, lfo };
    }
    function setMuted(m) { if (ac && master) master.gain.setTargetAtTime(m ? 0 : 0.6, ac.currentTime, 0.04); }
    function ks(freq) {
      const key = Math.round(freq * 10);
      if (cache.has(key)) return cache.get(key);
      const sr = ac.sampleRate, len = Math.floor(sr * 1.9), N = Math.max(2, Math.round(sr / freq));
      const buf = ac.createBuffer(1, len, sr), d = buf.getChannelData(0);
      let seed = key;
      const rnd = () => { seed = (seed * 16807) % 2147483647; return (seed / 2147483647) * 2 - 1; };
      for (let i = 0; i < N; i++) d[i] = rnd();
      for (let i = 1; i < N; i++) d[i] = 0.55 * d[i] + 0.45 * d[i - 1];
      d[N] = d[0] * 0.996;
      for (let i = N + 1; i < len; i++) d[i] = 0.4982 * (d[i - N] + d[i - N - 1]);
      cache.set(key, buf);
      return buf;
    }
    // the same pluck played backwards: a swell that ends in the attack, used when a string re-ties during rewind
    const rcache = new Map();
    function ksRev(freq) {
      const key = Math.round(freq * 10);
      if (rcache.has(key)) return rcache.get(key);
      const src = ks(freq).getChannelData(0), sr = ac.sampleRate, n = Math.floor(sr * 0.42);
      const buf = ac.createBuffer(1, n, sr), d = buf.getChannelData(0);
      for (let i = 0; i < n; i++) d[i] = src[n - 1 - i] * Math.min(1, i / (sr * 0.05));
      rcache.set(key, buf);
      return buf;
    }
    function noteOf(len) { return SCALE[Math.round(clamp(1 - (len - 50) / 450, 0, 1) * (SCALE.length - 1))]; }
    // a sound goes to the stage (panned to where it happens) and, by wet, into the hall
    function out(node, x, wet) {
      if (ac.createStereoPanner && x != null) {
        const p = ac.createStereoPanner();
        p.pan.value = clamp((x / W) * 1.6 - 0.8, -0.8, 0.8);
        node.connect(p); p.connect(master);
      } else node.connect(master);
      const w = wet == null ? 0.25 : wet;
      if (verbIn && w > 0) { const s = ac.createGain(); s.gain.value = w; node.connect(s); s.connect(verbIn); }
    }
    // one tine of a music box: a bright struck tone with a faint metallic overtone that dies at once
    function tine(f, delay, vol, x) {
      const t = ac.currentTime + delay;
      for (const [mul, v, dur] of [[1, 1, 1.6], [2.0, 0.2, 0.6], [5.4, 0.07, 0.1]]) {
        const o = ac.createOscillator(), g = ac.createGain();
        o.type = 'sine'; o.frequency.value = f * mul;
        g.gain.setValueAtTime(0.0001, t); g.gain.exponentialRampToValueAtTime(vol * v, t + 0.004); g.gain.exponentialRampToValueAtTime(0.0001, t + dur);
        o.connect(g); out(g, x, 0.6); o.start(t); o.stop(t + dur + 0.05);
      }
    }
    function tone(freq, delay, dur, type, vol, glide, x, wet) {
      if (!ac) return;
      const t = ac.currentTime + delay;
      const o = ac.createOscillator(), g = ac.createGain();
      o.type = type;
      o.frequency.setValueAtTime(freq, t);
      if (glide) o.frequency.exponentialRampToValueAtTime(glide, t + dur * 0.7);
      g.gain.setValueAtTime(0.0001, t);
      g.gain.exponentialRampToValueAtTime(vol, t + 0.012);
      g.gain.exponentialRampToValueAtTime(0.0001, t + dur);
      o.connect(g); out(g, x, wet);
      o.start(t); o.stop(t + dur + 0.05);
    }
    return {
      init, setMuted,
      pluck(len, x) {
        if (!ac) return;
        const src = ac.createBufferSource(), g = ac.createGain();
        src.buffer = ks(noteOf(len)); g.gain.value = 0.55;
        src.connect(g); out(g, x, 0.3); src.start();
      },
      unpluck(len, x) {
        if (!ac) return;
        const src = ac.createBufferSource(), g = ac.createGain();
        src.buffer = ksRev(noteOf(len)); g.gain.value = 0.3;
        src.connect(g); out(g, x, 0.2); src.start();
      },
      pluckHz(f, x, vol) {
        if (!ac) return;
        const src = ac.createBufferSource(), g = ac.createGain();
        src.buffer = ks(f); g.gain.value = vol || 0.55;
        src.connect(g); out(g, x, 0.3); src.start();
      },
      unpluckHz(f, x) {
        if (!ac) return;
        const src = ac.createBufferSource(), g = ac.createGain();
        src.buffer = ksRev(f); g.gain.value = 0.3;
        src.connect(g); out(g, x, 0.2); src.start();
      },
      drone,
      chord(names) { names.forEach((n, i) => tone(hz(n), i * 0.09, 1.2, 'triangle', 0.08, null, null, 0.4)); },
      arp(names) { names.forEach((n, i) => tone(hz(n), i * 0.08, 1.8, 'sine', 0.1, null, null, 0.45)); },
      // a music box in the wings while the curtain is down: the act's own notes, high and small, slowing as it runs down
      musicBox(names) {
        if (!ac) return;
        const base = names.map(hz);
        let m = 1;
        while (base[0] * m < 700) m *= 2;
        const seq = [0, 1, 2, 3, 2, 1, 2, 3];
        let at = 0.1;
        seq.forEach((n, i) => {
          tine(base[n] * m, at, i === seq.length - 1 ? 0.05 : 0.065, W / 2 + (n - 1.5) * 30);
          at += 0.22 + i * i * 0.005 + (Math.random() - 0.5) * 0.02;
        });
      },
      // the lights come up: the clunk of a big switch somewhere backstage
      lights() {
        if (!ac || !noise) return;
        const t = ac.currentTime;
        const c = ac.createBufferSource(), cf = ac.createBiquadFilter(), cg = ac.createGain();
        c.buffer = noise; cf.type = 'bandpass'; cf.frequency.value = 2600; cf.Q.value = 1.2;
        cg.gain.setValueAtTime(0.06, t); cg.gain.exponentialRampToValueAtTime(0.0001, t + 0.012);
        c.connect(cf); cf.connect(cg); out(cg, W * 0.15, 0.5); c.start(t); c.stop(t + 0.03);
        const n = ac.createBufferSource(), nf = ac.createBiquadFilter(), ng = ac.createGain();
        n.buffer = noise; nf.type = 'lowpass'; nf.frequency.value = 190;
        ng.gain.setValueAtTime(0.0001, t + 0.004); ng.gain.exponentialRampToValueAtTime(0.16, t + 0.012); ng.gain.exponentialRampToValueAtTime(0.0001, t + 0.17);
        n.connect(nf); nf.connect(ng); out(ng, W * 0.15, 0.4); n.start(t); n.stop(t + 0.2);
        tone(62, 0.004, 0.22, 'sine', 0.08, 48, W * 0.15, 0.3);
      },
      rewind(dur) {
        if (!ac || !noise) return;
        const t = ac.currentTime;
        const src = ac.createBufferSource(), f = ac.createBiquadFilter(), g = ac.createGain();
        src.buffer = noise; src.loop = true;
        f.type = 'bandpass'; f.Q.value = 1.4;
        f.frequency.setValueAtTime(260, t); f.frequency.exponentialRampToValueAtTime(2600, t + dur);
        g.gain.setValueAtTime(0.0001, t); g.gain.exponentialRampToValueAtTime(0.13, t + dur * 0.35); g.gain.exponentialRampToValueAtTime(0.0001, t + dur + 0.08);
        src.connect(f); f.connect(g); g.connect(master); src.start(t); src.stop(t + dur + 0.12);
        tone(98, 0, dur + 0.05, 'sine', 0.07, 294, null, 0);
      },
      chime(n) {
        const f = [659.25, 783.99, 987.77][clamp(n - 1, 0, 2)];
        tone(f, 0, 1.3, 'sine', 0.2, null, null, 0.45); tone(f * 2.005, 0, 0.5, 'sine', 0.05, null, null, 0.45);
      },
      thud(v, x) {
        if (!ac || !noise) return;
        const vol = clamp(v / 1500, 0.06, 0.5);
        const src = ac.createBufferSource(), f = ac.createBiquadFilter(), g = ac.createGain();
        src.buffer = noise; f.type = 'lowpass'; f.frequency.value = 320;
        const t = ac.currentTime;
        g.gain.setValueAtTime(vol, t); g.gain.exponentialRampToValueAtTime(0.0001, t + 0.16);
        src.connect(f); f.connect(g); out(g, x, 0.12); src.start(t); src.stop(t + 0.2);
        tone(92, 0, 0.14, 'sine', vol * 0.7, 60, x, 0.12);
      },
      boing(x) { tone(150, 0, 0.42, 'sine', 0.32, 360, x, 0.18); tone(300, 0.01, 0.2, 'triangle', 0.05, 520, x, 0.18); },
      tink(x) { tone(1760, 0, 0.3, 'triangle', 0.08, null, x, 0.3); tone(2637, 0.012, 0.22, 'sine', 0.05, null, x, 0.3); },
      // porcelain breaking: a dry crack, two bigger pieces that ring, then a spill of small ones settling
      shatter(x) {
        if (!ac || !noise) return;
        const t = ac.currentTime;
        const src = ac.createBufferSource(), f = ac.createBiquadFilter(), g = ac.createGain();
        src.buffer = noise; f.type = 'highpass'; f.frequency.value = 2200;
        g.gain.setValueAtTime(0.0001, t); g.gain.exponentialRampToValueAtTime(0.24, t + 0.002); g.gain.exponentialRampToValueAtTime(0.0001, t + 0.07);
        src.connect(f); f.connect(g); out(g, x, 0.35); src.start(t); src.stop(t + 0.09);
        // a piece rings with an unharmonic overtone, as a small plate does
        const clink = (fr, at, vol, dur, px) => { tone(fr, at, dur, 'sine', vol, null, px, 0.4); tone(fr * 2.76, at, dur * 0.35, 'sine', vol * 0.45, null, px, 0.4); };
        clink(1900 + Math.random() * 400, 0.003, 0.07, 0.26, x - 12);
        clink(2700 + Math.random() * 500, 0.024, 0.05, 0.2, x + 14);
        let at = 0.06;
        for (let k = 0; k < 9; k++) {
          clink(3100 + Math.random() * 2800, at, 0.032 * (1 - k / 11), 0.05 + Math.random() * 0.06, x + (Math.random() - 0.5) * 90);
          at += 0.018 + Math.random() * 0.03 * (1 + k * 0.35);
        }
      },
      // a gold string clicking into a mark
      tick(x) { tone(2200, 0, 0.035, 'square', 0.025, null, x, 0.08); tone(1100, 0, 0.05, 'sine', 0.04, null, x, 0.08); },
      save() { [392, 493.88, 587.33].forEach((f, i) => tone(f, i * 0.09, 1.2, 'triangle', 0.08, null, null, 0.4)); },
      fail() { tone(233, 0, 0.7, 'sine', 0.16, 110, null, 0.35); },
      win() { [293.66, 392, 493.88, 587.33].forEach((f, i) => tone(f, i * 0.08, 1.8, 'sine', 0.1, null, null, 0.45)); },
      snap(x, freq) {
        if (!ac || !noise) return;
        const src = ac.createBufferSource(), g = ac.createGain();
        src.buffer = ks(freq || 987.77); g.gain.value = 0.55; src.connect(g); out(g, x); src.start();
        const n = ac.createBufferSource(), f = ac.createBiquadFilter(), gn = ac.createGain(), t = ac.currentTime;
        n.buffer = noise; f.type = 'highpass'; f.frequency.value = 1800;
        gn.gain.setValueAtTime(0.25, t); gn.gain.exponentialRampToValueAtTime(0.0001, t + 0.09);
        n.connect(f); f.connect(gn); out(gn, x); n.start(t); n.stop(t + 0.12);
      },
      // the curtain: a long soft rush of heavy cloth; when it closes, its hem settles on the boards
      curtain(open) {
        if (!ac || !steady) return;
        const t = ac.currentTime, d = open ? 1.3 : 0.95;
        const src = ac.createBufferSource(), f = ac.createBiquadFilter(), g = ac.createGain();
        src.buffer = steady; src.loop = true;
        f.type = 'bandpass'; f.Q.value = 0.7;
        f.frequency.setValueAtTime(open ? 360 : 950, t); f.frequency.exponentialRampToValueAtTime(open ? 1050 : 300, t + d);
        g.gain.setValueAtTime(0.0001, t); g.gain.exponentialRampToValueAtTime(0.045, t + d * 0.45); g.gain.exponentialRampToValueAtTime(0.0001, t + d);
        src.connect(f); f.connect(g); out(g, W / 2, 0.45); src.start(t); src.stop(t + d + 0.05);
        if (!open) tone(68, d - 0.06, 0.4, 'sine', 0.05, 48, W / 2, 0.3);
      },
      // his motif: two low notes a semitone apart, beating against each other under a soft growl
      motif(x, vol) {
        if (!ac) return;
        const t = ac.currentTime, f = ac.createBiquadFilter(), g = ac.createGain(), v = vol || 0.09;
        f.type = 'lowpass'; f.frequency.setValueAtTime(240, t); f.frequency.linearRampToValueAtTime(520, t + 0.9); f.frequency.linearRampToValueAtTime(200, t + 2.4);
        g.gain.setValueAtTime(0.0001, t); g.gain.exponentialRampToValueAtTime(v, t + 0.55); g.gain.exponentialRampToValueAtTime(v * 0.6, t + 1.5); g.gain.exponentialRampToValueAtTime(0.0001, t + 2.6);
        for (const [fr, ty, det] of [[73.42, 'sawtooth', 0], [77.78, 'sawtooth', -6], [36.71, 'sine', 0]]) {
          const o = ac.createOscillator(); o.type = ty; o.frequency.value = fr; o.detune.value = det;
          o.connect(f); o.start(t); o.stop(t + 2.7);
        }
        f.connect(g); out(g, x, 0.5);
      },
      // a cannon: a deep thump and a burst of air
      boom(x) {
        if (!ac || !noise) return;
        const t = ac.currentTime, src = ac.createBufferSource(), f = ac.createBiquadFilter(), g = ac.createGain();
        src.buffer = noise; f.type = 'lowpass'; f.frequency.setValueAtTime(1800, t); f.frequency.exponentialRampToValueAtTime(200, t + 0.35);
        g.gain.setValueAtTime(0.0001, t); g.gain.exponentialRampToValueAtTime(0.5, t + 0.01); g.gain.exponentialRampToValueAtTime(0.0001, t + 0.4);
        src.connect(f); f.connect(g); out(g, x, 0.3); src.start(t); src.stop(t + 0.45);
        tone(70, 0, 0.35, 'sine', 0.4, 40, x, 0.3);
      },
      // the vaga is jerked from above: a short rush of air and a dull knock
      tug(x) {
        if (!ac || !noise) return;
        const t = ac.currentTime, src = ac.createBufferSource(), f = ac.createBiquadFilter(), g = ac.createGain();
        src.buffer = noise; f.type = 'bandpass'; f.Q.value = 0.9;
        f.frequency.setValueAtTime(380, t); f.frequency.exponentialRampToValueAtTime(1500, t + 0.12);
        g.gain.setValueAtTime(0.0001, t); g.gain.exponentialRampToValueAtTime(0.16, t + 0.03); g.gain.exponentialRampToValueAtTime(0.0001, t + 0.18);
        src.connect(f); f.connect(g); out(g, x); src.start(t); src.stop(t + 0.2);
        tone(82, 0, 0.16, 'sine', 0.12, 55, x);
      },
      // a thread snaps taut somewhere above: a low pluck and his motif
      caught(x) {
        if (!ac) return;
        const src = ac.createBufferSource(), g = ac.createGain();
        src.buffer = ks(65.41); g.gain.value = 0.7; src.connect(g); out(g, x, 0.4); src.start();
        this.motif(x, 0.11);
      },
      // water: a splash is a short rush of noise falling in pitch, a low plop and a few bubbles
      splash(v, x) {
        if (!ac || !noise) return;
        const t = ac.currentTime, vol = clamp(v / 1500, 0.05, 0.3);
        const src = ac.createBufferSource(), f = ac.createBiquadFilter(), g = ac.createGain();
        src.buffer = noise; f.type = 'bandpass'; f.Q.value = 0.8;
        f.frequency.setValueAtTime(2300, t); f.frequency.exponentialRampToValueAtTime(480, t + 0.3);
        g.gain.setValueAtTime(0.0001, t); g.gain.exponentialRampToValueAtTime(vol, t + 0.012); g.gain.exponentialRampToValueAtTime(0.0001, t + 0.34);
        src.connect(f); f.connect(g); out(g, x, 0.15); src.start(t); src.stop(t + 0.36);
        tone(140, 0, 0.2, 'sine', vol * 0.8, 62, x, 0.15);
        for (let k = 0; k < 3; k++) tone(520 + Math.random() * 480, 0.1 + k * 0.08 + Math.random() * 0.05, 0.07, 'sine', vol * 0.22, 1300 + Math.random() * 700, x, 0.15);
      },
      // a valve running: a soft steady rush of water, lower while it drains
      pour(on, down) {
        if (!ac || !steady) return;
        if (!pourN) {
          if (!on) return;
          const src = ac.createBufferSource(), f = ac.createBiquadFilter(), g = ac.createGain();
          src.buffer = steady; src.loop = true; f.type = 'bandpass'; f.Q.value = 0.7; f.frequency.value = 1100; g.gain.value = 0.0001;
          src.connect(f); f.connect(g); g.connect(master); src.start();
          pourN = { src, f, g, on: false, down: false };
        }
        if (pourN.on === on && pourN.down === down) return;
        pourN.on = on; pourN.down = down;
        const t = ac.currentTime;
        pourN.g.gain.cancelScheduledValues(t); pourN.g.gain.setTargetAtTime(on ? 0.045 : 0.0001, t, on ? 0.08 : 0.18);
        pourN.f.frequency.setTargetAtTime(down ? 480 : 1150, t, 0.12);
      },
      // the wings: a rush of air past heavy cloth, carried from the side she went out at to the side she comes in at
      whoosh(x0, x1) {
        if (!ac || !steady) return;
        const t = ac.currentTime, src = ac.createBufferSource(), f = ac.createBiquadFilter(), g = ac.createGain();
        src.buffer = steady; src.loop = true;
        f.type = 'bandpass'; f.Q.value = 0.8;
        f.frequency.setValueAtTime(420, t); f.frequency.exponentialRampToValueAtTime(1300, t + 0.12); f.frequency.exponentialRampToValueAtTime(380, t + 0.36);
        g.gain.setValueAtTime(0.0001, t); g.gain.exponentialRampToValueAtTime(0.12, t + 0.07); g.gain.exponentialRampToValueAtTime(0.0001, t + 0.38);
        src.connect(f); f.connect(g);
        if (ac.createStereoPanner) {
          const p = ac.createStereoPanner(), pan = (x) => clamp((x / W) * 1.6 - 0.8, -0.8, 0.8);
          p.pan.setValueAtTime(pan(x0), t); p.pan.linearRampToValueAtTime(pan(x1), t + 0.3);
          g.connect(p); p.connect(master);
        } else g.connect(master);
        if (verbIn) { const s = ac.createGain(); s.gain.value = 0.3; g.connect(s); s.connect(verbIn); }
        src.start(t); src.stop(t + 0.42);
      },
      // a skittle knocked: a dry wooden tok
      knock(x) {
        if (!ac) return;
        tone(780 + Math.random() * 120, 0, 0.07, 'triangle', 0.12, 520, x, 0.25);
        tone(1900, 0, 0.025, 'sine', 0.04, null, x, 0.2);
      },
      // a skittle comes down on the boards: a lower clack and its little bounce
      clack(x) {
        if (!ac) return;
        tone(330 + Math.random() * 40, 0, 0.09, 'triangle', 0.14, 220, x, 0.3);
        tone(420, 0.085, 0.06, 'triangle', 0.05, 300, x, 0.3);
        if (!noise) return;
        const t = ac.currentTime, src = ac.createBufferSource(), f = ac.createBiquadFilter(), g = ac.createGain();
        src.buffer = noise; f.type = 'bandpass'; f.frequency.value = 1400; f.Q.value = 1.5;
        g.gain.setValueAtTime(0.09, t); g.gain.exponentialRampToValueAtTime(0.0001, t + 0.05);
        src.connect(f); f.connect(g); out(g, x, 0.2); src.start(t); src.stop(t + 0.07);
      },
      // a hoop lights: three bright tines going up, a little bell of the circus
      hoop(x) { if (!ac) return; tine(1318.5, 0, 0.07, x); tine(1975.5, 0.06, 0.05, x); tine(2637, 0.12, 0.03, x); },
      // two hands meet: a soft muffled clap (vol: quieter when they let go)
      clasp(x, vol) {
        if (!ac || !noise) return;
        const v = vol || 1, t = ac.currentTime, src = ac.createBufferSource(), f = ac.createBiquadFilter(), g = ac.createGain();
        src.buffer = noise; f.type = 'bandpass'; f.frequency.value = 1100; f.Q.value = 0.9;
        g.gain.setValueAtTime(0.0001, t); g.gain.exponentialRampToValueAtTime(0.2 * v, t + 0.004); g.gain.exponentialRampToValueAtTime(0.0001, t + 0.07);
        src.connect(f); f.connect(g); out(g, x, 0.3); src.start(t); src.stop(t + 0.09);
        tone(240, 0, 0.12, 'sine', 0.07 * v, 190, x, 0.25);
      },
      // the plug of a sandbag pops out
      pop(x) { if (!ac) return; tone(900, 0, 0.06, 'sine', 0.1, 1500, x, 0.2); tone(1800, 0.01, 0.03, 'triangle', 0.03, null, x, 0.2); },
      // a little curtain drawn along its rail: a short soft swish of cloth
      swish(x) {
        if (!ac || !steady) return;
        const t = ac.currentTime, src = ac.createBufferSource(), f = ac.createBiquadFilter(), g = ac.createGain();
        src.buffer = steady; src.loop = true; f.type = 'bandpass'; f.Q.value = 0.8;
        f.frequency.setValueAtTime(700, t); f.frequency.exponentialRampToValueAtTime(1500, t + 0.3);
        g.gain.setValueAtTime(0.0001, t); g.gain.exponentialRampToValueAtTime(0.05, t + 0.1); g.gain.exponentialRampToValueAtTime(0.0001, t + 0.42);
        src.connect(f); f.connect(g); out(g, x, 0.35); src.start(t); src.stop(t + 0.45);
      },
      // sand running out of a bag: a fine hiss for as long as it runs
      trickle(on) {
        if (!ac || !steady) return;
        if (!trickleN) {
          if (!on) return;
          const src = ac.createBufferSource(), f = ac.createBiquadFilter(), g = ac.createGain();
          src.buffer = steady; src.loop = true; f.type = 'highpass'; f.frequency.value = 3800; g.gain.value = 0.0001;
          src.connect(f); f.connect(g); out(g, W / 2, 0.15); src.start();
          trickleN = { src, f, g, on: false };
        }
        if (trickleN.on === on) return;
        trickleN.on = on;
        const t = ac.currentTime;
        trickleN.g.gain.cancelScheduledValues(t); trickleN.g.gain.setTargetAtTime(on ? 0.03 : 0.0001, t, on ? 0.05 : 0.12);
      },
      // wood or rope under a load; quiet and far off (vol, wet) it is the old house itself creaking somewhere in the dark
      creak(x, vol, wet) {
        if (!ac) return;
        const t = ac.currentTime, o = ac.createOscillator(), f = ac.createBiquadFilter(), g = ac.createGain();
        const f0 = vol ? 55 + Math.random() * 35 : 70, dur = vol ? 0.3 + Math.random() * 0.35 : 0.32;
        o.type = 'sawtooth'; o.frequency.setValueAtTime(f0, t); o.frequency.linearRampToValueAtTime(f0 * (1.6 + Math.random() * 0.5), t + dur * 0.9);
        f.type = 'bandpass'; f.frequency.value = vol ? 700 + Math.random() * 500 : 900; f.Q.value = 6;
        g.gain.setValueAtTime(0.0001, t); g.gain.exponentialRampToValueAtTime(vol || 0.09, t + 0.05); g.gain.exponentialRampToValueAtTime(0.0001, t + dur);
        o.connect(f); f.connect(g); out(g, x, wet == null ? 0.35 : wet); o.start(t); o.stop(t + dur + 0.03);
      },
    };
  })();

  // ---------- canvas geometry ----------
  let dpr = 1, cw = 0, ch = 0, sc = 1, ox = 0, oy = 0;
  function resize() {
    dpr = Math.min(2, window.devicePixelRatio || 1);
    cw = window.innerWidth; ch = window.innerHeight;
    cv.width = Math.round(cw * dpr); cv.height = Math.round(ch * dpr);
    // the bottom strip belongs to the hint text: the scene never reaches under it
    const below = 64;
    sc = Math.min(cw / W, (ch - below) / H);
    baseOx = (cw - W * sc) / 2; baseOy = Math.max(0, (ch - below - H * sc) / 2);
    applyCam();
    if (level) fitName();
  }
  // ---------- camera: big levels are larger than the screen; the view (one screen of the world) follows the puppet ----------
  let baseOx = 0, baseOy = 0;
  const cam = { x: 0, y: 0 };
  // at the end of a scene the words of the result rise from the foot of the screen, and the stage steps up out of their
  // way (screen px): lift is where it is, liftTo where it is going
  let lift = 0, liftTo = 0;
  let intro = null;
  const isBig = () => !!(level && level.size && (level.size.w > W || level.size.h > H));
  const LW = () => (level && level.size ? level.size.w : W), LH = () => (level && level.size ? level.size.h : H);
  function camFor(x, y) { return { x: clamp(x - W / 2, 0, Math.max(0, LW() - W)), y: clamp(y - H * 0.46, 0, Math.max(0, LH() - H)) }; }
  function applyCam() {
    if (window.__nitiOverview && level) {
      // a check of the whole stage at once: fit all of it on the screen
      const s2 = Math.min(cw / LW(), (ch - 64) / LH());
      sc = s2; ox = (cw - LW() * s2) / 2; oy = Math.max(0, (ch - 64 - LH() * s2) / 2);
      return;
    }
    ox = baseOx - cam.x * sc; oy = baseOy - cam.y * sc - lift;
  }
  function heroPoint() {
    // where the camera looks: the puppets still in play (their middle), else the first one
    let n = 0, x = 0, y = 0;
    for (const p of world.puppets) if (p.mode === 'phys') { x += (p.x[I.LS] + p.x[I.RS] + p.x[I.LP] + p.x[I.RP]) / 4; y += (p.y[I.LS] + p.y[I.RS] + p.y[I.LP] + p.y[I.RP]) / 4; n++; }
    if (!n) { const p = world.puppets[0]; return [(p.x[I.LS] + p.x[I.RS]) / 2, (p.y[I.LS] + p.y[I.RP]) / 2]; }
    return [x / n, y / n];
  }
  function startIntro() {
    // the whole way at a glance: from the door back to the puppet, while the stage holds still
    const d = world.doors[0], h = heroPoint();
    const from = camFor(d.x, d.y - 40), to = camFor(h[0], h[1]);
    intro = { t: 0, from, to, hold: 0.7, dur: Math.min(3.2, 1.2 + Math.hypot(to.x - from.x, to.y - from.y) / 420) };
    cam.x = from.x; cam.y = from.y;
    state = 'intro';
  }
  function stepCam(dt) {
    if (!isBig()) { cam.x = 0; cam.y = 0; return; }
    if (state === 'intro' && intro) {
      intro.t += dt;
      const u = clamp((intro.t - intro.hold) / intro.dur, 0, 1), e = u * u * (3 - 2 * u);
      cam.x = intro.from.x + (intro.to.x - intro.from.x) * e; cam.y = intro.from.y + (intro.to.y - intro.from.y) * e;
      if (u >= 1) endIntro();
      return;
    }
    let tx, ty;
    if (state === 'rewind' && rewind) {
      const f = rewind.frames[rewind.k], q = torsoOf(f.pos, 0);
      tx = q[0]; ty = q[1];
    } else { const h = heroPoint(); tx = h[0]; ty = h[1]; }
    const want = camFor(tx, ty), k = 1 - Math.exp(-dt * 3.2);
    cam.x += (want.x - cam.x) * k; cam.y += (want.y - cam.y) * k;
  }
  function endIntro() {
    if (!intro) return;
    cam.x = intro.to.x; cam.y = intro.to.y; intro = null;
    if (state === 'intro') state = 'play';
    if (cameoNext) { cameoNext = false; startCameo(); }
  }

  // ---------- the puppeteer: at the start of a chapter his hand reaches into the stage, and a page of his diary shows ----------
  let cameo = null, cameoNext = false, diaryT = 0;
  let pages = store.get('pages', {});
  const chapterStart = (i) => i === 0 || LEVELS[i - 1].ch !== LEVELS[i].ch;
  function wantsCameo(i) { const lv = LEVELS[i]; return lv.ch >= 2 && chapterStart(i) && !pages[lv.ch] && !window.__nitiNoIntro; }
  function startCameo() {
    const chp = CHAPTERS[level.ch - 1];
    if (!chp || !chp.diary) return;
    pages[level.ch] = true; store.set('pages', pages);
    // in the last chapter the hand is on the stage itself: it comes down to take its bar
    const hr = (level.rigs || []).findIndex((r) => r.hand);
    const top = -oy / sc;
    // it reaches for the first puppet: down to just above her highest point (she may hang head down)
    const tgt = world.puppets[0];
    let py = Infinity;
    for (let i = 0; i < 13; i++) py = Math.min(py, tgt.y[i]);
    cameo = { t: 0, ch: level.ch, hand: hr >= 0 ? hr : null, dur: hr >= 0 ? 2.5 : 2.9, top, creaked: false,
      tx: (tgt.x[I.LS] + tgt.x[I.RS] + tgt.x[I.LP] + tgt.x[I.RP]) / 4, ty: Math.max(BAR + 30, py - 46), lift: 0, fear: 0 };
    if (cameo.hand != null) { const p = C.rigPos(level.rigs[hr], 0); cameo.lift0 = Math.max(0, p[1] - top + 70); cameo.lift = cameo.lift0; }
    state = 'cameo';
    showDiary(chp.diary, ROMAN[level.ch - 1]);
    Sound.motif(cameo.tx);
  }
  function stepCameo(dt) {
    const c = cameo;
    c.t += dt;
    if (c.hand != null) {
      const u = clamp(c.t / 1.1, 0, 1), e = 1 - Math.pow(1 - u, 3);
      c.lift = c.lift0 * (1 - e); c.fear = e;
    } else {
      const q = cameoPose(c);
      c.fear = q.fear;
      if (!c.creaked && c.t > 1.25) { c.creaked = true; Sound.creak(c.tx); }
    }
    if (c.t >= c.dur) endCameo();
  }
  // the reaching hand: down from beyond the top of the screen, a slow grasp above the puppet, and back up
  function cameoPose(c) {
    const t = c.t, y0 = c.top - 60;
    let y, curl, fear;
    if (t < 0.8) { const u = t / 0.8, e = 1 - Math.pow(1 - u, 3); y = y0 + (c.ty - y0) * e; curl = 0; fear = 0.4 * e; }
    else if (t < 2.0) { const u = (t - 0.8) / 1.2; y = c.ty + Math.sin(u * Math.PI) * 5; curl = u * u * (3 - 2 * u); fear = 0.4 + 0.6 * Math.min(1, u * 1.6); }
    else { const u = clamp((t - 2.0) / 0.9, 0, 1); y = c.ty + (y0 - c.ty) * u * u * u; curl = 1 - 0.5 * u; fear = 1 - u; }
    return { x: c.tx + Math.sin(t * 1.7) * 3, y, curl, fear };
  }
  function endCameo() {
    if (!cameo) return;
    cameo = null;
    if (state === 'cameo') state = 'play';
    diaryT = 1.8;
  }
  function showDiary(text, roman) {
    const el = $('diary');
    $('diary-page').textContent = 'From the puppeteer’s diary · ' + roman;
    $('diary-text').textContent = text;
    el.classList.remove('fade-out'); el.hidden = false;
    $('hint').classList.add('fade-out');
    diaryT = 0;
  }
  function hideDiary(now) {
    const el = $('diary');
    diaryT = 0;
    if (el.hidden) return;
    if (now) { el.hidden = true; return; }
    el.classList.add('fade-out');
    setTimeout(() => { if (el.classList.contains('fade-out')) el.hidden = true; }, 600);
    if (!(idx < 2 && firstCut)) $('hint').classList.remove('fade-out');
  }
  window.addEventListener('resize', resize);

  // ---------- game state ----------
  let idx = 0, level = null, world = null;
  let state = 'play';
  let firstCut = false, lostTimer = 0, wonTimer = 0, greyNudge = 0;
  let clock = 0, timeScale = 1, slowT = 0, doorBoost = 0;
  const fx = [];
  const trails = new Map();

  const starSvg = (on) => '<svg viewBox="0 0 24 24" class="' + (on ? 'on' : '') + '" aria-hidden="true"><path fill="currentColor" d="M12 1.5c.6 5.5 5 9.9 10.5 10.5-5.5.6-9.9 5-10.5 10.5C11.4 17 7 12.6 1.5 12 7 11.4 11.4 7 12 1.5z"/></svg>';
  function starsHTML(n, of) { let s = ''; for (let i = 0; i < of; i++) s += starSvg(i < n); return s; }

  // ---------- attempts: recording, rewind, ghost of the previous try ----------
  const MODE = { phys: 0, save: 1, gone: 2, lost: 3, cannon: 4 };
  const HOOKST = { ready: 0, holding: 1, spent: 2 };
  const REC_EVERY = 2, REC_MAX = 1800; // a frame every 2 physics steps (60 per second), up to 30 s
  let rec = null, ghost = null, rewind = null, fails = 0;

  function snap(w) {
    const n = w.puppets.length, pos = new Float32Array(n * 26), meta = new Float32Array(n * 2);
    for (let k = 0; k < n; k++) {
      const p = w.puppets[k];
      for (let i = 0; i < 13; i++) { pos[k * 26 + i * 2] = p.x[i]; pos[k * 26 + i * 2 + 1] = p.y[i]; }
      // a broken puppet is gone from the stage: the way back finds her whole again from the moment before
      meta[k * 2] = p.alpha; meta[k * 2 + 1] = p.broken ? 2 : MODE[p.mode] || 0;
    }
    const alive = new Uint8Array(w.strings.length);
    for (let i = 0; i < w.strings.length; i++) alive[i] = w.strings[i].alive ? 1 : 0;
    const hooks = new Uint8Array(w.hooks.length);
    for (let i = 0; i < w.hooks.length; i++) hooks[i] = HOOKST[w.hooks[i].state];
    const sparks = new Uint8Array(w.sparks.length);
    for (let i = 0; i < w.sparks.length; i++) sparks[i] = w.sparks[i].taken ? 1 : 0;
    const wts = new Float32Array(w.weights.length * 3);
    for (let i = 0; i < w.weights.length; i++) { const q = w.weights[i]; wts[i * 3] = q.x; wts[i * 3 + 1] = q.y; wts[i * 3 + 2] = q.gone ? 1 : 0; }
    const pk = new Float32Array(w.planks.length * 4);
    for (let i = 0; i < w.planks.length; i++) { const b = w.planks[i]; pk[i * 4] = b.ax; pk[i * 4 + 1] = b.ay; pk[i * 4 + 2] = b.bx; pk[i * 4 + 3] = b.by; }
    let pls = null;
    if (w.hasPlates || w.movers.length) {
      pls = new Float32Array(w.platforms.length * 7);
      w.platforms.forEach((q, i) => { pls.set([q.x1, q.y1, q.x2, q.y2, q.off ? 1 : 0, q.pressed ? 1 : 0, q.openT], i * 7); });
    }
    const hd = w.handles.length ? Float32Array.from(w.handles.map((h) => h.pull)) : null;
    const cn = w.cannons.length ? Float32Array.from(w.cannons.map((c) => c.ang)) : null;
    const fo = w.fans.length ? Uint8Array.from(w.fans.map((f) => (f.on ? 1 : 0))) : null;
    const hp = w.harps.length ? Float32Array.from(w.harps.map((h) => h.depth)) : null;
    const cx = w.cars ? Float32Array.from(w.rigs.map((r) => (r.t === 'car' ? r.x : 0))) : null;
    // the new things: skittles, how far each little curtain is drawn, which hoops are lit, what each sandbag weighs
    const pn = w.pins.length ? Float32Array.from(w.pins.flatMap((q) => [q.ax, q.ay, q.bx, q.by])) : null;
    const cg = w.curtains.length ? Float32Array.from(w.curtains.map((c) => c.g)) : null;
    const ho = w.hoops.length ? Uint8Array.from(w.hoops.map((h) => (h.done ? 1 : 0))) : null;
    const wm = w.weights.some((q) => q.sand) ? Float32Array.from(w.weights.map((q) => q.m)) : null;
    return { t: w.t, pos, meta, alive, hooks, sparks, wts, pk, pls, hd, cn, fo, hp, cx, pn, cg, ho, wm };
  }
  // static description of a string, enough to redraw it from any recorded frame
  function stringInfo(s, w) {
    return { kind: s.kind, id: s.id, A: s.A, B: s.B, K: s.K, K2: s.K2, span: s.span || 0, wrap: s.wrap, len: s.len0 != null ? s.len0 : s.len, handle: s.handle, elastic: !!s.elastic, cable: !!s.cable && s.hT == null, hT: s.hT, h0: s.h0 || 0,
      rig: s.rig, dx: s.rdx, dy: s.rdy, ang: s.ang, ax0: s.A.x, ay0: s.A.y, t0: s.rig != null && w ? w.rigT0[s.rig] : 0 };
  }
  // where a string's fixed end was at a recorded moment (anchors on a rig move with time)
  function anchorAt(si, t, f) {
    const cr = si.rig != null && world.rigs ? world.rigs[si.rig] : null;
    // a carriage in hand was wherever the hand had led it at that moment
    if (cr && cr.t === 'car') return [(f && f.cx ? f.cx[si.rig] : cr.x0) + (si.dx || 0), (cr.y != null ? cr.y : BAR) + (si.dy || 0)];
    if (si.rig != null && level.rigs && level.rigs[si.rig]) return C.rigAnchor(level.rigs[si.rig], si, si.t0 ? Math.max(0, t - si.t0) : t);
    return [si.ax0, si.ay0];
  }
  function endAt(f, e, si) {
    if (e.t === 'k') { const o = e.id * 4; return [f.pk[o] + (f.pk[o + 2] - f.pk[o]) * e.u, f.pk[o + 1] + (f.pk[o + 3] - f.pk[o + 1]) * e.u]; }
    if (e.t === 'a') return si ? anchorAt(si, f.t, f) : [e.x, e.y];
    if (e.t === 'p') { const o = e.id * 26 + e.part * 2; return [f.pos[o], f.pos[o + 1]]; }
    return [f.wts[e.id * 3], f.wts[e.id * 3 + 1]];
  }
  function snapPath(si, f) {
    const a = endAt(f, si.A, si), b = endAt(f, si.B, si);
    if (si.kind === 'pulley') return ropeOver(a, b, si.K, si.span > 1 ? si.K2 : null, si.wrap);
    let len = si.len;
    if (si.handle != null && f.hd) for (let k = 0; k < world.handles.length; k++) if (world.handles[k].strings.indexOf(si.id) >= 0) len -= f.hd[k];
    return pathFrom(a[0], a[1], b[0], b[1], Math.max(12, len));
  }
  // a rope over its wheel(s) as drawn: up to the side of the first wheel, over the top, down from the side of the last
  const WHEEL_R = 8;
  // a rope over one wheel or two, drawn the way a real one lies: up to the wheel along a tangent, round the top of it
  // (and across to the second wheel), down along a tangent to the other end. dir: +1 when it runs over the top from left
  // to right. It never flips from one side of a wheel to the other as the ends swing about.
  function ropeOver(a, b, K, K2, dir) {
    const r = WHEEL_R, c1 = [K.x, K.y + r], two = !!K2 && (Math.abs(K2.x - K.x) > 0.5 || Math.abs(K2.y - K.y) > 0.5);
    const c2 = two ? [K2.x, K2.y + r] : c1;
    if (!dir) dir = two ? (K2.x >= K.x ? 1 : -1) : a[0] <= K.x ? 1 : -1;
    const pts = [a];
    // the tangent point where a rope from p meets circle c and then runs round it in direction dir (or, for an exit,
    // leaves it running toward p)
    const tangent = (c, p, exit) => {
      const dx = p[0] - c[0], dy = p[1] - c[1], d = Math.hypot(dx, dy), th = Math.atan2(dy, dx);
      if (d <= r + 0.01) return th;
      const al = Math.acos(r / d);
      for (const cand of [th + al, th - al]) {
        const tx = c[0] + Math.cos(cand) * r, ty = c[1] + Math.sin(cand) * r, rx = -Math.sin(cand) * dir, ry = Math.cos(cand) * dir;
        const vx = exit ? p[0] - tx : tx - p[0], vy = exit ? p[1] - ty : ty - p[1];
        if (vx * rx + vy * ry > 0) return cand;
      }
      return th;
    };
    const arc = (c, from, to) => {
      if (dir > 0) { while (to < from) to += PI2; while (to - from > PI2) to -= PI2; } else { while (to > from) to -= PI2; while (from - to > PI2) to += PI2; }
      const n = Math.max(2, Math.ceil(Math.abs(to - from) / 0.25));
      for (let k = 0; k <= n; k++) { const t = from + ((to - from) * k) / n; pts.push([c[0] + Math.cos(t) * r, c[1] + Math.sin(t) * r]); }
    };
    if (!two) arc(c1, tangent(c1, a, false), tangent(c1, b, true));
    else {
      // the straight run between the wheels touches both on the side the rope goes over
      const ux = c2[0] - c1[0], uy = c2[1] - c1[1], L = Math.hypot(ux, uy) || 1, tn = Math.atan2((-dir * ux) / L, (dir * uy) / L);
      arc(c1, tangent(c1, a, false), tn);
      arc(c2, tn, tangent(c2, b, true));
    }
    pts.push(b);
    return pts;
  }
  function torsoOf(pos, k) {
    const o = k * 26;
    return [(pos[o + I.LS * 2] + pos[o + I.RS * 2] + pos[o + I.LP * 2] + pos[o + I.RP * 2]) / 4,
      (pos[o + I.LS * 2 + 1] + pos[o + I.RS * 2 + 1] + pos[o + I.LP * 2 + 1] + pos[o + I.RP * 2 + 1]) / 4];
  }
  function markCut(r, w, s, x, y) {
    if (!r) return;
    const p = s.pup >= 0 ? w.puppets[s.pup] : null;
    const c = p ? [(p.x[I.LS] + p.x[I.RS] + p.x[I.LP] + p.x[I.RP]) / 4, (p.y[I.LS] + p.y[I.RS] + p.y[I.LP] + p.y[I.RP]) / 4] : [x, y];
    r.marks.push({ t: w.t, x, y, pup: s.pup, cx: c[0], cy: c[1], sid: s.id });
  }
  function makeGhost(r, w, kind) {
    if (!r || r.frames.length < 3 || !r.marks.length) return null;
    const strings = w.strings.map((s) => stringInfo(s, w));
    const n = r.frames[0].meta.length / 2, paths = [];
    for (let k = 0; k < n; k++) {
      const pts = [];
      let lastPt = null;
      for (const f of r.frames) {
        if (f.meta[k * 2 + 1] !== 0) continue;
        const q = torsoOf(f.pos, k);
        if (!lastPt || Math.abs(q[0] - lastPt[0]) + Math.abs(q[1] - lastPt[1]) > 2.5) { pts.push(q); lastPt = q; }
      }
      paths.push(pts);
    }
    return { kind, frames: r.frames, marks: r.marks, strings, paths, T: r.frames[r.frames.length - 1].t };
  }
  // where a hand takes hold of a ring or a gold string for an action, and where it draws it to ('let go': lift)
  function grabMark(w, id) {
    let m = /^r(\d+)=(-?[\d.]+)$/.exec(id);
    if (m) {
      const h = w.handles[+m[1]];
      if (!h) return null;
      let to = h.notches[0];
      for (const n of h.notches) if (Math.abs(n - +m[2]) < Math.abs(to - +m[2])) to = n;
      if (turned(h)) { const a = knobOf(h, h.pull), b = knobOf(h, to); return { x: a[0], y: a[1], cx: a[0], cy: a[1], tx: b[0], ty: b[1], drag: true }; }
      return { x: h.x, y: h.y + h.pull, cx: h.x, cy: h.y + h.pull, tx: h.x, ty: h.y + to, drag: true };
    }
    m = /^c(\d+)=(-?[\d.]+)$/.exec(id);
    if (m) {
      const r = w.rigs[+m[1]];
      if (!r || r.t !== 'car') return null;
      const marks = r.notches || [r.x0], y = (r.y != null ? r.y : BAR) + CAR_RING;
      let to = marks[0];
      for (const n of marks) if (Math.abs(n - +m[2]) < Math.abs(to - +m[2])) to = n;
      return { x: r.x, y, cx: r.x, cy: y, tx: to, ty: y, drag: true };
    }
    m = /^g(\d+)(?:=(-?[\d.]+)|(!))$/.exec(id);
    if (m) {
      const h = w.harps[+m[1]];
      if (!h) return null;
      const mid = (d) => { const p = C.harpPts(h, d); return h.kind === 'ledge' ? [(p[0][0] + p[1][0]) / 2, (p[0][1] + p[1][1]) / 2] : p[1]; };
      if (m[3]) { const p = mid(h.target); return { x: p[0], y: p[1], cx: p[0], cy: p[1], lift: true }; }
      let to = 0;
      for (const n of h.d) if (Math.abs(n - +m[2]) < Math.abs(to - +m[2])) to = n;
      const a = mid(h.depth), b = mid(to);
      return { x: a[0], y: a[1], cx: a[0], cy: a[1], tx: b[0], ty: b[1], drag: true };
    }
    return null;
  }
  // plays the verified solution offline and turns it into a ghost the player can follow
  function solutionGhost() {
    const w = new C.World(level, { cosmetic: false });
    const r = { frames: [snap(w)], marks: [] };
    const acts = level.solution.map((a) => ({ t: a[0], ids: a[1], done: false }));
    let tail = 0;
    while (w.t < 18) {
      for (const a of acts) {
        if (a.done || w.t < a.t) continue;
        a.done = true;
        for (const id of a.ids) {
          if (id === 'm') {
            // the puppeteer's thread: the mark goes on it, above the hand
            if (!w.master || !w.master.alive) continue;
            const ln = w.masterLine();
            r.marks.push({ t: w.t, x: ln[0], y: ln[3] - 30, pup: -1, cx: ln[0], cy: ln[3] - 30, sid: -1 });
            w.cutMaster();
            continue;
          }
          // a hand on a ring or a gold string: the hint shows the finger taking hold and drawing it
          if (typeof id === 'string' && /^[ragc]\d/.test(id)) {
            const g = grabMark(w, id);
            if (g) r.marks.push(Object.assign({ t: w.t, pup: -1, sid: -1 }, g));
            w.cutAction(id);
            continue;
          }
          const sid = typeof id === 'string' ? (w.hooks[+id.slice(1)] || { sid: -1 }).sid : id;
          const s = w.strings[sid];
          if (!s || !s.alive) continue;
          const pts = w.stringPath(s, 18), m = pts[9];
          markCut(r, w, s, m[0], m[1]);
          w.cutString(sid);
        }
      }
      w.step();
      if (w.n % REC_EVERY === 0) r.frames.push(snap(w));
      if (w.status === 'lost') break;
      if (acts.every((a) => a.done) && w.allSafe() && ++tail > 60) break;
    }
    w.events.length = 0;
    return makeGhost(r, w, 'hint');
  }

  function startRewind() {
    if (state === 'rewind') return;
    if (!rec || rec.frames.length < 3 || reduced) { finishRewind(); return; }
    const T = rec.frames[rec.frames.length - 1].t;
    const dur = clamp(0.35 + T * 0.1, 0.55, 1.2);
    rewind = { frames: rec.frames, u: 0, dur, k: rec.frames.length - 1, alive: rec.frames[rec.frames.length - 1].alive };
    for (const f of fx) if (f.kind === 'shard') { f.bx = f.x; f.by = f.y; f.brot = f.rot; f.life = f.max = 99; }
    state = 'rewind';
    $('result').hidden = true;
    liftTo = 0;
    $('btn-hint').hidden = true;
    Sound.rewind(dur);
  }
  function stepRewind(dt) {
    const rw = rewind;
    rw.u = Math.min(1, rw.u + dt / rw.dur);
    const e = rw.u < 0.5 ? 2 * rw.u * rw.u : 1 - Math.pow(-2 * rw.u + 2, 2) / 2;
    const k = Math.round((1 - e) * (rw.frames.length - 1));
    const f = rw.frames[k];
    // strings that come back to life on the way back sing a reversed note
    for (let i = 0; i < f.alive.length; i++) {
      if (f.alive[i] && !(rw.alive[i] === 1)) {
        const s = world.strings[i];
        if (s) Sound.unpluckHz(stringHz(level, s), s.ax != null ? s.ax : W / 2);
      }
    }
    rw.alive = f.alive; rw.k = k;
    if (rw.u >= 1) finishRewind();
  }
  function finishRewind() {
    const prev = rec, prevWorld = world;
    rewind = null;
    load(idx, { again: true });
    // a hint ghost stays until the level is solved; otherwise the try we just watched becomes the ghost
    if (!(ghost && ghost.kind === 'hint') && prev && prev.marks.length) ghost = makeGhost(prev, prevWorld, 'try');
  }
  function fail() {
    fails += 1;
    if (fails >= 3 && !(ghost && ghost.kind === 'hint')) $('btn-hint').hidden = false;
  }

  function load(i, opts) {
    const again = !!(opts && opts.again), inAct = !!(opts && opts.act);
    // a level picked while the curtain is down takes the stage at once
    if (act && !inAct) endAct();
    const ni = ((i % LEVELS.length) + LEVELS.length) % LEVELS.length;
    if (!again) { ghost = null; if (ni !== idx) fails = 0; }
    idx = ni;
    level = LEVELS[idx];
    world = new C.World(level);
    Sound.drone(keyOf(level));
    rec = { frames: [snap(world)], marks: [] };
    rewind = null;
    state = 'play'; firstCut = false; lostTimer = 0; wonTimer = 0; slowT = 0; timeScale = 1; doorBoost = 0; greyNudge = 0;
    fx.length = 0;
    spots.length = 0;
    wingRip.length = 0;
    tautMem.clear();
    winK = 0;
    if (firstOpenDone) { drapeT = -1; drapeClose = false; }
    if (!again) lightsUp(!firstOpenDone ? 2.1 : 0.6);
    if (!firstOpenDone && !reduced && !window.__nitiNoIntro) drapeT = clock;
    firstOpenDone = true;
    intro = null; cam.x = 0; cam.y = 0; lift = liftTo = 0;
    cameo = null; cameoNext = false;
    hideDiary(true);
    const meet = !again && wantsCameo(idx);
    if (isBig()) {
      if (!again && !window.__nitiNoIntro) { startIntro(); cameoNext = meet; }
      else { const h = heroPoint(), c = camFor(h[0], h[1]); cam.x = c.x; cam.y = c.y; }
    }
    // behind the curtain the new stage waits, still, until it opens
    if (inAct && act) { act.resume = state; act.meet = meet && !isBig(); state = 'act'; }
    $('btn-hint').hidden = !(fails >= 3 && !(ghost && ghost.kind === 'hint'));
    $('lvl-num').textContent = String(idx + 1).padStart(2, '0');
    $('lvl-name').textContent = level.name;
    fitName();
    $('hud-stars').innerHTML = starsHTML(0, level.sparks.length);
    $('hud-stars').setAttribute('aria-label', 'Sparks: 0 of ' + level.sparks.length);
    const hint = $('hint');
    hint.textContent = ghost && ghost.kind === 'hint' ? 'Cut along with the shadow' : (level.hint || '');
    hint.classList.remove('fade-out', 'said');
    $('title').hidden = idx !== 0 || again;
    $('title').classList.remove('fade-out');
    $('result').hidden = true;
    $('btn-restart').classList.remove('nudge');
    store.set('last', idx);
    // the links of the buttons show for a moment as the level opens (shorter on a retry)
    linkT = clock; linkHold = again ? 0.5 : 1.4;
    if (meet && !isBig() && !inAct) { applyCam(); startCameo(); }
    // the diary will take the place of the stage direction as the curtain opens: keep the direction out of sight till then
    if (meet && inAct) hint.classList.add('fade-out');
  }

  // ---------- between the chapters the curtain comes down; the next act is named on it, and it opens on the new stage ----------
  const ACT_WORDS = ['One', 'Two', 'Three', 'Four', 'Five', 'Six', 'Seven', 'Eight', 'Nine', 'Ten'];
  const ACT_CLOSE = 0.95, ACT_OPEN = 1.35;
  let act = null;
  function startAct(i) {
    const lv = LEVELS[i];
    // the first time an act is named it is held a little longer
    act = { i, t: 0, closed: false, opening: -1, began: false, hold: pages[lv.ch] ? 0.9 : 1.6, meet: false, resume: null };
    state = 'act';
    $('result').hidden = true;
    $('hint').classList.add('fade-out');
    document.body.classList.add('act-on');
    $('act-num').textContent = 'Act ' + ACT_WORDS[lv.ch - 1];
    $('act-name').textContent = CHAPTERS[lv.ch - 1].name;
    const el = $('act');
    el.classList.remove('on'); el.hidden = false;
    Sound.curtain(false);
  }
  function stepAct(dt) {
    const a = act;
    a.t += dt;
    if (!a.closed && a.t >= ACT_CLOSE) {
      a.closed = true;
      load(a.i, { act: true });
      $('act').classList.add('on');
      Sound.musicBox(keyOf(LEVELS[a.i]).arp);
    }
    if (a.closed && a.opening < 0 && a.t >= ACT_CLOSE + a.hold) actOpen();
    // the play goes on once the curtain is half open: the puppeteer looks in while it is still drawing aside
    if (a.opening >= 0 && !a.began && a.t - a.opening >= ACT_OPEN * 0.55) actBegin();
    if (a.opening >= 0 && a.t - a.opening >= ACT_OPEN) endAct();
  }
  function actOpen() {
    const a = act;
    a.opening = a.t;
    $('act').classList.remove('on');
    lightsUp(1.2);
    Sound.curtain(true);
    Sound.lights();
  }
  function actBegin() {
    const a = act;
    a.began = true;
    document.body.classList.remove('act-on');
    if (state === 'act') state = a.resume || 'play';
    if (a.meet) { applyCam(); startCameo(); }
  }
  function endAct() {
    if (!act) return;
    if (!act.began) { if (act.closed) actBegin(); else { act = null; document.body.classList.remove('act-on'); } }
    act = null;
    const el = $('act');
    el.classList.remove('on'); el.hidden = true;
  }
  // a tap hurries the curtain: no waiting on the name, and the play starts as soon as the stage shows
  function skipAct() {
    const a = act;
    if (!a) return;
    if (!a.closed) a.hold = 0.12;
    else if (a.opening < 0) actOpen();
    else if (!a.began) actBegin();
  }
  function drawAct() {
    const a = act;
    if (!a) return;
    // the cloth eases itself, and its top meets a little early: the hem comes after it and must be closed when the
    // stage changes behind it
    let e;
    if (!a.closed) e = 1 - clamp(a.t / (ACT_CLOSE * 0.78), 0, 1);
    else if (a.opening < 0) e = 0;
    else e = clamp((a.t - a.opening) / ACT_OPEN, 0, 1);
    wantDrape(e);
  }

  function onFirstCut() {
    if (firstCut) return;
    firstCut = true;
    hideDiary(false);
    $('title').classList.add('fade-out');
    if (idx < 2) $('hint').classList.add('fade-out');
  }

  function next() {
    if (idx === LEVELS.length - 1) { openMenu(); return; }
    if (LEVELS[idx + 1].ch !== level.ch && !reduced && !window.__nitiNoIntro) { startAct(idx + 1); return; }
    load(idx + 1);
  }

  // a long name keeps to one line above the bar: its letters close up a little, then the type steps down a size
  function fitName() {
    const el = $('lvl-name'), st = el.style;
    st.letterSpacing = st.paddingLeft = st.fontSize = st.whiteSpace = '';
    const room = el.parentElement.clientWidth;
    if (!room || el.getBoundingClientRect().width <= room) return;
    for (const [ls, fs] of [[0.3, 15], [0.24, 15], [0.24, 14], [0.2, 13.5], [0.16, 13], [0.14, 12]]) {
      st.letterSpacing = st.paddingLeft = ls + 'em'; st.fontSize = fs + 'px';
      if (el.getBoundingClientRect().width <= room) return;
    }
    st.whiteSpace = 'normal';
  }
  if (document.fonts && document.fonts.ready) document.fonts.ready.then(() => { if (level) fitName(); });

  // a word about what went wrong takes the place of the stage direction at the foot of the stage, where the words live;
  // the direction comes back with the next try
  function toast(text) {
    const h = $('hint');
    h.classList.remove('fade-out');
    h.classList.add('said');
    h.textContent = text;
  }

  // numbers in words, as a book would say them
  const NUM = ['', 'one', 'two', 'three', 'four', 'five', 'six', 'seven', 'eight', 'nine', 'ten'];
  const plural = (n, one, many) => (n === 1 ? one : many);
  const said = (n) => (n <= 10 ? NUM[n] : String(n));
  function cutsWords(n) {
    if (n <= 0) return 'no cuts';
    return said(n) + ' ' + plural(n, 'cut', 'cuts');
  }
  function sparksWords(got, of) {
    if (got >= of) return of === 1 ? 'the spark' : 'all sparks';
    if (got <= 0) return 'no sparks';
    return said(got) + ' ' + plural(got, 'spark', 'sparks') + ' of ' + said(of);
  }
  const RES_TOP = 56;
  function showResult() {
    const got = world.sparks.filter((s) => s.taken).length, of = world.sparks.length;
    const prev = best[level.id];
    if (prev == null || got > prev) { best[level.id] = got; store.set('best', best); }
    Sound.arp(keyOf(level).arp);
    $('res-title').textContent = 'Free';
    $('res-stars').innerHTML = starsHTML(got, of);
    const meta = sparksWords(got, of) + ' · ' + cutsWords(world.cuts);
    $('res-meta').textContent = meta[0].toUpperCase() + meta.slice(1);
    $('btn-next').textContent = idx === LEVELS.length - 1 ? 'Levels' : 'Next';
    const nFree = LEVELS.reduce((n, lv) => n + (best[lv.id] != null ? lv.puppets.length : 0), 0);
    $('res-freed').textContent = 'In the World of the Free: ' + nFree + (seen[level.id] ? '' : ' · see the programme');
    const rd = $('res-diary');
    rd.hidden = true;
    if (idx === 0) {
      // the first escape: someone noticed
      $('res-diary-page').textContent = 'From the puppeteer’s diary · I'; $('res-diary-page').hidden = false;
      $('res-diary-text').textContent = CHAPTERS[0].diary; rd.hidden = false;
    }
    if (idx === LEVELS.length - 1 && LEVELS[idx].id === 'hd20') {
      // the very last level: the puppeteer's own thread is cut, and the curtain comes down
      if (!reduced) { drapeT = clock; drapeClose = true; }
      $('res-title').textContent = 'All Free';
      $('res-meta').textContent = 'The last thread is cut';
      $('res-freed').textContent = 'Thank you for playing · in the World of the Free: ' + nFree;
      $('res-diary-page').hidden = true;
      $('res-diary-text').textContent = 'But someone holds the puppeteer’s strings, too.'; rd.hidden = false;
    }
    // the stage direction steps aside for the result
    $('hint').classList.add('fade-out');
    $('result').hidden = false;
    liftTo = resultLift();
  }
  // how far the stage must step up so that no door stands under the words of the result: every door on the screen, with
  // its ledge, goes clear above the title, but none goes up past the batten. 0 when the doors are already clear
  function resultLift() {
    const el = $('result');
    if (el.hidden) return 0;
    const words = ch - el.offsetHeight + RES_TOP - 18, flies = baseOy + (BAR + 18) * sc, y0 = baseOy - cam.y * sc;
    let need = 0, room = Infinity;
    for (const d of world.doors) {
      const yt = (d.y - d.h) * sc + y0, yb = (d.y + 2 * C.PLAT_R + 2) * sc + y0, xl = (d.x - d.w / 2) * sc + ox, xr = (d.x + d.w / 2) * sc + ox;
      if (xr < 0 || xl > cw || yb < 0 || yt > ch) continue;
      need = Math.max(need, yb - words);
      room = Math.min(room, yt - flies);
    }
    return Math.round(clamp(need, 0, Math.max(0, room)));
  }

  // ---------- world events -> sound + effects ----------
  function handleEvents() {
    const evs = world.events;
    if (!evs.length) return;
    for (const ev of evs) {
      switch (ev.type) {
        case 'cut':
          if (world.strings[ev.id]) Sound.pluckHz(stringHz(level, world.strings[ev.id]), ev.x); else Sound.pluck(ev.len, ev.x);
          burst(ev.x, ev.y, 6, COL.thread, 70, 0.4, 1.5, 0);
          if (world.strings[ev.id]) glintSiblings(world.strings[ev.id]);
          if (world.strings[ev.id]) markCut(rec, world, world.strings[ev.id], ev.x, ev.y);
          buzz(8);
          break;
        case 'spark': {
          Sound.chime(ev.n);
          buzz(5);
          burst(ev.x, ev.y, 12, COL.ink, 120, 0.6, 1.6, 0);
          fx.push({ kind: 'ring', x: ev.x, y: ev.y, life: 0.55, max: 0.55, r0: 5, r1: 30, color: COL.ink });
          const of = level.sparks.length;
          $('hud-stars').innerHTML = starsHTML(ev.n, of);
          $('hud-stars').setAttribute('aria-label', 'Sparks: ' + ev.n + ' of ' + of);
          break;
        }
        case 'impact': {
          const hp = ev.pl != null && ev.pl >= 0 && world.platforms[ev.pl] && world.platforms[ev.pl].harp != null ? world.harps[world.platforms[ev.pl].harp] : null;
          // landing on a gold string: it gives and sings instead of thudding
          if (hp && hp.kind !== 'ledge') { Sound.pluckHz(harpHz(hp) / 2, ev.x, 0.32); if (ev.v > 650) buzz(8); break; }
          Sound.thud(ev.v, ev.x);
          if (ev.weight != null) { kick(ev); squash.set(ev.weight, { t: clock, k: clamp(ev.v / 2200, 0.08, 0.26) }); } else dust(ev.x, ev.y, ev.v);
          if (ev.v > 650) buzz(12);
          break;
        }
        case 'notch':
          Sound.tick(world.harps[ev.id] ? world.harps[ev.id].x1 : null);
          buzz(3);
          break;
        case 'pluck': {
          const h = world.harps[ev.id];
          Sound.pluckHz(harpHz(h), (h.x1 + h.x2) / 2);
          break;
        }
        case 'loose': {
          const h = world.harps[ev.id];
          Sound.pluckHz(harpHz(h) * (1 + ev.d / 120), (h.x1 + h.x2) / 2);
          buzz(10);
          break;
        }
        case 'twang': {
          const h = world.harps[ev.id];
          fx.push({ kind: 'ring', x: ev.x, y: ev.y, life: 0.35, max: 0.35, r0: 4, r1: 18, color: COL.gold });
          break;
        }
        case 'bounce':
          Sound.boing(ev.x);
          break;
        case 'press': {
          Sound.tink(ev.x); Sound.tick(ev.x);
          fx.push({ kind: 'ring', x: ev.x, y: ev.y, life: 0.4, max: 0.4, r0: 6, r1: 24, color: COL.ink });
          // the click sparks off both ends of the pane, out and away from its face: clear of whatever came down on it
          const pl = world.platforms[ev.pl];
          if (pl) {
            const fxn = pl.nx * pl.face, fyn = pl.ny * pl.face, ux = (pl.x2 - pl.x1) / pl.L, uy = (pl.y2 - pl.y1) / pl.L, o = C.PLAT_R - 1.4;
            for (let k = 0; k < 8; k++) {
              const s = k % 2 ? 1 : -1, ex = s > 0 ? pl.x2 : pl.x1, ey = s > 0 ? pl.y2 : pl.y1, a = 0.25 + 0.9 * Math.random(), v = 60 + Math.random() * 80;
              const dx = ux * s * Math.cos(a) + fxn * Math.sin(a), dy = uy * s * Math.cos(a) + fyn * Math.sin(a);
              fx.push({ kind: 'dot', x: ex + ux * s * 2 + fxn * o, y: ey + uy * s * 2 + fyn * o, vx: dx * v, vy: dy * v, life: 0.45, max: 0.45, size: 1 + Math.random() * 0.9, color: COL.ink, grav: 260 });
            }
          }
          buzz(6);
          break;
        }
        case 'hoop': {
          const h = world.hoops[ev.id];
          Sound.hoop(ev.x);
          if (h) {
            fx.push({ kind: 'ring', x: h.x, y: h.y, life: 0.5, max: 0.5, r0: h.r * 0.5, r1: h.r * 1.5, color: COL.ink });
            burst(h.x, h.y, 10, COL.ink, 110, 0.5, 1.4, 0);
          }
          buzz(8);
          break;
        }
        case 'grip':
          Sound.clasp(ev.x);
          fx.push({ kind: 'ring', x: ev.x, y: ev.y, life: 0.35, max: 0.35, r0: 3, r1: 14, color: COL.ink });
          buzz(6);
          break;
        case 'letgo':
          Sound.clasp(ev.x, 0.45);
          break;
        case 'wing': {
          // out behind one wing, in from behind the other: both hems stir, and her spot goes round with her rather than
          // sweep across the stage
          const xo = ev.side === 'l' ? 0 : W, xi = ev.side === 'l' ? W : 0, dx = (ev.side === 'l' ? 1 : -1) * (W + 32);
          Sound.whoosh(xo, xi);
          wingRip.push({ side: ev.side, y: ev.y, t: clock }, { side: ev.side === 'l' ? 'r' : 'l', y: ev.y, t: clock + 0.06 });
          for (const id of ev.ids || []) if (spots[id]) spots[id].x += dx;
          buzz(4);
          break;
        }
        case 'knock':
          Sound.knock(ev.x);
          buzz(3);
          break;
        case 'pinfall':
          Sound.clack(ev.x);
          dust(ev.x, ev.y, 380);
          break;
        case 'leak': {
          // the plug drops out of the bag
          const w = world.weights[ev.weight];
          Sound.pop(ev.x);
          if (w) fx.push({ kind: 'dot', x: w.x, y: w.y + w.r + 1.5, vx: (Math.random() - 0.5) * 30, vy: 20, life: 0.5, max: 0.5, size: 1.6, color: COL.light, grav: 600 });
          break;
        }
        case 'emptied':
          Sound.tick(ev.x);
          break;
        case 'gate':
          Sound.thud(260, ev.x);
          break;
        case 'master':
          // the last thread: everything lets go at once, and the stage direction leaves the stage to it
          $('hint').classList.add('fade-out');
          Sound.snap(ev.x, null);
          burst(ev.x, ev.y, 18, COL.thread, 140, 0.7, 1.8, 0);
          fx.push({ kind: 'ring', x: ev.x, y: ev.y, life: 0.7, max: 0.7, r0: 8, r1: 60, color: COL.ink });
          if (!reduced) slowT = 0.8;
          buzz(24);
          break;
        case 'clink':
          if (world.t - (world.lastClink || -9) > 0.3) {
            world.lastClink = world.t;
            Sound.tink(ev.x);
            fx.push({ kind: 'ring', x: ev.x, y: ev.y, life: 0.3, max: 0.3, r0: 3, r1: 11, color: COL.cable });
            buzz(4);
          }
          break;
        case 'harden': {
          // the grey has reached her: this string is a cable now
          Sound.tink(ev.x);
          fx.push({ kind: 'ring', x: ev.x, y: ev.y, life: 0.45, max: 0.45, r0: 3, r1: 14, color: COL.cable });
          // nothing red left to cut: in a moment, point at the restart button
          if (!world.strings.some((q) => q.alive && !q.cable && world.stringActive(q))) greyNudge = 2.5;
          break;
        }
        case 'yank':
          Sound.tug(ev.x);
          break;
        case 'rope':
          Sound.creak(ev.x);
          break;
        case 'valve':
          Sound.creak(ev.x);
          break;
        case 'mark':
          Sound.tick(ev.x);
          buzz(3);
          break;
        case 'splash': {
          const q = world.poolAt(ev.x, ev.y + 2);
          if (q) stirWater(q, ev.x, clamp(ev.v / 170, 0.8, 5.5), 2);
          Sound.splash(ev.v, ev.x);
          // drops thrown up, and a few bubbles going up under the surface
          const n = Math.round(clamp(ev.v / 80, 3, 12));
          for (let k = 0; k < n; k++) {
            const a = -Math.PI / 2 + (Math.random() - 0.5) * 1.5, v = 50 + Math.random() * clamp(ev.v * 0.3, 50, 230);
            fx.push({ kind: 'dot', x: ev.x + (Math.random() - 0.5) * 12, y: ev.y - 1, vx: Math.cos(a) * v, vy: Math.sin(a) * v, life: 0.5, max: 0.5, size: 0.8 + Math.random(), color: WATER_HI, grav: 900 });
          }
          if (q) for (let k = 0; k < 4; k++) fx.push({ kind: 'bubble', x: ev.x + (Math.random() - 0.5) * 22, y: Math.min(q.bottom - 6, ev.y + 16 + Math.random() * 34), vx: (Math.random() - 0.5) * 8, vy: -26 - Math.random() * 26, life: 0.9, max: 0.9, size: 1.3 + Math.random() * 1.5, color: WATER_HI, top: q });
          buzz(6);
          break;
        }
        case 'fan':
          Sound.tug(ev.x);
          break;
        case 'load':
          Sound.thud(220, ev.x);
          break;
        case 'boom': {
          Sound.boom(ev.x);
          for (let k = 0; k < 16; k++) {
            const a = Math.atan2(ev.uy, ev.ux) + (Math.random() - 0.5) * 1.1, v = 60 + Math.random() * 140;
            fx.push({ kind: 'dot', x: ev.x, y: ev.y, vx: Math.cos(a) * v, vy: Math.sin(a) * v, life: 0.6, max: 0.6, size: 1 + Math.random() * 1.6, color: COL.ink, grav: 0 });
          }
          fx.push({ kind: 'ring', x: ev.x, y: ev.y, life: 0.4, max: 0.4, r0: 6, r1: 30, color: COL.ink });
          buzz(30);
          break;
        }
        case 'release':
          // a latch lets its cable go
          Sound.tink(ev.x);
          fx.push({ kind: 'ring', x: ev.x, y: ev.y, life: 0.4, max: 0.4, r0: 4, r1: 16, color: COL.joint });
          break;
        case 'popped':
          Sound.snap(ev.x, null);
          burst(ev.x, ev.y, 14, COL.ink, 160, 0.45, 1.4, 0);
          fx.push({ kind: 'ring', x: ev.x, y: ev.y, life: 0.3, max: 0.3, r0: ev.r * 0.8, r1: ev.r * 2.2, color: COL.ink });
          buzz(10);
          break;
        case 'start': {
          // a plate wakes a mechanism
          const rig = world.rigs[ev.rig], p = C.rigPos(rig, 0);
          Sound.thud(200, p[0]);
          fx.push({ kind: 'ring', x: p[0], y: p[1], life: 0.45, max: 0.45, r0: 6, r1: 24, color: COL.joint });
          break;
        }
        case 'hook':
          Sound.tink(ev.x);
          fx.push({ kind: 'ring', x: ev.x, y: ev.y, life: 0.45, max: 0.45, r0: 18, r1: 6, color: COL.thread });
          break;
        case 'save':
          Sound.chord(keyOf(level).triad);
          break;
        case 'snap':
          Sound.snap(ev.x, world.strings[ev.id] ? stringHz(level, world.strings[ev.id]) : null);
          burst(ev.x, ev.y, 10, COL.thread, 110, 0.5, 1.6, 0);
          buzz(14);
          break;
        case 'lastcut':
          if (!reduced) slowT = 0.62;
          break;
        case 'stuck':
          $('btn-restart').classList.add('nudge');
          break;
        case 'shatter':
          shards(ev);
          Sound.shatter(ev.x);
          buzz([16, 40, 8]);
          break;
        case 'lost':
          // porcelain: a moment longer, to see the pieces settle
          state = 'lost'; lostTimer = ev.broken ? 1.1 : 0.6;
          Sound.fail(); toast(ev.broken ? 'The puppet shattered' : 'The puppet fell');
          fail();
          break;
        case 'won':
          state = 'won'; wonTimer = 0.25; fails = 0;
          buzz([6, 50, 6]);
          $('hint').classList.add('fade-out');
          $('title').classList.add('fade-out');
          break;
      }
    }
    evs.length = 0;
  }

  // ---------- effects ----------
  function burst(x, y, n, color, speed, life, size, grav) {
    for (let i = 0; i < n; i++) {
      const a = Math.random() * PI2, v = speed * (0.35 + Math.random() * 0.65);
      fx.push({ kind: 'dot', x, y, vx: Math.cos(a) * v, vy: Math.sin(a) * v, life: life * (0.6 + Math.random() * 0.4), max: life, size: size * (0.6 + Math.random() * 0.6), color, grav: grav || 0 });
    }
  }
  // a sandbag or a ball comes down on something: dust squirts out from under it both ways along what it hit, low and
  // quick, and settles (the harder it came, the more). It starts just outside the ball, so none is drawn over it
  function kick(ev) {
    const w = world.weights[ev.weight];
    if (!w) return;
    const nx = ev.nx != null ? ev.nx : 0, ny = ev.ny != null ? ev.ny : -1, tx = -ny, ty = nx;
    const cx = w.x - nx * w.r, cy = w.y - ny * w.r, half = Math.sqrt(2 * w.r * 1.4), k = clamp(ev.v / 900, 0.55, 1.5);
    const n = reduced ? 4 : clamp(Math.round(4 + ev.v / 200), 6, 12);
    for (let i = 0; i < n; i++) {
      const s = i % 2 ? 1 : -1, off = half + Math.random() * 2.5, up = 0.5 + Math.random() * 1.3;
      const v = (45 + Math.random() * 115) * k, lift = (6 + Math.random() * 34) * k, life = 0.3 + Math.random() * 0.28;
      fx.push({ kind: 'dot', x: cx + tx * s * off + nx * up, y: cy + ty * s * off + ny * up, vx: tx * s * v + nx * lift, vy: ty * s * v + ny * lift, life, max: 0.58, size: 0.8 + Math.random() * 1.1, color: COL.joint, grav: 0 });
    }
  }
  function dust(x, y, v) {
    const n = clamp(Math.round(v / 260), 2, 7);
    for (let i = 0; i < n; i++) {
      const dir = Math.random() < 0.5 ? -1 : 1;
      fx.push({ kind: 'dot', x, y: y + 3, vx: dir * (30 + Math.random() * 70), vy: -(15 + Math.random() * 40), life: 0.5, max: 0.5, size: 1.2 + Math.random(), color: COL.limb, grav: 160 });
    }
  }
  // the top of the ledge under (x, y): where a chip of porcelain comes to rest
  function ledgeBelow(x, y) {
    let best = null;
    for (const pl of world.platforms) {
      if (pl.off || pl.harp != null || pl.pad || Math.abs(pl.dx) < 1) continue;
      if (x < Math.min(pl.x1, pl.x2) || x > Math.max(pl.x1, pl.x2)) continue;
      const top = pl.y1 + ((x - pl.x1) / pl.dx) * pl.dy - pl.r;
      if (top >= y - 3 && (!best || top < best.y)) best = { y: top, pl };
    }
    return best;
  }
  const onLedge = (f) => { const pl = f.floor.pl; return f.x >= Math.min(pl.x1, pl.x2) && f.x <= Math.max(pl.x1, pl.x2); };
  // porcelain flies apart: chips from all over the body spin, fall, skip on the ledge and lie there
  function shards(ev) {
    const p = world.puppets[ev.id];
    if (!p) return;
    const n = reduced ? 12 : 30;
    for (let k = 0; k < n; k++) {
      const j = k % 13, x = p.x[j] + (Math.random() - 0.5) * 7, y = p.y[j] + (Math.random() - 0.5) * 7;
      const a = -Math.PI * (0.08 + 0.84 * Math.random()), v = 50 + Math.random() * 170, life = 1.6 + Math.random() * 0.9;
      const white = j === I.HEAD || j === I.LS || j === I.RS || j === I.LP || j === I.RP;
      fx.push({ kind: 'shard', x, y, ox: x, oy: y, t0: world.t, vx: ev.vx * 0.15 + Math.cos(a) * v, vy: Math.sin(a) * v, life, max: life, size: (white ? 1.8 : 1.4) + Math.random() * 2.4, rot: Math.random() * PI2, spin: (Math.random() - 0.5) * 22, color: white ? COL.ink : COL.limb, floor: ledgeBelow(x, y), form: Math.random() });
    }
    fx.push({ kind: 'ring', x: ev.x, y: ev.y, life: 0.4, max: 0.4, r0: 5, r1: 26, color: COL.ink });
  }
  function stepShard(f, dt) {
    if (f.floor && !onLedge(f)) { f.floor = ledgeBelow(f.x, f.y); f.rest = false; }
    else if (!f.floor && !f.rest) f.floor = ledgeBelow(f.x, f.y);
    const fl = f.floor, lift = f.size * 0.35;
    if (f.rest) {
      // lying on the ledge, sliding to a stop along it
      f.vx *= Math.exp(-dt * 9); f.x += f.vx * dt;
      if (fl) f.y = fl.pl.y1 + ((f.x - fl.pl.x1) / fl.pl.dx) * fl.pl.dy - fl.pl.r - lift;
      return;
    }
    f.vy += 1150 * dt; f.x += f.vx * dt; f.y += f.vy * dt; f.rot += f.spin * dt;
    if (!fl) return;
    const top = fl.pl.y1 + ((f.x - fl.pl.x1) / fl.pl.dx) * fl.pl.dy - fl.pl.r - lift;
    if (f.y >= top) {
      f.y = top;
      if (f.vy < 90) { f.rest = true; f.vy = 0; f.spin = 0; } else { f.vy *= -0.32; f.vx *= 0.6; f.spin *= -0.5; }
    }
  }
  // on the way back the chips fly up to where they broke off, and at the moment of the fall she is whole again
  function backShard(f) {
    const fr = rewind.frames, ft = fr[rewind.k].t, T = fr[fr.length - 1].t;
    if (ft < f.t0) { f.life = 0; return; }
    const u = clamp((ft - f.t0) / Math.max(0.05, T - f.t0), 0, 1), e = u * u * (3 - 2 * u);
    f.x = f.ox + (f.bx - f.ox) * e; f.y = f.oy + (f.by - f.oy) * e; f.rot = f.brot * e;
  }
  function updateFx(dt) {
    for (let i = fx.length - 1; i >= 0; i--) {
      const f = fx[i];
      f.life -= dt;
      if (f.life <= 0) { fx.splice(i, 1); continue; }
      if (f.kind === 'shard') { if (rewind && f.bx != null) backShard(f); else stepShard(f, dt); }
      else if (f.kind === 'dot' || f.kind === 'mote') {
        f.x += f.vx * dt; f.y += f.vy * dt; f.vy += (f.grav || 0) * dt;
        f.vx *= 0.97; if (!f.grav) f.vy *= 0.97;
      } else if (f.kind === 'bubble') {
        f.x += f.vx * dt; f.y += f.vy * dt;
        // a bubble ends at the surface
        if (f.top && f.y <= f.top.y + 1) { fx.splice(i, 1); continue; }
      }
    }
    // dissolving puppets shed light motes
    for (const p of world.puppets) {
      if (p.mode === 'save' && p.alpha < 1 && p.alpha > 0.05 && Math.random() < 0.7) {
        const j = (Math.random() * 13) | 0;
        fx.push({ kind: 'mote', x: p.x[j] + (Math.random() - 0.5) * 6, y: p.y[j], vx: (Math.random() - 0.5) * 12, vy: -30 - Math.random() * 40, life: 0.9, max: 0.9, size: 1 + Math.random() * 1.2, color: COL.ink });
      }
    }
    for (const [id, tr] of trails) {
      while (tr.pts.length && clock - tr.pts[0].t > 0.22) tr.pts.shift();
      if (tr.ended && !tr.pts.length) trails.delete(id);
    }
  }

  // ---------- input ----------
  function toWorld(e) { return { x: (e.clientX - ox) / sc, y: (e.clientY - oy) / sc }; }
  function cutLine(x1, y1, x2, y2) {
    if (state !== 'play') return;
    const cut = world.cutSegment(x1, y1, x2, y2);
    if (cut.length) { onFirstCut(); handleEvents(); }
  }
  // a finger on a white ring holds it; anywhere else it cuts
  const grabs = new Map();
  // a finger on the white ring under a carriage in hand holds it
  function carAt(x, y) {
    let best = -1, bd = 26;
    (world.cars || []).forEach((k) => { const r = world.rigs[k], p = C.rigPos(r, 0), d = Math.hypot(x - p[0], y - (p[1] + CAR_RING)); if (d < bd) { bd = d; best = k; } });
    return best;
  }
  // a finger near a gold string (or the springs and ledge of a ledge on springs) holds it
  function harpAt(x, y) {
    let best = -1, bd = 17;
    world.harps.forEach((h, k) => {
      if (h.snap >= 0) return;
      const pts = C.harpPts(h, h.depth), segs = [];
      if (h.kind === 'ledge') segs.push([pts[0], pts[1]], [[h.x1, h.top], pts[0]], [[h.x2, h.top], pts[1]]);
      else segs.push([pts[0], pts[1]], [pts[1], pts[2]]);
      for (const [a, b] of segs) {
        const dx = b[0] - a[0], dy = b[1] - a[1], L2 = dx * dx + dy * dy || 1, u = clamp(((x - a[0]) * dx + (y - a[1]) * dy) / L2, 0, 1);
        const d = Math.hypot(x - a[0] - dx * u, y - a[1] - dy * u);
        if (d < bd) { bd = d; best = k; }
      }
    });
    return best;
  }
  function ringAt(x, y) {
    let best = -1, bd = 26;
    world.handles.forEach((h, k) => {
      // a winch is held by its crank: the knob, the arm or the drum
      const d = turned(h) ? Math.min(Math.hypot(x - knobOf(h, h.pull)[0], y - knobOf(h, h.pull)[1]), Math.max(0, Math.hypot(x - h.x, y - h.y) - (h.kind === 'valve' ? VALVE_R : WINCH_R) - 4) + 6) : Math.hypot(x - h.x, y - (h.y + h.pull));
      if (d < bd) { bd = d; best = k; }
    });
    return best;
  }
  // a winch: a quarter turn of its crank for each mark (h.step of rope); at its marks the knob stands on a diagonal, so it
  // never rests over the rope coming down to the drum; the knob goes round at CRANK from the drum's middle
  // a valve is turned the same way, by a white ring on the rim of its hand wheel: a quarter turn for each mark of water
  const WINCH_R = 12, CRANK = 21, VALVE_R = 15;
  const winchAng = (h, pull) => Math.PI / 4 + (pull / h.step) * (Math.PI / 2);
  const turned = (h) => h.kind === 'winch' || h.kind === 'valve';
  function knobOf(h, pull) { const a = winchAng(h, pull), R = h.kind === 'valve' ? VALVE_R : CRANK; return [h.x + Math.cos(a) * R, h.y + Math.sin(a) * R]; }
  cv.addEventListener('pointerdown', (e) => {
    Sound.init();
    if (state === 'act') { skipAct(); e.preventDefault(); return; }
    if (state === 'intro') { endIntro(); e.preventDefault(); return; }
    if (state === 'cameo') { endCameo(); e.preventDefault(); return; }
    try { cv.setPointerCapture(e.pointerId); } catch (err) { /* ignore */ }
    const p = toWorld(e);
    if (state === 'play' && world.cannons.length) {
      const k = world.cannons.findIndex((c) => { if (!c.aim) return false; const h = C.aimHandle(c, (c.ang * Math.PI) / 180); return Math.hypot(p.x - h[0], p.y - h[1]) < 26; });
      if (k >= 0) { grabs.set(e.pointerId, { cannon: k }); onFirstCut(); learned('aim'); e.preventDefault(); return; }
    }
    if (state === 'play' && world.cars) {
      const k = carAt(p.x, p.y);
      if (k >= 0) {
        grabs.set(e.pointerId, { car: k, x0: p.x, c0: world.rigs[k].target, fx: p.x, fy: p.y });
        world.rigs[k].used = true; onFirstCut(); learned('car');
        e.preventDefault();
        return;
      }
    }
    if (state === 'play' && world.harps.length) {
      const k = harpAt(p.x, p.y);
      if (k >= 0) {
        grabs.set(e.pointerId, { harp: k, x0: p.x, y0: p.y, d0: world.harps[k].target, fx: p.x, fy: p.y });
        onFirstCut(); learned('harp');
        e.preventDefault();
        return;
      }
    }
    if (state === 'play' && world.handles.length) {
      const k = ringAt(p.x, p.y);
      if (k >= 0) {
        const h = world.handles[k];
        h.used = true;
        if (turned(h)) { const a = Math.atan2(p.y - h.y, p.x - h.x); grabs.set(e.pointerId, { k, winch: true, a: a, acc: 0, p0: h.target }); onFirstCut(); learned(h.kind); e.preventDefault(); return; }
        grabs.set(e.pointerId, { k, y0: p.y, p0: world.handles[k].target });
        onFirstCut(); learned('ring');
        e.preventDefault();
        return;
      }
    }
    trails.set(e.pointerId, { pts: [{ x: p.x, y: p.y, t: clock }], last: p, ended: false });
    e.preventDefault();
  });
  cv.addEventListener('pointermove', (e) => {
    const gb = grabs.get(e.pointerId);
    if (gb) {
      const p = toWorld(e);
      if (state !== 'play') return;
      if (gb.cannon != null) { const c = world.cannons[gb.cannon]; world.setAim(gb.cannon, C.aimFromPointer(c, p.x, p.y)); }
      else if (gb.car != null) { world.setCar(gb.car, gb.c0 + (p.x - gb.x0)); gb.fx = p.x; gb.fy = p.y; }
      else if (gb.harp != null) { const h = world.harps[gb.harp]; world.setHarp(gb.harp, gb.d0 - ((p.x - gb.x0) * h.nx + (p.y - gb.y0) * h.ny)); gb.fx = p.x; gb.fy = p.y; handleEvents(); }
      else if (gb.winch) {
        // turning the crank: the angle swept around the drum, however many times round, winds or unwinds the rope
        const h = world.handles[gb.k], a = Math.atan2(p.y - h.y, p.x - h.x);
        let da = a - gb.a;
        while (da > Math.PI) da -= PI2;
        while (da < -Math.PI) da += PI2;
        gb.acc += da; gb.a = a;
        world.setHandle(gb.k, gb.p0 + (gb.acc / (Math.PI / 2)) * h.step); handleEvents();
      }
      else { world.setHandle(gb.k, gb.p0 + (p.y - gb.y0)); gb.fy = p.y; }
      return;
    }
    const tr = trails.get(e.pointerId);
    if (!tr || tr.ended) return;
    const list = e.getCoalescedEvents ? e.getCoalescedEvents() : null;
    const evs = list && list.length ? list : [e];
    for (const ce of evs) {
      const p = toWorld(ce);
      cutLine(tr.last.x, tr.last.y, p.x, p.y);
      tr.pts.push({ x: p.x, y: p.y, t: clock });
      tr.last = p;
    }
    if (tr.pts.length > 48) tr.pts.splice(0, tr.pts.length - 48);
  });
  const endPointer = (e) => {
    const gb = grabs.get(e.pointerId);
    // a hand that lets go of a gold string lets it snap
    if (gb && gb.harp != null && state === 'play') { world.releaseHarp(gb.harp); handleEvents(); }
    grabs.delete(e.pointerId);
    const tr = trails.get(e.pointerId); if (tr) tr.ended = true;
  };
  cv.addEventListener('pointerup', endPointer);
  cv.addEventListener('pointercancel', endPointer);
  cv.addEventListener('contextmenu', (e) => e.preventDefault());

  window.addEventListener('keydown', (e) => {
    Sound.init();
    if (!$('menu').hidden) { if (e.key === 'Escape') closeMenu(); return; }
    const k = e.key;
    if (state === 'act') { skipAct(); e.preventDefault(); return; }
    if (state === 'cameo' && k !== 'Escape') { endCameo(); e.preventDefault(); return; }
    if (k === 'r' || k === 'R' || e.code === 'KeyR') { restart(); e.preventDefault(); }
    else if (k === 'Enter' && state === 'won' && !$('result').hidden) { next(); e.preventDefault(); }
    else if (k === 'Escape') { openMenu(); }
    else if (/^[1-9]$/.test(k) && state === 'play') {
      const mid = (s) => { const pts = world.stringPath(s, 8); return pts[4][0]; };
      const alive = world.strings.filter((s) => world.stringActive(s)).sort((a, b) => mid(a) - mid(b) || a.id - b.id);
      const s = alive[+k - 1];
      if (s) { world.cutString(s.id, s.hT != null ? undefined : 0.5); onFirstCut(); handleEvents(); }
    }
  });

  // ---------- drawing ----------
  function line(x1, y1, x2, y2) { ctx.beginPath(); ctx.moveTo(x1, y1); ctx.lineTo(x2, y2); ctx.stroke(); }
  function poly(pts) { ctx.beginPath(); ctx.moveTo(pts[0][0], pts[0][1]); for (let k = 1; k < pts.length; k++) ctx.lineTo(pts[k][0], pts[k][1]); ctx.stroke(); }

  // ---------- the light on the things of the stage ----------
  // The follow-spots light the grey things as they light the cloth behind them: inside a pool a thing is lighter, warmed
  // by the colour of the lamp; it is the same pool as on the cloth (124 wide, a little taller, with a short soft edge).
  // And every flat body has a hair of shade under it and a hair of light along its top, so that it stands apart from the
  // folds of the cloth in the dark and in the light
  const LIT = 0.23, EDGE = 0.9;
  const rgbOf = (hex) => [parseInt(hex.slice(1, 3), 16), parseInt(hex.slice(3, 5), 16), parseInt(hex.slice(5, 7), 16)];
  const THING_RGB = rgbOf(COL.thing), RIM_RGB = rgbOf(COL.cable);
  function lightAt(x, y) {
    let k = 0;
    for (let i = 0, n = Math.min(4, spots.length); i < n; i++) {
      const s = spots[i], a = s.a * (0.5 + 0.5 * houseK);
      if (a <= 0.01) continue;
      const dx = (x - s.x) / 124, dy = (y - s.y + 14) / 134, d = Math.sqrt(dx * dx + dy * dy);
      if (d >= 1) continue;
      const e = clamp((d - 0.88) / 0.12, 0, 1);
      k = Math.max(k, a * (1 - e * e * (3 - 2 * e)) * Math.min(1, 0.86 + 0.24 * (1 - d * d)));
    }
    return k;
  }
  function litRGB(c, k) {
    if (k <= 0.004) return 'rgb(' + c[0] + ',' + c[1] + ',' + c[2] + ')';
    const m = moodOf(), u = LIT * Math.min(1, k);
    return 'rgb(' + Math.round(c[0] + (m[0] - c[0]) * u) + ',' + Math.round(c[1] + (m[1] - c[1]) * u) + ',' + Math.round(c[2] + (m[2] - c[2]) * u) + ')';
  }
  // the paint of a grey thing standing at (x, y)
  const litAt = (x, y, c) => litRGB(c || THING_RGB, lightAt(x, y));
  // the paint along a line: where a pool falls on part of it, a gradient along it
  function litAlong(c, x1, y1, x2, y2) {
    const len = Math.hypot(x2 - x1, y2 - y1), N = clamp(Math.round(len / 20), 1, 20), ks = [];
    let any = false;
    for (let j = 0; j <= N; j++) { const k = lightAt(x1 + ((x2 - x1) * j) / N, y1 + ((y2 - y1) * j) / N); ks.push(k); if (k > 0.004) any = true; }
    if (!any || len < 1) return litRGB(c, any ? ks[0] : 0);
    const g = ctx.createLinearGradient(x1, y1, x2, y2);
    ks.forEach((k, j) => g.addColorStop(j / N, litRGB(c, k)));
    return g;
  }
  // flat grey bodies along lines and chains (ledges, walls, slides, gates), drawn in three passes, the shade under them,
  // the light along their tops and the bodies themselves, so that where two of them meet no edge runs across the join
  function bodies(segs, chains) {
    ctx.lineCap = 'round'; ctx.lineJoin = 'round';
    for (const pass of [0, 1, 2]) {
      const dy = pass === 0 ? EDGE : pass === 1 ? -EDGE : 0, c = pass === 1 ? RIM_RGB : THING_RGB;
      for (const q of segs) {
        ctx.lineWidth = q[4];
        ctx.strokeStyle = pass === 0 ? COL.void : litAlong(c, q[0], q[1] + dy, q[2], q[3] + dy);
        line(q[0], q[1] + dy, q[2], q[3] + dy);
      }
      for (const pts of chains) {
        const a = pts[0], b = pts[pts.length - 1];
        ctx.lineWidth = 10;
        ctx.strokeStyle = pass === 0 ? COL.void : litAlong(c, a[0], a[1], b[0], b[1]);
        ctx.save(); ctx.translate(0, dy); smoothChain(pts); ctx.stroke(); ctx.restore();
      }
    }
  }
  const bodyLine = (x1, y1, x2, y2, w) => bodies([[x1, y1, x2, y2, w]], []);


  function drawBar(wl, wr, pulling) {
    // the batten above everything: a dark beam with its lower edge catching the light; while rewinding the edge turns
    // red: the puppeteer pulls everything back
    ctx.fillStyle = COL.faint; ctx.fillRect(wl, BAR - 3.2, wr - wl, 3.2);
    ctx.strokeStyle = pulling ? 'rgba(' + RED + ',0.7)' : COL.bar; ctx.lineWidth = 1 / sc + (pulling ? 0.6 : 0.25);
    line(wl, BAR, wr, BAR);
    // anchors away from the bar are small grey pegs
    ctx.fillStyle = COL.thing;
    for (const s of world.strings) {
      if (s.kind !== 'fix' || Math.abs(s.A.y - BAR) < 1 || s.hook >= 0 || s.rig != null) continue;
      ctx.beginPath(); ctx.arc(s.A.x, s.A.y, 2.6, 0, PI2); ctx.fill();
    }
    // pulley wheels: a grey wheel on a stalk from the bar; the rope runs over its top
    for (const s of world.strings) {
      if (s.kind !== 'pulley') continue;
      for (const K of s.span > 1 ? [s.K, s.K2] : [s.K]) drawWheel(K.x, K.y);
    }
  }
  // a pulley: a solid grey wheel with a dark axle, on a stalk from the bar when it hangs lower
  function drawWheel(x, y) {
    const r = WHEEL_R, cy = y + r;
    if (cy - r > BAR + 2) { ctx.strokeStyle = COL.bar; ctx.lineWidth = 3; ctx.lineCap = 'round'; line(x, BAR, x, cy); }
    ctx.fillStyle = litAt(x, cy); ctx.beginPath(); ctx.arc(x, cy, r, 0, PI2); ctx.fill();
    ctx.fillStyle = COL.faint; ctx.beginPath(); ctx.arc(x, cy, 2, 0, PI2); ctx.fill();
  }

  // a counterweight: a plain grey disc, lit where a spot falls on it, a hair of shade under it and of light on its top
  function sandbag(x, y, r, sq) {
    // squashed on landing: wider and lower, its bottom kept where it touches
    const sx = sq ? 1 + sq : 1, sy = sq ? 1 - sq : 1, cy = y + r * (1 - sy), k = lightAt(x, y);
    const disc = (dy) => { ctx.beginPath(); ctx.ellipse(x, cy + dy, r * sx, r * sy, 0, 0, PI2); ctx.fill(); };
    ctx.fillStyle = COL.void; disc(EDGE);
    ctx.fillStyle = litRGB(RIM_RGB, k); disc(-EDGE);
    ctx.fillStyle = litRGB(THING_RGB, k); disc(0);
  }
  // a landing sandbag squashes and springs back in a couple of quick wobbles
  const squash = new Map();
  function squashOf(id) {
    const q = squash.get(id);
    if (!q || reduced) return 0;
    const a = clock - q.t;
    if (a > 0.45) { squash.delete(id); return 0; }
    return q.k * Math.exp(-a * 9) * Math.cos(a * 34);
  }
  function drawWeights() {
    for (const w of world.weights) if (!w.gone) { drawWeightAt(w, w.x, w.y, squashOf(w.id), w.m); if (w.sand) sandStream(w); }
  }
  // a sandbag that is a light of the stage ({ weight: k } among the lights) is a lantern: a dark frame round a warm glass
  const isLantern = (id) => (world.lightDefs || []).some((L) => L.weight === id);
  // any weight at (x, y): a balloon, a lantern or a sandbag (sq: how squashed; m: what it weighs now, for the sand in it)
  function drawWeightAt(w, x, y, sq, m) {
    if (w.lift) { balloon(x, y, w.r); return; }
    if (isLantern(w.id)) { lantern(x, y, w.r); return; }
    sandbag(x, y, w.r, sq);
    if (w.sand) sandFill(w, x, y, w.r, sq, m);
  }
  // a sandbag with a hole: its sand shows inside it (a lighter grey, down to how much is left), a plug in the hole while
  // it waits, and a thin run of grains under it while it runs out
  function sandFill(w, x, y, r, sq, m) {
    sandInside(x, y, r, sq, clamp((m - w.empty) / Math.max(1e-6, w.m0 - w.empty), 0, 1), w.leak, lightAt(x, y));
  }
  function sandInside(x, y, r, sq, frac, leak, k) {
    const sx = sq ? 1 + sq : 1, sy = sq ? 1 - sq : 1, cy = y + r * (1 - sy), bottom = cy + r * sy;
    if (frac > 0.01) {
      const top = bottom - 2 * r * sy * (0.08 + 0.74 * frac);
      ctx.save(); ctx.beginPath(); ctx.ellipse(x, cy, Math.max(1, r * sx - 1.2), Math.max(1, r * sy - 1.2), 0, 0, PI2); ctx.clip();
      ctx.fillStyle = litRGB(LIGHT_RGB, k); ctx.fillRect(x - r * sx, top, 2 * r * sx, bottom - top + 1);
      ctx.fillStyle = litRGB(STEEL_RGB, k); ctx.fillRect(x - r * sx, top, 2 * r * sx, 0.9);
      ctx.restore();
    }
    if (!leak && frac > 0.01) { ctx.fillStyle = litRGB(RIM_RGB, k); ctx.fillRect(x - 1.7, bottom - 0.8, 3.4, 3); }
    else { ctx.fillStyle = COL.void; ctx.beginPath(); ctx.arc(x, bottom - 1.6, 1.1, 0, PI2); ctx.fill(); }
  }
  function sandStream(w) {
    if (!w.leak || w.m <= w.empty + 1e-3) return;
    const x = w.x, hy = w.y + w.r - 0.4, below = ledgeBelow(x, hy + 2), L = clamp((below ? below.y : hy + 90) - hy, 3, 140);
    ctx.fillStyle = litRGB(LIGHT_RGB, lightAt(x, hy + Math.min(L, 40) / 2));
    const ph = reduced ? 0 : (clock * 160) % 4;
    for (let d = ph; d < L; d += 4) {
      const wob = reduced ? 0 : Math.sin((hy + d) * 0.6 - clock * 11) * 0.45 * Math.min(1, d / 30);
      ctx.fillRect(x - 0.6 + wob, hy + d, 1.2, Math.min(2.1, L - d));
    }
    // a little puff where it lands
    if (below && !reduced && Math.random() < 0.3) fx.push({ kind: 'dot', x: x + (Math.random() - 0.5) * 3, y: below.y - 0.5, vx: (Math.random() - 0.5) * 40, vy: -10 - Math.random() * 25, life: 0.3, max: 0.3, size: 0.7 + Math.random() * 0.6, color: COL.light, grav: 400 });
  }
  const WARM = '255,233,196';
  function lantern(x, y, r) {
    ctx.fillStyle = COL.thing;
    ctx.beginPath(); ctx.moveTo(x - r * 0.55, y - r); ctx.lineTo(x + r * 0.55, y - r); ctx.lineTo(x + r * 0.8, y + r * 0.9); ctx.lineTo(x - r * 0.8, y + r * 0.9); ctx.closePath(); ctx.fill();
    ctx.fillStyle = 'rgba(' + WARM + ',0.96)';
    ctx.beginPath(); ctx.moveTo(x - r * 0.32, y - r * 0.6); ctx.lineTo(x + r * 0.32, y - r * 0.6); ctx.lineTo(x + r * 0.48, y + r * 0.55); ctx.lineTo(x - r * 0.48, y + r * 0.55); ctx.closePath(); ctx.fill();
    ctx.fillStyle = COL.thing; ctx.fillRect(x - r * 0.9, y + r * 0.82, r * 1.8, 2.4);
  }
  // a balloon: a solid light grey body with a small knot underneath and a thin crescent of shine; never a white ring,
  // which is what a hand takes and leads
  function balloon(x, y, r) {
    ctx.fillStyle = COL.light;
    ctx.beginPath(); ctx.ellipse(x, y, r * 0.92, r, 0, 0, PI2); ctx.fill();
    ctx.beginPath(); ctx.moveTo(x, y + r - 1); ctx.lineTo(x - 3, y + r + 4); ctx.lineTo(x + 3, y + r + 4); ctx.closePath(); ctx.fill();
    ctx.strokeStyle = COL.steel; ctx.lineWidth = 1.6; ctx.lineCap = 'round';
    ctx.beginPath(); ctx.ellipse(x, y, r * 0.6, r * 0.66, 0, Math.PI * 1.08, Math.PI * 1.42); ctx.stroke();
  }
  // blades are the only sharp things on the stage, so they are drawn as nothing else is: flat steel slivers with straight
  // edges running to a point; no shine, no bevel, no handle of their own: whatever carries one holds it at its base.
  // Their steel is a middle grey: white belongs to the puppets, the sparks, the rings and the light of the doors
  const STEEL = COL.light;
  // a sliver from its base (x1, y1) to its point (x2, y2): wa wide to the one side of that line, wb to the other
  function sliver(g, x1, y1, x2, y2, wa, wb) {
    const dx = x2 - x1, dy = y2 - y1, L = Math.hypot(dx, dy) || 1, nx = -dy / L, ny = dx / L;
    g.beginPath(); g.moveTo(x1 - nx * wa, y1 - ny * wa); g.lineTo(x2, y2); g.lineTo(x1 + nx * wb, y1 + ny * wb); g.closePath(); g.fill();
  }
  // the shape of one blade, filled on g in its current fill
  function bladeShape(g, b) {
    const rig = b.rig != null ? world.rigs[b.rig] : null;
    if (rig && rig.t === 'snip') {
      // a blade of the shears: the back straight from the screw to the point, the edge straight along the inside
      sliver(g, b.x1, b.y1, b.x2, b.y2, b.side > 0 ? 0.7 : 4.6, b.side > 0 ? 4.6 : 0.7);
    } else if (!rig && b.w == null) {
      // a needle under a ledge
      sliver(g, b.x1, b.y1, b.x2, b.y2, 1.5, 1.5);
    } else {
      // a knife: a straight back and a straight edge running out to the point; on a sandbag it grows out of the bag
      const L = Math.hypot(b.x2 - b.x1, b.y2 - b.y1) || 1, k = b.w != null ? 3 / L : 0;
      sliver(g, b.x1 - (b.x2 - b.x1) * k, b.y1 - (b.y2 - b.y1) * k, b.x2, b.y2, 1, rig ? 4.8 : 4.2);
    }
  }
  // a knife on a carriage hangs from it on a short grey holder, so it never seems to float on its own
  const holderOf = (b) => { const rig = b.rig != null ? world.rigs[b.rig] : null; return rig && rig.t !== 'wheel' && rig.t !== 'snip' && (b.dx || b.dy); };
  const isSnip = (b) => b.rig != null && world.rigs[b.rig].t === 'snip';
  function drawBlades() {
    ctx.lineCap = 'round';
    for (const b of world.blades) {
      // the blades of the shears are drawn with their halves (snipHalf)
      if (isSnip(b)) continue;
      if (holderOf(b)) { ctx.strokeStyle = COL.thing; ctx.lineWidth = 3; line(b.x1 - b.dx, b.y1 - b.dy + 3, b.x1, b.y1); }
      ctx.fillStyle = STEEL;
      bladeShape(ctx, b);
    }
  }
  // shears are two halves turning on one screw, one behind the other, as real shears are: what they cut runs between
  // their blades. Each half, seen from the stalls: a steel blade from the screw out to its point (its back straight on
  // the outer side, its edge straight along the inside), a steel boss round the screw, and on the other side a grey shank
  // running into an oval finger loop that sits a little to its own side, so that shut the two loops lie side by side.
  // The half behind is a shade darker than the one in front, so it reads which is which
  const SNIP_TONE = { [1]: { steel: COL.light, grip: COL.thing }, [-1]: { steel: '#6f6f6f', grip: '#343434' } };
  function snipHalf(rig, ri, p, side) {
    const cx = rig.cx, cy = rig.cy, a = ((rig.ang || 0) * Math.PI) / 180 + side * p[2], tone = SNIP_TONE[side];
    let L = 0;
    for (const b of world.blades) if (b.rig === ri && b.side === side) L = b.len || Math.hypot(b.x2 - b.x1, b.y2 - b.y1);
    if (!L) L = snipLen(ri);
    const Lh = snipLen(ri) * (rig.grip || 1), ux = Math.cos(a), uy = Math.sin(a), nx = -uy, ny = ux;
    ctx.fillStyle = tone.steel;
    ctx.beginPath();
    ctx.moveTo(cx + nx * 4.4 * side, cy + ny * 4.4 * side);
    ctx.lineTo(cx + ux * L, cy + uy * L);
    ctx.lineTo(cx - nx * 0.8 * side + ux * 2, cy - ny * 0.8 * side + uy * 2);
    ctx.closePath(); ctx.fill();
    ctx.beginPath(); ctx.arc(cx, cy, 4.6, 0, PI2); ctx.fill();
    const shank = Lh * 0.27, rl = Lh * 0.125, rw = Lh * 0.088, off = (rw - 0.6) * side;
    const lx = cx - ux * (shank + rl) + nx * off, ly = cy - uy * (shank + rl) + ny * off;
    const ex = lx + ux * (rl - 1.2) - nx * off * 0.2, ey = ly + uy * (rl - 1.2) - ny * off * 0.2;
    ctx.fillStyle = tone.grip;
    ctx.beginPath();
    ctx.moveTo(cx - ux * 2 + nx * 2.4, cy - uy * 2 + ny * 2.4);
    ctx.lineTo(ex + nx * 1.7, ey + ny * 1.7);
    ctx.lineTo(ex - nx * 1.7, ey - ny * 1.7);
    ctx.lineTo(cx - ux * 2 - nx * 2.4, cy - uy * 2 - ny * 2.4);
    ctx.closePath(); ctx.fill();
    ctx.strokeStyle = tone.grip; ctx.lineWidth = 3.4;
    ctx.beginPath(); ctx.ellipse(lx, ly, rl - 1.7, rw - 1.7, a, 0, PI2); ctx.stroke();
  }
  // the half in front, over the strings, and the screw over both: a grey stud with a light pin, as the joints of a puppet
  function drawSnipsFront(t) {
    (world.rigs || []).forEach((rig, ri) => {
      if (rig.t !== 'snip') return;
      const p = C.rigPos(rig, world.rigT(ri, t));
      snipHalf(rig, ri, p, 1);
      ctx.fillStyle = COL.thing; ctx.beginPath(); ctx.arc(rig.cx, rig.cy, 3.3, 0, PI2); ctx.fill();
      ctx.fillStyle = COL.light; ctx.beginPath(); ctx.arc(rig.cx, rig.cy, 1.2, 0, PI2); ctx.fill();
    });
  }
  // a seesaw: plank, lips at the ends, a pin on a dark fulcrum
  // a seesaw: the same grey as every ledge, short lips at the ends, a solid fulcrum, a black pin
  function drawPlank(ax, ay, bx, by, b) {
    if (b.free) {
      // a beam hanging on strings: a bar of the same grey as every ledge; light pins where strings hold it
      bodyLine(ax, ay, bx, by, b.r * 2);
      ctx.fillStyle = COL.joint;
      for (const st of world.strings) {
        for (const e of [st.A, st.B]) {
          if (e.t !== 'k' || e.id !== b.id || !st.alive) continue;
          ctx.beginPath(); ctx.arc(ax + (bx - ax) * e.u, ay + (by - ay) * e.u, Math.min(2.2, b.r * 0.6), 0, PI2); ctx.fill();
        }
      }
      return;
    }
    ctx.fillStyle = litAt(b.cx, b.cy + 14);
    ctx.beginPath(); ctx.moveTo(b.cx, b.cy); ctx.lineTo(b.cx - 13, b.cy + 28); ctx.lineTo(b.cx + 13, b.cy + 28); ctx.closePath(); ctx.fill();
    bodyLine(ax, ay, bx, by, b.r * 2);
    const dx = bx - ax, dy = by - ay, L = Math.hypot(dx, dy) || 1;
    let ux = dy / L, uy = -dx / L;
    if (uy > 0) { ux = -ux; uy = -uy; }
    ctx.lineWidth = 5; ctx.strokeStyle = litAt(b.cx, b.cy);
    if (b.lipA) line(ax, ay, ax + ux * C.LIP, ay + uy * C.LIP);
    if (b.lipB) line(bx, by, bx + ux * C.LIP, by + uy * C.LIP);
    ctx.fillStyle = COL.void; ctx.beginPath(); ctx.arc(b.cx, b.cy, 1.8, 0, PI2); ctx.fill();
  }
  function drawPlanks() {
    for (const b of world.planks) drawPlank(b.ax, b.ay, b.bx, b.by, b);
  }

  const doorGlow = [];
  function drawDoor(t) {
    world.doors.forEach((d, i) => {
      // a door whose floor has folded away fades with it
      const pl = world.platforms[d.plat];
      // a door under water is dark
      if (world.pools.length && world.flooded(d)) { ctx.globalAlpha = 0.3; drawOneDoor(d, i, t); ctx.globalAlpha = 1; return; }
      if (!pl.off) { drawOneDoor(d, i, t); return; }
      if (pl.inv) { ctx.globalAlpha = 0.16; drawOneDoor(d, i, t); ctx.globalAlpha = 1; return; }
      const a = 1 - clamp((world.t - pl.openT) / 0.35, 0, 1);
      if (a <= 0) return;
      ctx.globalAlpha = a; drawOneDoor(d, i, t); ctx.globalAlpha = 1;
    });
  }
  function drawOneDoor(d, i, t) {
    let saving = false;
    for (const p of world.puppets) if (p.mode === 'save' && (p.door || world.door) === d) saving = true;
    doorGlow[i] = (doorGlow[i] || 0) + ((saving ? 1 : 0) - (doorGlow[i] || 0)) * 0.08;
    const g = Math.max(doorGlow[i], winK);
    // the exit is a lamp: an opening full of warm light, brightest at the threshold, where the light comes in from beyond
    const x0 = d.x - d.w / 2, top = d.y - d.h, r = d.w / 2;
    const path = () => { ctx.beginPath(); ctx.moveTo(x0, d.y); ctx.lineTo(x0, top + r); ctx.arc(d.x, top + r, r, Math.PI, 0); ctx.lineTo(x0 + d.w, d.y); ctx.closePath(); };
    const mix = (a, b) => 'rgb(' + a.map((v, k) => Math.round(v + (b[k] - v) * g)).join(',') + ')';
    const lg = ctx.createLinearGradient(0, top, 0, d.y);
    lg.addColorStop(0, mix([82, 82, 86], [222, 222, 226]));
    lg.addColorStop(0.55, mix([168, 168, 172], [244, 244, 246]));
    lg.addColorStop(1, mix([250, 250, 250], [255, 255, 255]));
    ctx.fillStyle = lg; path(); ctx.fill();
    // the light pours in over the threshold
    const rg = ctx.createRadialGradient(d.x, d.y + 2, 0, d.x, d.y + 2, d.w * 0.9);
    rg.addColorStop(0, 'rgba(255,255,255,' + (0.5 + 0.3 * g).toFixed(3) + ')'); rg.addColorStop(1, 'rgba(255,255,255,0)');
    ctx.save(); path(); ctx.clip(); ctx.fillStyle = rg; ctx.fillRect(x0, d.y - d.w, d.w, d.w); ctx.restore();
    ctx.strokeStyle = COL.ink; ctx.lineWidth = 1.6; ctx.lineJoin = 'round'; path(); ctx.stroke();
  }
  function drawPlatforms(t) {
    // every ledge, wall, slide and gate: one flat grey shape, exactly where the puppets touch it
    ctx.lineCap = 'round';
    const chains = slideChainsOf(world), T = world.t, segs = [];
    if (world.hasPlates) drawLinks();
    for (const pl of world.platforms) {
      if (pl.harp != null || pl.pad || pl.plate || pl.slide || pl.inChain || pl.rim != null || pl.fold != null) continue;
      if (pl.gate) { const sh = gateShown(pl, T); if (sh > 0.01) segs.push([pl.x1, pl.y1, pl.x1 + (pl.x2 - pl.x1) * sh, pl.y1 + (pl.y2 - pl.y1) * sh, pl.r * 2]); continue; }
      segs.push([pl.x1, pl.y1, pl.x2, pl.y2, pl.r * 2]);
    }
    bodies(segs, chains);
    for (const pl of world.platforms) {
      if (pl.harp != null) continue;
      if (pl.pad) drawPad(pl, t);
      else if (pl.gate) drawGate(pl, T);
      else if (pl.plate) drawButton(pl, T);
    }
  }
  // slippery slopes are drawn as whole chains (a curved ramp is several short ledges end to end), so that what marks them
  // runs on smoothly over the joints
  let slideChains = null, slideFor = null;
  function slideChainsOf(w) {
    if (slideFor === w) return slideChains;
    const segs = w.platforms.filter((q) => q.slide && q.harp == null), used = new Set(), chains = [];
    // plain ledges that a slope runs into end to end are drawn as part of its curve, so the joint is rounded too
    const plain = w.platforms.filter((q) => !q.slide && q.harp == null && !q.gate && !q.plate && !q.pad && !q.mover && q.rim == null && q.fold == null);
    for (const q of plain) q.inChain = false;
    const near = (a, x, y) => Math.hypot(a[0] - x, a[1] - y) < 3;
    for (const sg of segs) {
      if (used.has(sg)) continue;
      used.add(sg);
      const pts = [[sg.x1, sg.y1], [sg.x2, sg.y2]];
      for (let grew = true; grew;) {
        grew = false;
        for (const q of segs) {
          if (used.has(q)) continue;
          const a = pts[0], b = pts[pts.length - 1];
          if (near(b, q.x1, q.y1)) pts.push([q.x2, q.y2]);
          else if (near(b, q.x2, q.y2)) pts.push([q.x1, q.y1]);
          else if (near(a, q.x2, q.y2)) pts.unshift([q.x1, q.y1]);
          else if (near(a, q.x1, q.y1)) pts.unshift([q.x2, q.y2]);
          else continue;
          used.add(q); grew = true;
        }
      }
      for (let grew = true; grew;) {
        grew = false;
        for (const q of plain) {
          if (q.inChain) continue;
          const a = pts[0], b = pts[pts.length - 1];
          if (near(b, q.x1, q.y1)) pts.push([q.x2, q.y2]);
          else if (near(b, q.x2, q.y2)) pts.push([q.x1, q.y1]);
          else if (near(a, q.x2, q.y2)) pts.unshift([q.x1, q.y1]);
          else if (near(a, q.x1, q.y1)) pts.unshift([q.x2, q.y2]);
          else continue;
          q.inChain = true; grew = true;
        }
      }
      chains.push(pts);
    }
    slideChains = chains; slideFor = w;
    return chains;
  }
  // a point at arc length d along a chain, with the way it runs there and its upper side
  function alongChain(pts, d) {
    for (let k = 1; k < pts.length; k++) {
      const ax = pts[k - 1][0], ay = pts[k - 1][1], dx = pts[k][0] - ax, dy = pts[k][1] - ay, L = Math.hypot(dx, dy) || 1;
      if (d <= L || k === pts.length - 1) {
        const u = Math.min(1, d / L), ux = dx / L, uy = dy / L;
        let nx = uy, ny = -ux;
        if (ny > 0 || (ny === 0 && nx > 0)) { nx = -nx; ny = -ny; }
        return { x: ax + dx * u, y: ay + dy * u, ux, uy, nx, ny };
      }
      d -= L;
    }
    return null;
  }
  const chainLen = (pts) => { let L = 0; for (let k = 1; k < pts.length; k++) L += Math.hypot(pts[k][0] - pts[k - 1][0], pts[k][1] - pts[k - 1][1]); return L; };
  // a slope she slides down looks like any other ledge: its slant says where she will go. A ramp made of short pieces is
  // drawn as one smooth curve: each bend is rounded off (a short fillet, so long straight runs stay straight)
  function smoothChain(pts) {
    ctx.beginPath(); ctx.moveTo(pts[0][0], pts[0][1]);
    for (let k = 1; k < pts.length - 1; k++) {
      const p = pts[k], a = pts[k - 1], b = pts[k + 1];
      const la = Math.hypot(p[0] - a[0], p[1] - a[1]) || 1, lb = Math.hypot(b[0] - p[0], b[1] - p[1]) || 1;
      const ca = Math.min(14, la / 2), cb = Math.min(14, lb / 2);
      ctx.lineTo(p[0] - ((p[0] - a[0]) / la) * ca, p[1] - ((p[1] - a[1]) / la) * ca);
      ctx.quadraticCurveTo(p[0], p[1], p[0] + ((b[0] - p[0]) / lb) * cb, p[1] + ((b[1] - p[1]) / lb) * cb);
    }
    const e = pts[pts.length - 1];
    ctx.lineTo(e[0], e[1]);
  }

  // what a button moves is not wired across the stage: its links show for a moment when the level opens and fade away;
  // when the button goes down a bead of light runs along the link to what it moves. Where there are several buttons, a
  // button and everything it moves carry the same small dots
  let linkT = -9, linkHold = 1.4;
  function plateLinks() {
    const out = [];
    world.platforms.forEach((pl) => {
      if (!pl.plate) return;
      const mx = (pl.x1 + pl.x2) / 2, my = (pl.y1 + pl.y2) / 2;
      for (const gi of pl.gates) { const g = world.platforms[gi]; out.push({ pl, mx, my, x: g.x1 + (g.x2 - g.x1) * 0.25, y: g.y1 + (g.y2 - g.y1) * 0.25 }); }
      for (const k of pl.rel) { const st = world.strings[k]; if (st) out.push({ pl, mx, my, x: st.ax0 != null ? st.ax0 : st.A.x, y: (st.ay0 != null ? st.ay0 : st.A.y) + 4.2 }); }
      for (const k of pl.runs) { const rig = world.rigs[k]; if (!rig) continue; const p = C.rigPos(rig, world.rigT(k, world.t)); out.push({ pl, mx, my, x: p[0], y: rig.t === 'wheel' ? p[1] : p[1] + 4 }); }
      for (const k of pl.fans || []) { const f = world.fans[k]; if (f) out.push({ pl, mx, my, x: f.x, y: f.y }); }
      for (const L of world.lightDefs || []) if (L.at && L.plate === pl.idx) out.push({ pl, mx, my, x: L.at[0], y: BAR + 17 });
    });
    // a hoop shows what it moves the same way: the link runs from its middle, the bead runs when it lights
    for (const h of world.hoops) {
      const pl = h.uiLink || (h.uiLink = { get pressed() { return h.done; }, get pressT() { return h.doneT; } }), mx = h.x, my = h.y;
      for (const gi of h.gates) { const g = world.platforms[gi]; out.push({ pl, mx, my, x: g.x1 + (g.x2 - g.x1) * 0.25, y: g.y1 + (g.y2 - g.y1) * 0.25 }); }
      for (const k of h.rel) { const st = world.strings[k]; if (st) out.push({ pl, mx, my, x: st.ax0 != null ? st.ax0 : st.A.x, y: (st.ay0 != null ? st.ay0 : st.A.y) + 4.2 }); }
      for (const k of h.runs) { const rig = world.rigs[k]; if (!rig) continue; const p = C.rigPos(rig, world.rigT(k, world.t)); out.push({ pl, mx, my, x: p[0], y: rig.t === 'wheel' ? p[1] : p[1] + 4 }); }
      for (const k of h.fans) { const f = world.fans[k]; if (f) out.push({ pl, mx, my, x: f.x, y: f.y }); }
      for (const k of h.bags) { const b = world.weights[k]; if (b) out.push({ pl, mx, my, x: b.x, y: b.y }); }
    }
    return out;
  }
  function drawLinks() {
    const links = plateLinks(), since = clock - linkT, show = since < linkHold ? 1 : Math.max(0, 1 - (since - linkHold) / 0.9);
    ctx.lineCap = 'round';
    for (const L of links) {
      const ago = L.pl.pressed ? world.t - L.pl.pressT : 9, flash = ago < 0.8 ? 1 - ago / 0.8 : 0, a = Math.max(show * 0.34, flash * 0.5);
      if (a > 0.01) { ctx.save(); ctx.setLineDash([2, 5]); ctx.strokeStyle = 'rgba(242,238,236,' + a.toFixed(3) + ')'; ctx.lineWidth = 1.1; line(L.mx, L.my, L.x, L.y); ctx.restore(); }
      if (ago < 0.5 && !reduced) {
        const u = ago / 0.5, e = 1 - (1 - u) * (1 - u), x = L.mx + (L.x - L.mx) * e, y = L.my + (L.y - L.my) * e;
        ctx.fillStyle = 'rgba(255,255,255,' + (0.3 * (1 - u)).toFixed(3) + ')'; ctx.beginPath(); ctx.arc(x, y, 7, 0, PI2); ctx.fill();
        ctx.fillStyle = 'rgba(255,255,255,' + (1 - 0.5 * u).toFixed(3) + ')'; ctx.beginPath(); ctx.arc(x, y, 2.4, 0, PI2); ctx.fill();
      }
    }
    // the dots matter only where different buttons move different things
    const plates = world.platforms.filter((q) => q.plate), key = (pl) => links.filter((L) => L.pl === pl).map((L) => L.x.toFixed(0) + ',' + L.y.toFixed(0)).sort().join(';');
    if (plates.length < 2 || plates.every((pl) => key(pl) === key(plates[0]))) return;
    const dots = (x, y, n, ux, uy) => { for (let k = 0; k < n; k++) { const o = (k - (n - 1) / 2) * 4.2; ctx.beginPath(); ctx.arc(x + ux * o, y + uy * o, 1.35, 0, PI2); ctx.fill(); } };
    ctx.fillStyle = COL.light;
    plates.forEach((pl, j) => { const L = Math.hypot(pl.x2 - pl.x1, pl.y2 - pl.y1) || 1; dots((pl.x1 + pl.x2) / 2, (pl.y1 + pl.y2) / 2 + 13, j + 1, (pl.x2 - pl.x1) / L, (pl.y2 - pl.y1) / L); });
    for (const L of links) {
      const j = plates.indexOf(L.pl), dx = L.x - L.mx, dy = L.y - L.my, D = Math.hypot(dx, dy) || 1;
      dots(L.x - (dx / D) * 12, L.y - (dy / D) * 12, j + 1, -dy / D, dx / D);
    }
  }
  // a plate's own frame: s along it (0 at its first end, L at the other), h out of its line towards whatever presses it;
  // the face it is pressed on lies PLAT_R out, less what it has gone in; the ledge it is set in begins at h = -1
  const LIGHT_RGB = rgbOf(COL.light), STEEL_RGB = rgbOf(COL.steel), BAR_RGB = rgbOf(COL.bar);
  function plateFrame(pl) {
    const L = pl.L, ux = (pl.x2 - pl.x1) / L, uy = (pl.y2 - pl.y1) / L, fx = pl.nx * pl.face, fy = pl.ny * pl.face;
    return { L, P: (s, h) => [pl.x1 + ux * s + fx * h, pl.y1 + uy * s + fy * h] };
  }
  function frRect(F, s0, s1, h0, h1, r) {
    const a = F.P(s0, h0), b = F.P(s1, h0), c = F.P(s1, h1), d = F.P(s0, h1);
    r = Math.max(0, Math.min(r, Math.abs(s1 - s0) / 2, Math.abs(h1 - h0) / 2));
    ctx.beginPath(); ctx.moveTo((a[0] + b[0]) / 2, (a[1] + b[1]) / 2);
    ctx.arcTo(b[0], b[1], c[0], c[1], r); ctx.arcTo(c[0], c[1], d[0], d[1], r); ctx.arcTo(d[0], d[1], a[0], a[1], r); ctx.arcTo(a[0], a[1], b[0], b[1], r);
    ctx.closePath();
  }
  function frLine(F, s0, h0, s1, h1) { const a = F.P(s0, h0), b = F.P(s1, h1); line(a[0], a[1], b[0], b[1]); }
  const mixRGB = (a, b, k) => [a[0] + (b[0] - a[0]) * k, a[1] + (b[1] - a[1]) * k, a[2] + (b[2] - a[2]) * k].map(Math.round);
  function glowAt(x, y, r, a) {
    if (a <= 0.004 || r <= 0) return;
    const g = ctx.createRadialGradient(x, y, 0, x, y, r);
    g.addColorStop(0, 'rgba(255,255,255,' + a.toFixed(3) + ')'); g.addColorStop(0.45, 'rgba(255,255,255,' + (a * 0.35).toFixed(3) + ')'); g.addColorStop(1, 'rgba(255,255,255,0)');
    ctx.fillStyle = g; ctx.beginPath(); ctx.arc(x, y, r, 0, PI2); ctx.fill();
  }
  // how lit a plate is: 1 while it is down (a 'hold' plate lets it go out quickly when let go)
  const plateOn = (pl, T) => (pl.pressed ? 1 : pl.pressT > -1 ? Math.max(0, 1 - (T - pl.pressT) / 0.16) : 0);
  // a pane of frosted glass on a low dark stand: waiting, it floats a little above the stand; pressed, it sits down on
  // it and lights up, a soft white light that stays (it blooms once as it comes on)
  function drawButton(pl, T) {
    const F = plateFrame(pl), L = F.L, face = C.PLAT_R - C.plateSink(pl, T), m = F.P(L / 2, 0), k = lightAt(m[0], m[1]);
    const th = 3.3;
    ctx.lineCap = 'round';
    ctx.fillStyle = litRGB(THING_RGB, k); frRect(F, -2, L + 2, -2, -0.4, 1); ctx.fill();
    ctx.strokeStyle = litRGB(RIM_RGB, k); ctx.lineWidth = 0.7; frLine(F, -1, -0.75, L + 1, -0.75);
    ctx.fillStyle = COL.void; frRect(F, 0.6, L - 0.6, -0.6, face - th + 0.2, 0.5); ctx.fill();
    drawPane(pl, T, k);
  }
  // the pane itself, and its light; a lit pane is a light of its own: on a dark stage it is drawn again over the dark
  function drawPane(pl, T, k) {
    const F = plateFrame(pl), L = F.L, ago = T - pl.pressT, face = C.PLAT_R - C.plateSink(pl, T), th = 3.3;
    const on = plateOn(pl, T), bloom = pl.pressed ? Math.max(0, 1 - ago / 0.5) : 0;
    if (on > 0) {
      // the light: a long soft glow round the pane
      const c = F.P(L / 2, face - th / 2);
      ctx.save(); ctx.translate(c[0], c[1]); ctx.scale(1, 0.42);
      glowAt(0, 0, L / 2 + 7 + 6 * bloom, (0.3 + 0.35 * bloom) * on);
      ctx.restore();
    }
    const base = mixRGB([132, 132, 132], [246, 243, 236], on);
    ctx.fillStyle = on > 0.5 ? 'rgb(' + base.join(',') + ')' : litRGB(base, k); frRect(F, 0, L, face - th, face, 1.2); ctx.fill();
    ctx.strokeStyle = on > 0.5 ? '#ffffff' : litRGB(STEEL_RGB, k); ctx.lineWidth = 0.75; frLine(F, 1.4, face - 0.45, L - 1.4, face - 0.45);
  }

  // a gate: a ledge or a wall that slides into its first end when its plate is pressed (or out of it, for 'inv')
  // how much of a gate is out: it folds into its first end
  function gateShown(pl, T) {
    const u = clamp((T - pl.openT) / 0.35, 0, 1), e = u * u * (3 - 2 * u);
    return pl.off ? 1 - e : pl.openT > -1 ? e : 1;
  }
  function drawGate(pl, T) {
    const shown = gateShown(pl, T);
    if (shown <= 0.01) {
      // a floor that will appear: a dashed outline of where it will be
      if (pl.inv) { ctx.save(); ctx.setLineDash([4, 4]); ctx.strokeStyle = COL.cable; ctx.lineWidth = 1.6; line(pl.x1, pl.y1, pl.x2, pl.y2); ctx.restore(); }
      return;
    }
    // its body is drawn with the other ledges (drawPlatforms); here what is its own: the stripe, the hinge, the dots
    const ex = pl.x1 + (pl.x2 - pl.x1) * shown, ey = pl.y1 + (pl.y2 - pl.y1) * shown;
    // a light stripe along it: this one moves (it folds into its hinge)
    const len = pl.L * shown;
    if (len > 22) {
      const ux = (pl.x2 - pl.x1) / pl.L, uy = (pl.y2 - pl.y1) / pl.L;
      ctx.strokeStyle = COL.light; ctx.lineWidth = 1.4;
      line(pl.x1 + ux * 9, pl.y1 + uy * 9, ex - ux * 7, ey - uy * 7);
    }
    // a hinge dot marks the end it folds into
    ctx.fillStyle = COL.joint; ctx.beginPath(); ctx.arc(pl.x1, pl.y1, 2.2, 0, PI2); ctx.fill();
    if (pl.and && pl.plates.length > 1 && shown > 0.6) {
      // a gate that needs every one of its plates: a dot for each, lit when that plate is down
      const L = Math.hypot(pl.x2 - pl.x1, pl.y2 - pl.y1) || 1, ux = (pl.x2 - pl.x1) / L, uy = (pl.y2 - pl.y1) / L;
      pl.plates.forEach((k, j) => {
        const d = 9 + j * 7;
        ctx.fillStyle = world.platforms[k].pressed ? COL.ink : COL.void;
        ctx.beginPath(); ctx.arc(pl.x1 + ux * d, pl.y1 + uy * d, 1.9, 0, PI2); ctx.fill();
      });
    }
  }
  // a trampoline: a white membrane between two grey posts; it gives under a landing puppet
  function drawPad(pl, t) {
    const age = t - pl.uiHit;
    const flex = age >= 0 && age < 1 ? Math.exp(-age * 7) * Math.sin(age * 38) * 7 : 0;
    const mx = (pl.x1 + pl.x2) / 2 - pl.nx * flex, my = (pl.y1 + pl.y2) / 2 - pl.ny * flex;
    ctx.lineCap = 'round';
    ctx.lineWidth = 6;
    for (const e of [[pl.x1, pl.y1], [pl.x2, pl.y2]]) { ctx.strokeStyle = litAt(e[0], e[1]); line(e[0], e[1], e[0] - pl.nx * 12, e[1] - pl.ny * 12); }
    // the membrane is light grey; for a moment after a bounce it flashes white
    const skin = () => { ctx.beginPath(); ctx.moveTo(pl.x1, pl.y1); ctx.quadraticCurveTo(mx * 2 - (pl.x1 + pl.x2) / 2, my * 2 - (pl.y1 + pl.y2) / 2, pl.x2, pl.y2); ctx.stroke(); };
    ctx.strokeStyle = COL.light; ctx.lineWidth = 3; skin();
    const fl = age >= 0 && age < 0.35 ? 1 - age / 0.35 : 0;
    if (fl > 0) { const ga = ctx.globalAlpha; ctx.globalAlpha = ga * fl; ctx.strokeStyle = COL.ink; skin(); ctx.globalAlpha = ga; }
  }

  function starPath(x, y, r, rot) {
    const c = Math.cos(rot), sn = Math.sin(rot);
    const P = (px, py) => [x + px * c - py * sn, y + px * sn + py * c];
    const pts = [[0, -r], [r, 0], [0, r], [-r, 0]];
    ctx.beginPath();
    const a0 = P(0, -r);
    ctx.moveTo(a0[0], a0[1]);
    for (let k = 1; k <= 4; k++) {
      const prev = pts[k - 1], b = pts[k % 4];
      const cc = P((prev[0] + b[0]) * 0.16, (prev[1] + b[1]) * 0.16), e = P(b[0], b[1]);
      ctx.quadraticCurveTo(cc[0], cc[1], e[0], e[1]);
    }
    ctx.closePath();
  }

  function haloSprite() {
    if (haloCv) return haloCv;
    const S = 64, c = document.createElement('canvas'); c.width = c.height = S;
    const g = c.getContext('2d'), gr = g.createRadialGradient(S / 2, S / 2, 0, S / 2, S / 2, S / 2);
    gr.addColorStop(0, 'rgba(255,250,240,0.85)'); gr.addColorStop(0.22, 'rgba(255,250,240,0.3)'); gr.addColorStop(1, 'rgba(255,250,240,0)');
    g.fillStyle = gr; g.fillRect(0, 0, S, S);
    haloCv = c;
    return c;
  }
  function drawSparks(t) {
    // a spark is a crisp white star that breathes a little, with only a breath of light around it
    const hs = haloSprite(), base = ctx.globalAlpha;
    for (const sp of world.sparks) {
      if (sp.taken) continue;
      const ph = sp.id * 2.1, tw = reduced ? 1 : 0.92 + 0.08 * Math.sin(t * 2.4 + ph);
      ctx.globalAlpha = base * 0.16;
      ctx.drawImage(hs, sp.x - 11, sp.y - 11, 22, 22);
      ctx.globalAlpha = base;
      ctx.fillStyle = COL.ink;
      starPath(sp.x, sp.y, 6 * tw, 0);
      ctx.fill();
    }
  }

  // a puppeteer's hook is a red string ending in a small open loop; when it catches a hand it is simply a string
  function hookLoop(x, y, nail) {
    // a nail: a grey pin with the red loop around it
    if (nail) { ctx.fillStyle = COL.thing; ctx.beginPath(); ctx.arc(x, y, 2.4, 0, PI2); ctx.fill(); }
    ctx.strokeStyle = COL.thread; ctx.lineWidth = 1.5;
    ctx.beginPath(); ctx.arc(x, y, 4.5, 0, PI2); ctx.stroke();
  }
  function drawHooks(t) {
    ctx.lineCap = 'round';
    for (const hk of world.hooks) {
      if (hk.state !== 'ready') continue;
      // where light is the rule, a hook out of the light sleeps, and the night draws it so (drawNight)
      if (world.lightRule && !world.lit(hk.x, hk.y)) continue;
      // a hook on an elastic hangs on a red spring, coiled as the elastic it will become
      ctx.strokeStyle = COL.thread; ctx.lineWidth = 1.5;
      if (hk.len > 1) { if (hk.k) strokeRubber([[hk.ax, hk.ay], [hk.x, hk.y - 4.5]], 1 / (hk.rest || 1), hk.len * (hk.rest || 1)); else line(hk.ax, hk.ay, hk.x, hk.y - 4.5); }
      hookLoop(hk.x, hk.y, hk.len <= 1);
    }
  }

  function drawStrings(t) {
    ctx.lineCap = 'round'; ctx.lineJoin = 'round';
    for (const s of world.strings) {
      if (!s.alive || s.hand) continue;
      let pts = s.kind === 'pulley' ? ropeOver([world.ex(s.A), world.ey(s.A)], [world.ex(s.B), world.ey(s.B)], s.K, s.span > 1 ? s.K2 : null, s.wrap) : world.stringPath(s, 16), strain = 0;
      for (const p of world.puppets) if (p.heavy && p.strain > 0 && p.strainS === s.id) strain = clamp(p.strain / 0.32, 0, 1);
      if (strain > 0) {
        // the last string of a heavy puppet shivers before it tears
        const a = pts[0], b = pts[pts.length - 1], L = Math.hypot(b[0] - a[0], b[1] - a[1]) || 1, nx = -(b[1] - a[1]) / L, ny = (b[0] - a[0]) / L;
        pts = pts.map((q, k) => { const w = Math.sin((k / (pts.length - 1)) * Math.PI) * Math.sin(t * 90 + k) * 1.8 * strain; return [q[0] + nx * w, q[1] + ny * w]; });
      }
      let wdt = 1.5 + strain * 0.6;
      if (s.elastic) { strokeRubber(pts, world.stretch(s), s.len); continue; }
      if (s.hT != null && !s.cable) { strokeHardening(pts, world.grey(s), 1.5, 2, 1); catchGlint(s, pts, t); continue; }
      if (s.cable) wdt = 2;
      ctx.strokeStyle = s.cable ? COL.cable : COL.thread; ctx.lineWidth = wdt; poly(pts);
      catchGlint(s, pts, t);
    }
    drawLatches((i) => world.strings[i].alive);
  }
  // a string that takes the weight: a short glint runs up it, from the load to where it hangs. One thin bright stroke, no
  // glow; it shows where the weight went when a string catches a fall, or when the string beside it is cut
  const tautMem = new Map(), GLINT_T = 0.34;
  function catchGlint(s, pts, t) {
    if (reduced || s.kind === 'pulley') return;
    const tt = world.taut(s);
    let m = tautMem.get(s.id);
    if (!m) tautMem.set(s.id, (m = { taut: tt, deep: false, slackT: -9, g: -9 }));
    else if (!tt) {
      if (m.taut) m.slackT = t;
      m.taut = false;
      // a real slack, not the tremble of a string at its full length
      if (world.stretch(s) < 1 - 5 / s.len) m.deep = true;
    } else {
      if (!m.taut && m.deep && t - m.slackT > 0.1 && t - m.g > 0.7) m.g = t;
      m.taut = true; m.deep = false;
    }
    const u = (t - m.g) / GLINT_T;
    if (u < 0 || u >= 1) return;
    const cum = [0];
    for (let k = 1; k < pts.length; k++) cum.push(cum[k - 1] + Math.hypot(pts[k][0] - pts[k - 1][0], pts[k][1] - pts[k - 1][1]));
    const total = cum[cum.length - 1];
    if (total < 30) return;
    const e = 1 - (1 - u) * (1 - u), c = (1 - e) * total, half = 9;
    const at = (d) => {
      d = clamp(d, 0, total);
      let k = 1;
      while (k < pts.length - 1 && cum[k] < d) k++;
      const v = (d - cum[k - 1]) / ((cum[k] - cum[k - 1]) || 1);
      return [pts[k - 1][0] + (pts[k][0] - pts[k - 1][0]) * v, pts[k - 1][1] + (pts[k][1] - pts[k - 1][1]) * v];
    };
    const a = 0.85 * (1 - u * u), grey = s.cable || (s.hT != null && c < world.grey(s) * total);
    ctx.strokeStyle = (grey ? 'rgba(240,240,240,' : 'rgba(255,206,198,') + a.toFixed(3) + ')';
    ctx.lineWidth = 1.1; ctx.lineCap = 'round';
    ctx.beginPath();
    for (let j = 0; j <= 4; j++) { const q = at(c - half + (j / 4) * 2 * half); if (j) ctx.lineTo(q[0], q[1]); else ctx.moveTo(q[0], q[1]); }
    ctx.stroke();
  }
  // one string cut: those that held the same body with it take its share, and a glint runs up each
  function glintSiblings(cut) {
    if (reduced || !cut.B || cut.B.t === 'a') return;
    for (const s of world.strings) {
      if (s === cut || !s.alive || s.elastic || s.kind === 'pulley' || !s.B || s.B.t !== cut.B.t || s.B.id !== cut.B.id || !world.taut(s)) continue;
      const m = tautMem.get(s.id);
      if (m && clock - m.g > 0.7) m.g = clock + 0.04;
    }
  }
  // an elastic is a red thread wound into a spring: as many coils as its rest length gives, whatever it is pulled to,
  // packed close when it is slack, drawn out and a little narrower as it stretches. A coil seen a little from the side:
  // its front strokes lean, its back turns round
  function springPts(pts, rest, st) {
    const cum = [0];
    for (let k = 1; k < pts.length; k++) cum.push(cum[k - 1] + Math.hypot(pts[k][0] - pts[k - 1][0], pts[k][1] - pts[k - 1][1]));
    const L = cum[cum.length - 1];
    if (!(L > 8)) return pts;
    const lead = Math.min(4, L * 0.1), Lc = L - 2 * lead, n = Math.max(3, Math.round(rest / 10));
    const A = clamp(3.2 - (st - 1) * 1.4, 1.8, 3.2), B = Math.min((Lc / n) * 0.2, 1.6), M = n * 12, out = [pts[0]];
    let k = 1;
    for (let j = 0; j <= M; j++) {
      const th = (j / M) * n * PI2, d = clamp(lead + (j / M) * Lc + B * (Math.cos(th) - 1), 0, L), w = A * Math.sin(th);
      while (k < pts.length - 1 && cum[k] < d) k++;
      while (k > 1 && cum[k - 1] > d) k--;
      const a = pts[k - 1], b = pts[k], seg = cum[k] - cum[k - 1] || 1, u = clamp((d - cum[k - 1]) / seg, 0, 1);
      const ux = (b[0] - a[0]) / seg, uy = (b[1] - a[1]) / seg;
      out.push([a[0] + (b[0] - a[0]) * u - uy * w, a[1] + (b[1] - a[1]) * u + ux * w]);
    }
    out.push(pts[pts.length - 1]);
    return out;
  }
  function strokeRubber(pts, st, rest, w) {
    ctx.strokeStyle = COL.thread; ctx.lineWidth = w || 1.4; ctx.lineCap = 'round'; ctx.lineJoin = 'round';
    poly(springPts(pts, rest, st));
  }
  const chainPts = (c) => { const q = []; for (let k = 0; k < c.n; k++) q.push([c.x[k], c.y[k]]); return q; };
  const polyLen = (q) => { let L = 0; for (let k = 1; k < q.length; k++) L += Math.hypot(q[k][0] - q[k - 1][0], q[k][1] - q[k - 1][1]); return L; };
  // a string turning to cable: grey from its fixed end to the front, red below it, a grey bead at the front
  function strokeHardening(pts, g, wr, wg, bead) {
    const cum = [0];
    for (let k = 1; k < pts.length; k++) cum.push(cum[k - 1] + Math.hypot(pts[k][0] - pts[k - 1][0], pts[k][1] - pts[k - 1][1]));
    const total = cum[cum.length - 1] || 1, at = g * total;
    let k = 1;
    while (k < pts.length - 1 && cum[k] < at) k++;
    const u = clamp((at - cum[k - 1]) / ((cum[k] - cum[k - 1]) || 1), 0, 1);
    const m = [pts[k - 1][0] + (pts[k][0] - pts[k - 1][0]) * u, pts[k - 1][1] + (pts[k][1] - pts[k - 1][1]) * u];
    const grey = pts.slice(0, k).concat([m]), red = [m].concat(pts.slice(k));
    ctx.lineCap = 'round';
    if (g > 0.001) { ctx.strokeStyle = COL.cable; ctx.lineWidth = wg; poly(grey); }
    if (g < 0.999) { ctx.strokeStyle = COL.thread; ctx.lineWidth = wr; poly(red); }
    if (bead && g > 0.001 && g < 0.999) { ctx.fillStyle = COL.joint; ctx.beginPath(); ctx.arc(m[0], m[1], 2.3, 0, PI2); ctx.fill(); }
  }
  // a latch: a small grey ring where a cable is fastened; it opens when its plate is pressed
  function drawLatches(alive) {
    ctx.lineCap = 'round';
    for (const s of world.strings) {
      if (s.latch == null) continue;
      const x = s.ax0 != null ? s.ax0 : s.A.x, y = s.ay0 != null ? s.ay0 : s.A.y, open = !alive(s.id);
      ctx.strokeStyle = COL.cable; ctx.lineWidth = 1.6;
      ctx.beginPath();
      if (open) ctx.arc(x, y, 4.2, -Math.PI / 2 + 0.9, -Math.PI / 2 + PI2 - 0.9); else ctx.arc(x, y, 4.2, 0, PI2);
      ctx.stroke();
    }
  }

  // a wind machine hangs from the bar on a stalk: a grey drum with a horn that flares the way it blows; inside the mouth a
  // fan spins (a blur of blades while it blows); light streaks run out of the horn along its wind, fading where it fades
  // a fan, as a desk fan seen a little from the side: a grey motor behind, a thick grey ring of a guard in front, three
  // solid blades turning inside it (light while it blows, darker while it stands) on a grey hub. It blows the way it looks
  function fanShape(g, x, y, ux, uy, live, spin) {
    const K = 0.6, R = 13, fx = x + ux * 7.5, fy = y + uy * 7.5, ang = Math.atan2(uy, ux);
    // on the stage it takes the light of a spot it stands in (not in the legend, which has no spots)
    const body = g === ctx ? litAt(x, y) : COL.thing;
    g.lineCap = 'round';
    g.strokeStyle = body; g.lineWidth = 9;
    g.beginPath(); g.moveTo(x - ux * 6, y - uy * 6); g.lineTo(x + ux * 5, y + uy * 5); g.stroke();
    g.fillStyle = COL.faint; g.strokeStyle = body; g.lineWidth = 3.2;
    g.beginPath(); g.ellipse(fx, fy, R * K, R, ang, 0, PI2); g.fill(); g.stroke();
    g.save(); g.translate(fx, fy); g.rotate(ang); g.scale(K, 1);
    g.fillStyle = live ? COL.light : COL.cable;
    for (let j = 0; j < 3; j++) { g.save(); g.rotate(spin + (j * PI2) / 3); g.beginPath(); g.ellipse(0, -R * 0.45, R * 0.24, R * 0.4, 0, 0, PI2); g.fill(); g.restore(); }
    g.restore();
    g.fillStyle = body; g.beginPath(); g.arc(fx, fy, 2.6, 0, PI2); g.fill();
  }
  function drawFans(t, on) {
    ctx.lineCap = 'round'; ctx.lineJoin = 'round';
    world.fans.forEach((fn, k) => {
      const live = on ? !!on[k] : fn.on, ux = fn.ux, uy = fn.uy, nx = -uy, ny = ux;
      const bx = fn.x - ux * 6, by = fn.y - uy * 6;
      if (live && !reduced) {
        for (let j = 0; j < 11; j++) {
          const off = ((j * 0.37) % 1 - 0.5) * fn.w * 0.9, sp = 0.55 + ((j * 0.61) % 1) * 0.5;
          const al = (((t * sp * 150) / fn.len + j * 0.29) % 1) * fn.len, a = 0.26 * (1 - al / fn.len) * Math.min(1, al / 30);
          if (a <= 0.01) continue;
          const x = fn.x + ux * (al + 16) + nx * off * Math.min(1, (al + 8) / 40), y = fn.y + uy * (al + 16) + ny * off * Math.min(1, (al + 8) / 40);
          ctx.strokeStyle = 'rgba(242,238,236,' + a.toFixed(3) + ')'; ctx.lineWidth = 1.1;
          line(x, y, x + ux * 16, y + uy * 16);
        }
      }
      ctx.strokeStyle = COL.bar; ctx.lineWidth = 3; line(fn.x, BAR, fn.x, fn.y - 4.5);
      fanShape(ctx, fn.x, fn.y, ux, uy, live, live && !reduced ? t * 13 : 0.5);
    });
  }
  // a circus cannon: a thick grey barrel on a wedge, a dark muzzle; loaded, it trembles and its mouth glows before it
  // fires; a white ring on the breech turns it
  function drawCannons(t, angs) {
    world.cannons.forEach((c, k) => {
      const ang = ((angs ? angs[k] : c.ang) * Math.PI) / 180, loaded = !angs && c.load >= 0;
      const u = loaded ? clamp((world.t - c.loadT) / c.delay, 0, 1) : 0;
      const sh = loaded && !reduced ? Math.sin(t * 70) * 1.2 * u : 0;
      const body = litAt(c.x, c.y);
      ctx.fillStyle = body;
      ctx.beginPath(); ctx.moveTo(c.x, c.y); ctx.lineTo(c.x - 13, c.y + 25); ctx.lineTo(c.x + 13, c.y + 25); ctx.closePath(); ctx.fill();
      ctx.save(); ctx.translate(c.x + sh, c.y); ctx.rotate(ang);
      ctx.lineCap = 'round'; ctx.strokeStyle = body; ctx.lineWidth = 22; line(-12, 0, c.len - 4, 0);
      ctx.fillStyle = loaded ? 'rgba(255,255,255,' + (0.1 + 0.35 * u).toFixed(3) + ')' : COL.void;
      ctx.beginPath(); ctx.ellipse(c.len - 3, 0, 3.5, 8, 0, 0, PI2); ctx.fill();
      ctx.restore();
      ctx.fillStyle = COL.joint; ctx.beginPath(); ctx.arc(c.x, c.y, 2.2, 0, PI2); ctx.fill();
      if (c.aim) {
        // the marks it clicks into: grey dots on an arc beyond the muzzle
        ctx.fillStyle = COL.thing;
        for (let m = Math.ceil(Math.min(c.aim[0], c.aim[1]) / 10) * 10; m <= Math.max(c.aim[0], c.aim[1]); m += 10) {
          const a = (m * Math.PI) / 180, r0 = c.len + 10;
          ctx.beginPath(); ctx.arc(c.x + Math.cos(a) * r0, c.y + Math.sin(a) * r0, 1.9, 0, PI2); ctx.fill();
        }
        const h = C.aimHandle(c, ang);
        ctx.strokeStyle = COL.thing; ctx.lineWidth = 3; line(c.x + Math.cos(ang) * c.len * 0.55, c.y + Math.sin(ang) * c.len * 0.55, h[0], h[1]);
        ctx.strokeStyle = COL.ink; ctx.lineWidth = 1.8; ctx.beginPath(); ctx.arc(h[0], h[1], 6.5, 0, PI2); ctx.stroke();
      }
    });
  }
  // a gold string: two grey pegs and a warm gold line between them, the marks it clicks into behind its middle; struck
  // or let go it shivers. A ledge on springs: a grey ledge on two gold springs from pegs above, its marks beside it
  function drawHarps(t, depths) {
    ctx.lineCap = 'round'; ctx.lineJoin = 'round';
    world.harps.forEach((h, k) => {
      const depth = depths ? depths[k] : h.depth, pts = C.harpPts(h, depth), ux = (h.x2 - h.x1) / h.L, uy = (h.y2 - h.y1) / h.L;
      const since = (depths ? 9 : world.t - h.hitT), shake = depth < 0.5 && since < 0.8 && !reduced ? 3.4 * Math.exp(-since * 5.5) * Math.sin(since * 62) : 0;
      // the marks: short grey ticks square to the pull
      ctx.strokeStyle = COL.thing; ctx.lineWidth = 1.6;
      const mx = h.kind === 'ledge' ? h.x2 + ux * 11 : (h.x1 + h.x2) / 2, my = h.kind === 'ledge' ? h.y2 + uy * 11 : (h.y1 + h.y2) / 2;
      for (const n of h.d) { const cx = mx - h.nx * n, cy = my - h.ny * n; line(cx - ux * 3.5, cy - uy * 3.5, cx + ux * 3.5, cy + uy * 3.5); }
      const gb = depths ? null : [...grabs.values()].find((g) => g.harp === k);
      if (h.kind === 'ledge') {
        ctx.fillStyle = COL.thing;
        for (const x of [h.x1, h.x2]) { ctx.beginPath(); ctx.arc(x, h.top, 2.6, 0, PI2); ctx.fill(); }
        ctx.strokeStyle = COL.gold; ctx.lineWidth = 1.5;
        line(h.x1, h.top, pts[0][0], pts[0][1]); line(h.x2, h.top, pts[1][0], pts[1][1]);
        bodyLine(pts[0][0], pts[0][1] + shake * 0.4, pts[1][0], pts[1][1] + shake * 0.4, 10);
        if (gb) { const c = [(pts[0][0] + pts[1][0]) / 2, (pts[0][1] + pts[1][1]) / 2]; ctx.fillStyle = 'rgba(242,238,236,0.12)'; ctx.beginPath(); ctx.arc(c[0], c[1], 14, 0, PI2); ctx.fill(); }
        return;
      }
      ctx.fillStyle = COL.thing;
      for (const q of [pts[0], pts[2]]) { ctx.beginPath(); ctx.arc(q[0], q[1], 2.6, 0, PI2); ctx.fill(); }
      ctx.strokeStyle = COL.gold; ctx.lineWidth = 1.7;
      ctx.beginPath(); ctx.moveTo(pts[0][0], pts[0][1]);
      if (shake) ctx.quadraticCurveTo(pts[1][0] + h.nx * shake * 2, pts[1][1] + h.ny * shake * 2, pts[2][0], pts[2][1]);
      else { ctx.lineTo(pts[1][0], pts[1][1]); ctx.lineTo(pts[2][0], pts[2][1]); }
      ctx.stroke();
      if (gb) {
        ctx.fillStyle = 'rgba(242,238,236,0.12)'; ctx.beginPath(); ctx.arc(pts[1][0], pts[1][1], 13, 0, PI2); ctx.fill();
        ctx.save(); ctx.setLineDash([2, 4]); ctx.strokeStyle = 'rgba(242,238,236,0.35)'; ctx.lineWidth = 1.1; line(pts[1][0], pts[1][1], gb.fx, gb.fy); ctx.restore();
      }
    });
  }
  // a fly line: wheels on the bar over which the strings run, a grey rope along the bar to the ring's own wheel, and the
  // white ring hanging on it; a faint dotted track shows how far it can be pulled
  // a white ring waiting for a hand: it breathes softly and every couple of seconds sends out a ripple, until it has been
  // taken once (then only the faint glow stays)
  function ringPing(x, y, used, seed) {
    if (reduced) { ctx.fillStyle = 'rgba(242,238,236,0.08)'; ctx.beginPath(); ctx.arc(x, y, 11, 0, PI2); ctx.fill(); return; }
    const br = 0.5 + 0.5 * Math.sin(clock * 2.6 + seed);
    ctx.fillStyle = 'rgba(242,238,236,' + ((used ? 0.04 : 0.07) + (used ? 0.03 : 0.08) * br).toFixed(3) + ')';
    ctx.beginPath(); ctx.arc(x, y, 11 + 2 * br, 0, PI2); ctx.fill();
    if (used) return;
    const per = 2.4, ph = (((clock + seed * 0.37) % per) + per) % per;
    if (ph < 1) {
      const u = ph, e = 1 - (1 - u) * (1 - u);
      ctx.strokeStyle = 'rgba(242,238,236,' + (0.55 * (1 - u)).toFixed(3) + ')'; ctx.lineWidth = 1.3 - 0.6 * u;
      ctx.beginPath(); ctx.arc(x, y, 7 + 15 * e, 0, PI2); ctx.stroke();
    }
  }
  // the marks a crank or a valve clicks into: grey dots round its middle at R
  function stopDots(h, R) {
    ctx.fillStyle = COL.thing;
    for (const n of h.notches) { const a = winchAng(h, n); ctx.beginPath(); ctx.arc(h.x + Math.cos(a) * R, h.y + Math.sin(a) * R, 2.1, 0, PI2); ctx.fill(); }
  }
  // the nearest mark it can go to from where it stands
  function nextNotch(h, pull) {
    let best = null;
    for (const n of h.notches) if (Math.abs(n - pull) > 0.5 && (best == null || Math.abs(n - pull) < Math.abs(best - pull))) best = n;
    return best;
  }
  // until it has been turned once, one short arc shows the way from where it stands to its next mark
  function turnHint(h, pull, R) {
    if (h.used) return;
    const n = nextNotch(h, pull);
    if (n == null) return;
    const a0 = winchAng(h, pull), a1 = winchAng(h, n);
    ctx.strokeStyle = COL.bar; ctx.lineWidth = 2.4; ctx.lineCap = 'round';
    ctx.beginPath(); ctx.arc(h.x, h.y, R, a0, a1, a1 < a0); ctx.stroke();
  }
  // the white knob it is turned by, and the soft breath of light round it until it is taken
  function knob(h, k, kn) {
    const gb = [...grabs.values()].find((g) => g.k === k);
    if (gb) { ctx.fillStyle = 'rgba(242,238,236,0.14)'; ctx.beginPath(); ctx.arc(kn[0], kn[1], 13, 0, PI2); ctx.fill(); }
    else ringPing(kn[0], kn[1], h.used, k * 1.7 + 0.4);
    ctx.fillStyle = COL.void; ctx.beginPath(); ctx.arc(kn[0], kn[1], 6.5, 0, PI2); ctx.fill();
    ctx.strokeStyle = COL.ink; ctx.lineWidth = 1.8; ctx.beginPath(); ctx.arc(kn[0], kn[1], 6.5, 0, PI2); ctx.stroke();
  }
  // a winch: a solid grey drum with the coil of its rope on it, a light crank and a white knob. The rope goes up to the
  // bar, over a wheel and along the bar to the wheels of the strings it winds; grey dots on the knob's round path are
  // the marks it clicks into
  function drawWinch(h, k, pull) {
    const xs = h.strings.map((i) => world.strings[i]).filter(Boolean).map((st) => st.A.x).concat([h.x]);
    ctx.lineCap = 'round';
    ctx.strokeStyle = COL.cable; ctx.lineWidth = 2; line(Math.min(...xs), BAR + 1.5, Math.max(...xs), BAR + 1.5);
    for (const i of h.strings) { const st = world.strings[i]; if (st) drawWheel(st.A.x, BAR - 6); }
    drawWheel(h.x, BAR - 6);
    const lo = Math.min(...h.notches), hi = Math.max(...h.notches), wound = clamp(hi > lo ? (pull - lo) / (hi - lo) : 0, 0, 1);
    stopDots(h, CRANK);
    turnHint(h, pull, CRANK);
    // the drum, and on it the coil of rope: the more is wound, the thicker it is; the rope comes straight down off the
    // wheel on the bar onto the coil
    const rc = WINCH_R - 3.5;
    ctx.fillStyle = litAt(h.x, h.y); ctx.beginPath(); ctx.arc(h.x, h.y, WINCH_R + 2, 0, PI2); ctx.fill();
    ctx.strokeStyle = COL.cable; ctx.lineWidth = 2 + 4 * wound; ctx.beginPath(); ctx.arc(h.x, h.y, rc, 0, PI2); ctx.stroke();
    ctx.lineWidth = 2; line(h.x - rc, BAR + 2, h.x - rc, h.y);
    // the crank: a stout light arm from the hub to the knob
    const kn = knobOf(h, pull);
    ctx.strokeStyle = COL.light; ctx.lineWidth = 5; line(h.x, h.y, kn[0], kn[1]);
    ctx.fillStyle = COL.light; ctx.beginPath(); ctx.arc(h.x, h.y, 4.2, 0, PI2); ctx.fill();
    knob(h, k, kn);
  }

  function drawHandles(pulls) {
    ctx.lineCap = 'round';
    world.handles.forEach((h, k) => {
      const pull = pulls ? pulls[k] : h.pull, ry = h.y + pull;
      if (h.kind === 'winch') { drawWinch(h, k, pull); return; }
      if (h.kind === 'valve') { drawValve(h, k, pull); return; }
      const cu = h.curtain != null ? world.curtains[h.curtain] : null;
      if (cu) {
        // a ring that draws a little curtain: its cord comes out of the end of the rail, over a wheel that hangs from the
        // bar at the height of the rail, and down to the ring
        const cx = cu.side > 0 ? cu.x2 + 4 : cu.x1 - 4;
        ctx.strokeStyle = COL.bar; ctx.lineWidth = 3; line(h.x, BAR, h.x, cu.y1);
        ctx.strokeStyle = COL.cable; ctx.lineWidth = 2; line(cx, cu.y1, h.x, cu.y1);
        ctx.fillStyle = litAt(h.x, cu.y1); ctx.beginPath(); ctx.arc(h.x, cu.y1, 5, 0, PI2); ctx.fill();
        ctx.fillStyle = COL.faint; ctx.beginPath(); ctx.arc(h.x, cu.y1, 1.6, 0, PI2); ctx.fill();
      } else {
        const xs = h.strings.map((i) => world.strings[i]).filter(Boolean).map((st) => st.A.x).concat([h.x]);
        ctx.strokeStyle = COL.cable; ctx.lineWidth = 2; line(Math.min(...xs), BAR + 1.5, Math.max(...xs), BAR + 1.5);
        for (const i of h.strings) { const st = world.strings[i]; if (st) drawWheel(st.A.x, BAR - 6); }
        drawWheel(h.x, BAR - 6);
      }
      // the marks it clicks into: grey dots beside its way down
      ctx.fillStyle = COL.thing;
      for (const n of h.notches) { ctx.beginPath(); ctx.arc(h.x - 10, h.y + n, 2.1, 0, PI2); ctx.fill(); }
      // until it has been pulled once, one short stroke shows the way to its next mark
      if (!h.used && !pulls) {
        const n = nextNotch(h, pull);
        if (n != null && h.y + n - (ry + 10) > 3) { ctx.strokeStyle = COL.bar; ctx.lineWidth = 2.4; line(h.x, ry + 10, h.x, h.y + n); }
      }
      ctx.strokeStyle = COL.cable; ctx.lineWidth = 2; line(h.x, cu ? cu.y1 + 5 : BAR + 2, h.x, ry - 7);
      const gb = [...grabs.values()].find((g) => g.k === k);
      if (gb) {
        ctx.fillStyle = 'rgba(242,238,236,0.14)'; ctx.beginPath(); ctx.arc(h.x, ry, 13, 0, PI2); ctx.fill();
        if (gb.fy != null) { ctx.save(); ctx.setLineDash([2, 4]); ctx.strokeStyle = 'rgba(242,238,236,0.35)'; ctx.lineWidth = 1.1; line(h.x, ry, h.x, gb.fy); ctx.restore(); }
      }
      if (!gb) ringPing(h.x, ry, h.used, k * 1.3);
      ctx.strokeStyle = COL.ink; ctx.lineWidth = 1.8; ctx.beginPath(); ctx.arc(h.x, ry, 6.5, 0, PI2); ctx.stroke();
    });
  }

  // ---------- the circus: hoops, skittles, a little curtain, the wings, hands that hold each other ----------
  // a hoop seen edge on: a thin ring standing across the stage, its two knobs where it crosses the stage line. The half
  // behind her is drawn before the puppets and the half in front after them, so that she flies through it. Grey, wound
  // with dark tape; flown through, it lights up white as a pressed plate does, and stays lit
  const HOOP_K = 0.3, WARM_RGB = [246, 243, 236];
  function hoopRing(x, y, r, ux, uy, front, lit, k, bloom) {
    const a = Math.atan2(uy, ux), rx = r + 1, ry = r * HOOP_K;
    if (!front && lit > 0) { ctx.save(); ctx.translate(x, y); ctx.rotate(a); ctx.scale(1, 0.5); glowAt(0, 0, rx + 10 + 8 * bloom, (0.2 + 0.3 * bloom) * lit); ctx.restore(); }
    const base = front ? LIGHT_RGB : THING_RGB, hot = front ? WARM_RGB : [196, 194, 189];
    ctx.lineCap = 'round';
    ctx.strokeStyle = lit > 0 ? 'rgb(' + mixRGB(base, hot, lit).join(',') + ')' : litRGB(base, k);
    ctx.lineWidth = front ? 3.2 : 2.6;
    // the front half lies on the side of (-uy, ux): below a hoop that lies flat, to the left of an upright one
    ctx.beginPath(); ctx.ellipse(x, y, rx, ry, a, front ? 0 : Math.PI, front ? Math.PI : PI2); ctx.stroke();
    if (!front) return;
    if (lit < 0.5) {
      // dark tape wound round the front of it, leaning along the ring
      ctx.strokeStyle = litRGB(THING_RGB, k); ctx.lineWidth = 1.5;
      const ca = Math.cos(a), sa = Math.sin(a);
      for (let i = 1; i <= 5; i++) {
        const th = (Math.PI * i) / 6, ex = rx * Math.cos(th), ey = ry * Math.sin(th);
        let tx = -rx * Math.sin(th), ty = ry * Math.cos(th);
        const tl = Math.hypot(tx, ty) || 1;
        tx /= tl; ty /= tl;
        const lx = -ty * 1.9 + tx * 1.1, ly = tx * 1.9 + ty * 1.1;
        const px = x + ex * ca - ey * sa, py = y + ex * sa + ey * ca, qx = lx * ca - ly * sa, qy = lx * sa + ly * ca;
        line(px - qx, py - qy, px + qx, py + qy);
      }
    }
    // the knobs: the two hard places where it crosses the stage
    ctx.fillStyle = lit > 0.5 ? '#ffffff' : litRGB(RIM_RGB, k);
    for (const s of [-1, 1]) { ctx.beginPath(); ctx.arc(x + ux * r * s, y + uy * r * s, 2.7, 0, PI2); ctx.fill(); }
  }
  // what a hoop hangs by: a grey cable from the bar to its upper knob (to both knobs, when it lies flat)
  function hoopHangers(h, k) {
    const ends = Math.abs(h.uy) > 0.35 ? [h.ay < h.by ? [h.ax, h.ay] : [h.bx, h.by]] : [[h.ax, h.ay], [h.bx, h.by]];
    ctx.strokeStyle = litRGB(RIM_RGB, k); ctx.lineWidth = 1.3; ctx.lineCap = 'round';
    for (const e of ends) if (e[1] - BAR > 8) line(e[0], BAR + 1, e[0], e[1] - 3);
  }
  // done: from a recorded frame (the rewind), else as they are; onlyLit: the lit ones again, over the dark
  function drawHoops(T, front, done, onlyLit) {
    world.hoops.forEach((h, i) => {
      const lit = done ? done[i] : h.done ? 1 : 0;
      if (onlyLit && !lit) return;
      const k = lightAt(h.x, h.y), bloom = !done && h.done ? Math.max(0, 1 - (T - h.doneT) / 0.5) : 0;
      if (!front && !onlyLit) hoopHangers(h, k);
      hoopRing(h.x, h.y, h.r, h.ux, h.uy, front, lit, k, bloom);
    });
  }

  // a smooth curve through (u, w) points with no bumps between them (a monotone cubic); endFlat: level at its last point
  function monoCurve(P, endFlat) {
    const n = P.length, d = [], m = new Array(n).fill(0);
    for (let i = 0; i < n - 1; i++) d.push((P[i + 1][1] - P[i][1]) / (P[i + 1][0] - P[i][0]));
    m[0] = d[0]; m[n - 1] = endFlat ? 0 : d[n - 2];
    for (let i = 1; i < n - 1; i++) {
      if (d[i - 1] * d[i] <= 0) continue;
      const h0 = P[i][0] - P[i - 1][0], h1 = P[i + 1][0] - P[i][0], w1 = 2 * h1 + h0, w2 = h1 + 2 * h0;
      m[i] = (w1 + w2) / (w1 / d[i - 1] + w2 / d[i]);
    }
    return (u) => {
      if (u <= P[0][0]) return P[0][1];
      if (u >= P[n - 1][0]) return P[n - 1][1];
      let i = 0;
      while (u > P[i + 1][0]) i++;
      const h = P[i + 1][0] - P[i][0], t = (u - P[i][0]) / h, t2 = t * t, t3 = t2 * t;
      return (2 * t3 - 3 * t2 + 1) * P[i][1] + (t3 - 2 * t2 + t) * h * m[i] + (-2 * t3 + 3 * t2) * P[i + 1][1] + (t3 - t2) * h * m[i + 1];
    };
  }
  // a turned shape: its half widths along it (from the foot, u = 0, to the top, u = 1), and a round top over its last point
  function turnedProfile(P) {
    const f = monoCurve(P, true), u0 = P[P.length - 1][0], w0 = P[P.length - 1][1], U = [], W = [];
    for (let i = 0; i <= 56; i++) { const u = (u0 * i) / 56; U.push(u); W.push(f(u)); }
    for (let i = 1; i <= 12; i++) { const a = (i / 12) * (Math.PI / 2); U.push(u0 + (1 - u0) * Math.sin(a)); W.push(w0 * Math.cos(a)); }
    return { U, W };
  }
  // A: a skittle as a bowling pin is made: a full belly low down, a slim neck, a round head
  const PIN_A = turnedProfile([[0, 0.58], [0.035, 0.76], [0.12, 1.0], [0.29, 1.2], [0.42, 1.1], [0.55, 0.76], [0.655, 0.47], [0.715, 0.45], [0.8, 0.58], [0.885, 0.64]]);
  // B: a juggler's club standing on its body: a slim handle and a knob at the top
  const PIN_B = turnedProfile([[0, 0.8], [0.03, 0.98], [0.11, 1.14], [0.23, 1.2], [0.35, 1.1], [0.47, 0.8], [0.57, 0.46], [0.64, 0.32], [0.7, 0.28], [0.86, 0.28], [0.885, 0.3], [0.905, 0.42], [0.935, 0.47]]);
  const IVORY = [[170, 160, 143], [216, 207, 189], [240, 233, 216]];   // shade, between, lit
  const GRAPHITE = [[30, 28, 26], [48, 45, 42], [72, 67, 62]];
  const LACQUER = [[24, 23, 22], [40, 38, 36], [62, 59, 56]];
  // where the lit side of a long round thing goes: towards the lamp, but across it, as a puppet's limb is lit
  function acrossLight(ux, uy) {
    const al = GLX * ux + GLY * uy, px = GLX - al * ux, py = GLY - al * uy, pl = Math.hypot(px, py);
    if (pl < 1e-4) return [GLX, GLY];
    const k = Math.min(PUP.side, pl * 3) / pl, lx = al * ux + px * k, ly = al * uy + py * k, n = Math.hypot(lx, ly);
    return [lx / n, ly / n];
  }
  // a turned skittle in three tones, lit as the puppets are: all of it in its shade, then its lit side over that, smaller
  // and moved towards the lamp, so that a crescent of shade is left on the far side; bands go round it in their own tones
  function turnedPin(ax, ay, bx, by, r, k, prof, look) {
    const dx = bx - ax, dy = by - ay, L = Math.hypot(dx, dy) || 1, ux = dx / L, uy = dy / L, nx = -uy, ny = ux;
    const x0 = ax - ux * r, y0 = ay - uy * r, T = L + 2 * r, U = prof.U, Wd = prof.W, N = U.length;
    const d = acrossLight(ux, uy), B = PUP.round;
    // its outline; or a lit side in it: each round slice of it shrunk by fs of its own radius and moved by fm of it towards
    // the lamp, so that a slim handle is lit as a full belly is
    const outline = (fs, fm, oy) => {
      ctx.beginPath();
      for (let i = 0; i < N; i++) { const R = Wd[i] * r, w = R * (1 - fs), x = x0 + ux * T * U[i] + nx * w + d[0] * R * fm, y = y0 + uy * T * U[i] + ny * w + d[1] * R * fm + oy; if (i) ctx.lineTo(x, y); else ctx.moveTo(x, y); }
      for (let i = N - 1; i >= 0; i--) { const R = Wd[i] * r, w = R * (1 - fs); ctx.lineTo(x0 + ux * T * U[i] - nx * w + d[0] * R * fm, y0 + uy * T * U[i] - ny * w + d[1] * R * fm + oy); }
      ctx.closePath();
    };
    // a band across it between u1 and u2 (wider than it, the outline cuts it)
    const band = (u1, u2) => {
      const p = (u, s) => [x0 + ux * T * u + nx * 3 * r * s, y0 + uy * T * u + ny * 3 * r * s];
      const a = p(u1, 1), b = p(u2, 1), c = p(u2, -1), e = p(u1, -1);
      ctx.beginPath(); ctx.moveTo(a[0], a[1]); ctx.lineTo(b[0], b[1]); ctx.lineTo(c[0], c[1]); ctx.lineTo(e[0], e[1]); ctx.closePath();
    };
    // each zone (from, to, tones) is painted in its three tones; the lit tones only inside the lit side
    const tones = (zones) => {
      for (let b = 0; b < B.length; b++) {
        ctx.save();
        if (b) { outline(B[b][2] * 0.85, B[b][1] * 0.85, 0); ctx.clip(); }
        for (const z of zones) { ctx.fillStyle = litRGB(z[2][b], k); band(z[0], z[1]); ctx.fill(); }
        ctx.restore();
      }
    };
    ctx.fillStyle = COL.void; outline(0, 0, EDGE); ctx.fill();
    ctx.save(); outline(0, 0, 0); ctx.clip();
    tones(look.zones);
    if (look.streak) {
      // a glaze catches the lamp in a streak down the lit side of the belly and a spot on the head
      ctx.strokeStyle = litRGB(look.streak, k); ctx.lineCap = 'round';
      const side = d[0] * nx + d[1] * ny > 0 ? 1 : -1, at = (u, f) => { const i = Math.round((u / 0.885) * 56), w = Wd[i] * r * f * side; return [x0 + ux * T * u + nx * w, y0 + uy * T * u + ny * w]; };
      ctx.lineWidth = r * 0.26; ctx.beginPath(); let q = at(0.13, 0.52); ctx.moveTo(q[0], q[1]); for (let u = 0.17; u <= 0.45; u += 0.04) { q = at(u, 0.52); ctx.lineTo(q[0], q[1]); } ctx.stroke();
      ctx.lineWidth = r * 0.22; q = at(0.86, 0.38); const q2 = at(0.9, 0.36); ctx.beginPath(); ctx.moveTo(q[0], q[1]); ctx.lineTo(q2[0], q2[1]); ctx.stroke();
    }
    ctx.restore();
    ctx.lineCap = 'round';
  }
  const PIN_LOOKS = {
    A: { prof: PIN_A, zones: [[-0.1, 1.1, IVORY], [0.588, 0.618, GRAPHITE], [0.638, 0.652, GRAPHITE]] },
    B: { prof: PIN_B, zones: [[-0.1, 1.1, IVORY], [0.17, 0.215, GRAPHITE], [0.585, 0.898, GRAPHITE]] },
    C: { prof: PIN_A, zones: [[-0.1, 1.1, LACQUER], [0.588, 0.618, IVORY], [0.638, 0.652, IVORY]], streak: [236, 230, 216] },
  };
  // a folding screen: hard panels hinged at its folds, hung from the rail. Folded up, each panel turns: the ones that face
  // the lamp are lighter, the others darker, the more so the further it is folded; a fold that comes towards us catches the
  // light along it, one that goes away is a dark crease. Its bottom lags a little behind its top as it goes
  const SCREEN_LOOKS = {
    S1: { base: [140, 137, 132], up: 0.14, down: 0.46 },
    S2: { base: [186, 181, 172], up: 0.05, down: 0.3, wood: [62, 59, 56] },
    S3: { base: [112, 108, 103], up: 0.12, down: 0.44, inset: true },
  };
  // the looks in use: of the three of each offered, the ivory bowling pin and the screen with sunk panels
  const PIN_LOOK = PIN_LOOKS.A, SCREEN_LOOK = SCREEN_LOOKS.S3;
  const toneOf = (c, f) => [Math.round(clamp(c[0] * f, 0, 255)), Math.round(clamp(c[1] * f, 0, 255)), Math.round(clamp(c[2] * f, 0, 255))];
  function screenPanels(xs, sw, y1, y2, x1, x2, k, look) {
    const n = xs.length, top = y1 + 1.6, bot = y2 + 2.6, hh = bot - top, P = Math.max(1, Math.abs(x2 - x1) / (n - 1)) / 0.9;
    const X = (j, y) => xs[j] + sw[j] * 0.5 * ((y - top) / hh);
    const quad = (j, ya, yb, ia, ib) => {
      ctx.beginPath(); ctx.moveTo(X(j, ya) + ia, ya); ctx.lineTo(X(j + 1, ya) - ib, ya); ctx.lineTo(X(j + 1, yb) - ib, yb); ctx.lineTo(X(j, yb) + ia, yb); ctx.closePath();
    };
    const across = (j, y, ia, ib) => line(X(j, y) + ia, y, X(j + 1, y) - ib, y);
    // a hair of shade under it
    ctx.fillStyle = COL.void; ctx.beginPath(); ctx.moveTo(X(0, top), top + EDGE);
    for (let j = 1; j < n; j++) ctx.lineTo(X(j, top), top + EDGE);
    for (let j = n - 1; j >= 0; j--) ctx.lineTo(X(j, bot), bot + EDGE);
    ctx.closePath(); ctx.fill();
    ctx.lineCap = 'butt';
    for (let j = 0; j < n - 1; j++) {
      const w = xs[j + 1] - xs[j], c = clamp(w / P, 0, 1), s = Math.sqrt(1 - c * c), f = j % 2 ? 1 - look.down * s : 1 + look.up * s;
      ctx.fillStyle = litRGB(toneOf(look.base, f), k); quad(j, top, bot, 0, 0); ctx.fill();
      if (look.wood) {
        // paper in a lattice of thin wood: a frame round each panel, a bar down its middle and bars across it
        const wd = litRGB(toneOf(look.wood, 0.85 + 0.25 * f), k);
        ctx.strokeStyle = wd; ctx.lineWidth = 1.1;
        if (w > 4) { const mx0 = (X(j, top) + X(j + 1, top)) / 2, mx1 = (X(j, bot) + X(j + 1, bot)) / 2; line(mx0, top, mx1, bot); }
        for (let i = 1; i < 6; i++) across(j, top + (hh * i) / 6, 0, 0);
        ctx.lineWidth = 2.4; across(j, top + 1.2, 0, 0); across(j, bot - 1.2, 0, 0);
      }
      if (look.inset && w > 7) {
        // two sunk panels in each leaf: their upper edge and the edge towards the lamp in shade, the others catch the light
        const ia = 3.4 * c, h1 = (hh - 15) * 0.32, rows = [[top + 5, top + 5 + h1], [top + 10 + h1, bot - 5]];
        for (const r of rows) {
          ctx.fillStyle = litRGB(toneOf(look.base, f * 0.9), k); quad(j, r[0], r[1], ia, ia); ctx.fill();
          ctx.lineWidth = 1;
          ctx.strokeStyle = litRGB(toneOf(look.base, f * 0.55), k); across(j, r[0] + 0.5, ia, ia); line(X(j, r[0]) + ia + 0.5, r[0], X(j, r[1]) + ia + 0.5, r[1]);
          ctx.strokeStyle = litRGB(toneOf(look.base, Math.min(1.45, f * 1.3)), k); across(j, r[1] - 0.5, ia, ia); line(X(j + 1, r[0]) - ia - 0.5, r[0], X(j + 1, r[1]) - ia - 0.5, r[1]);
        }
      }
    }
    // the folds: one that comes towards us catches the light, one that goes away is a dark crease; and its two edges
    ctx.lineWidth = 1;
    for (let j = 1; j < n - 1; j++) {
      ctx.strokeStyle = j % 2 ? litRGB(toneOf(look.base, look.wood ? 1.12 : 1.34), k) : COL.faint;
      line(X(j, top), top, X(j, bot), bot);
    }
    ctx.strokeStyle = COL.faint; line(X(0, top), top, X(0, bot), bot); line(X(n - 1, top), top, X(n - 1, bot), bot);
    ctx.lineCap = 'round';
    // the rail, its end caps, and the runner each fold hangs from
    ctx.strokeStyle = COL.bar; ctx.lineWidth = 3.2; line(x1 - 4, y1, x2 + 4, y1);
    ctx.fillStyle = litRGB(THING_RGB, k);
    for (const x of [x1 - 4, x2 + 4]) { ctx.beginPath(); ctx.arc(x, y1, 2.8, 0, PI2); ctx.fill(); }
    ctx.fillStyle = litRGB(RIM_RGB, k);
    for (let j = 0; j < n; j++) { ctx.beginPath(); ctx.arc(xs[j], y1 + 0.4, 1.5, 0, PI2); ctx.fill(); }
  }
  // a skittle: turned like a bowling pin, in ivory with two dark rings round its neck. It stands on its flat foot until
  // something knocks it over; then it falls and rolls as one stiff piece. A and B are the ends of its core: the shape
  // reaches r past them, as the skittle itself does
  function pinShape(ax, ay, bx, by, r, k) { turnedPin(ax, ay, bx, by, r, k, PIN_LOOK.prof, PIN_LOOK); }
  // pn: the skittles of a recorded frame (the rewind), else where they are
  function drawPins(pn) {
    world.pins.forEach((q, i) => {
      const o = i * 4, ax = pn ? pn[o] : q.ax, ay = pn ? pn[o + 1] : q.ay, bx = pn ? pn[o + 2] : q.bx, by = pn ? pn[o + 3] : q.by;
      pinShape(ax, ay, bx, by, q.r, lightAt((ax + bx) / 2, (ay + by) / 2));
    });
  }

  // a folding screen (a traveller) on a rail: its folds are what stops her. Its ring gathers it: the panels fold up at one
  // end of the rail, and the bottom swings a little behind the top as they go
  function travellerCloth(xs, sw, y1, y2, x1, x2, k) { screenPanels(xs, sw, y1, y2, x1, x2, k, SCREEN_LOOK); }
  function drawTravellers() {
    for (const c of world.curtains) {
      const n = c.folds.length, pls = c.folds.map((i) => world.platforms[i]), xs = pls.map((q) => q.x1);
      if (!c.sw) { c.sw = new Float32Array(n); c.swT = clock; }
      const dt = clamp(clock - c.swT, 0, 0.1);
      c.swT = clock;
      for (let j = 0; j < n; j++) {
        const want = reduced ? 0 : clamp(-(pls[j].vx || 0) * 2.4, -6, 6);
        c.sw[j] += (want - c.sw[j]) * (1 - Math.exp(-dt * (Math.abs(want) > Math.abs(c.sw[j]) ? 14 : 5)));
      }
      // what holds the rail up from the bar
      if (c.y1 - BAR > 5) { ctx.strokeStyle = COL.bar; ctx.lineWidth = 2.4; ctx.lineCap = 'round'; line(c.x1 - 4, BAR, c.x1 - 4, c.y1); line(c.x2 + 4, BAR, c.x2 + 4, c.y1); }
      travellerCloth(xs, c.sw, c.y1, c.y2, c.x1, c.x2, lightAt((xs[0] + xs[n - 1]) / 2, (c.y1 + c.y2) / 2));
    }
  }

  // the wings: tall dark cloth at both sides of the stage, in front of everything. A puppet that flies free off one side
  // comes back in from behind the other; as she passes behind a wing its hem stirs
  const wingRip = [], WING_IN = 20;
  function wingCloth(edge, side, y1, y2, outer, hem) {
    // heavy dark cloth in a few soft folds that run down it; its inner edge sways with the folds. in: towards the stage
    const fold = (y) => 1.9 * Math.sin(y * 0.083 + 0.6) + 1.2 * Math.sin(y * 0.041 + 2.1);
    const at = (y, off) => hem(y) - side * (fold(y) * (1 - off / 30)) + side * off;
    const run = (off, from) => { for (let y = y1; ; y = Math.min(y2, y + 5)) { const x = at(y, off); if (from && y === y1) ctx.moveTo(x, y); else ctx.lineTo(x, y); if (y >= y2) break; } };
    ctx.beginPath(); ctx.moveTo(outer, y1); run(0, false); ctx.lineTo(outer, y2); ctx.closePath();
    const g = ctx.createLinearGradient(edge, 0, edge - side * 60, 0);
    g.addColorStop(0, '#202020'); g.addColorStop(0.12, '#0e0e0e'); g.addColorStop(0.3, '#191919'); g.addColorStop(0.5, '#0b0b0b'); g.addColorStop(1, '#141414');
    ctx.fillStyle = g; ctx.fill();
    ctx.lineCap = 'round'; ctx.lineJoin = 'round';
    // the folds: a ridge that catches a little light, and the deep shade beside it
    ctx.strokeStyle = '#242424'; ctx.lineWidth = 2.2; ctx.beginPath(); run(8, true); ctx.stroke();
    ctx.strokeStyle = '#070707'; ctx.lineWidth = 1.6; ctx.beginPath(); run(11.5, true); ctx.stroke();
    ctx.strokeStyle = '#1e1e1e'; ctx.lineWidth = 2; ctx.beginPath(); run(17, true); ctx.stroke();
    // the hem
    ctx.strokeStyle = '#3a3a3a'; ctx.lineWidth = 1; ctx.beginPath(); run(0.5, true); ctx.stroke();
  }
  function drawWings() {
    const wg = world.wings;
    if (!wg) return;
    const wl = -ox / sc, wr = (cw - ox) / sc, y1 = Math.max(BAR, wg.y1), y2 = wg.y2;
    while (wingRip.length && clock - wingRip[0].t > 1.4) wingRip.shift();
    for (const side of [-1, 1]) {
      const edge = side < 0 ? WING_IN : W - WING_IN, outer = side < 0 ? Math.min(wl, -60) - 2 : Math.max(wr, W + 60) + 2;
      const hem = (y) => {
        let d = reduced ? 0 : 0.6 * Math.sin(y * 0.045 + clock * 0.8 + side);
        for (const r of wingRip) {
          if ((r.side === 'l') !== (side < 0)) continue;
          const age = clock - r.t;
          if (age < 0) continue;
          d += 7 * Math.exp(-age * 4) * Math.sin(age * 15) * Math.exp(-((y - r.y) * (y - r.y)) / (2 * 38 * 38));
        }
        return edge - side * d;
      };
      wingCloth(edge, side, y1, y2, outer, hem);
      // a wing that starts below the bar hangs from a batten of its own
      if (y1 > BAR + 3) { ctx.strokeStyle = COL.bar; ctx.lineWidth = 3; ctx.lineCap = 'round'; line(outer, y1, edge - side * 2, y1); }
    }
  }

  // an open palm: four small white fingers spread from her hand in a soft breath of light: a free puppet who
  // flies past takes it. Two hands that hold each other show as one white knot (the thread between them is not drawn)
  function palmMark(hx, hy, ex, ey, seed) {
    let dx = hx - ex, dy = hy - ey;
    const L = Math.hypot(dx, dy) || 1;
    dx /= L; dy /= L;
    const br = reduced ? 0.5 : 0.5 + 0.5 * Math.sin(clock * 2.6 + seed);
    glowAt(hx + dx * 3, hy + dy * 3, 13 + 2 * br, 0.2 + 0.14 * br);
    ctx.strokeStyle = '#ffffff'; ctx.lineWidth = 1.4; ctx.lineCap = 'round';
    for (const a of [-0.62, -0.2, 0.2, 0.62]) {
      const c = Math.cos(a), s = Math.sin(a), fx = dx * c - dy * s, fy = dx * s + dy * c;
      line(hx + fx * 3.4, hy + fy * 3.4, hx + fx * 7.4, hy + fy * 7.4);
    }
  }
  function clasp(x, y) { ctx.fillStyle = COL.ink; ctx.beginPath(); ctx.arc(x, y, 2.5, 0, PI2); ctx.fill(); }
  // f: a recorded frame (the rewind), else as they are now
  function drawPalms(f) {
    for (const q of world.palms) {
      const P = world.puppets[q.pid], el = q.part === I.LH ? I.LE : I.RE, s = world.strings.find((z) => z.hand && z.palm === q.id);
      if (f) {
        const md = f.meta[q.pid * 2 + 1];
        if (md === 2 || md === 4 || f.meta[q.pid * 2] <= 0.05) continue;
        const o = q.pid * 26;
        if (!s || s.id >= f.alive.length) palmMark(f.pos[o + q.part * 2], f.pos[o + q.part * 2 + 1], f.pos[o + el * 2], f.pos[o + el * 2 + 1], q.id);
        else if (f.alive[s.id]) { const a = endAt(f, s.A), b = endAt(f, s.B); clasp((a[0] + b[0]) / 2, (a[1] + b[1]) / 2); }
        continue;
      }
      if (P.mode === 'gone' || P.alpha <= 0.05) continue;
      if (q.state === 'open') palmMark(P.x[q.part], P.y[q.part], P.x[el], P.y[el], q.id);
      else if (s && s.alive) clasp((world.ex(s.A) + world.ex(s.B)) / 2, (world.ey(s.A) + world.ey(s.B)) / 2);
    }
  }

  // ---------- water ----------
  // a pool: black glass, clear at the top and darker as it goes down, under one cold white line of surface and two faint
  // lines of light under it, so that a puppet in it is seen dimmed. The surface ripples where something falls in and where
  // the water pours; the ripples are only for the eye (a little height field per pool), the play does not feel them
  const WCOL = 5, WATER_HI = 'rgba(226,236,244,0.9)', WATER_LINE = (a) => 'rgba(222,233,242,' + a + ')';
  function poolFx(q) {
    if (!q.fx) { const n = Math.max(3, Math.ceil((q.x2 - q.x1) / WCOL) + 1); q.fx = { h: new Float32Array(n), v: new Float32Array(n), n, acc: 0 }; }
    return q.fx;
  }
  function stirWater(q, x, amp, wide) {
    const f = poolFx(q), i = Math.round((x - q.x1) / WCOL);
    for (let j = -wide; j <= wide; j++) { const k = i + j; if (k >= 0 && k < f.n) f.v[k] += amp * (1 - Math.abs(j) / (wide + 1)); }
  }
  function stepWater(dt) {
    if (!world.pools.length) return;
    for (const q of world.pools) {
      const f = poolFx(q), h = f.h, v = f.v, n = f.n;
      f.acc = Math.min(f.acc + dt, 0.1);
      while (f.acc >= 1 / 60) {
        f.acc -= 1 / 60;
        for (let i = 0; i < n; i++) { const l = h[i > 0 ? i - 1 : i], r = h[i < n - 1 ? i + 1 : i]; v[i] = (v[i] + ((l + r) / 2 - h[i]) * 0.45 - h[i] * 0.03) * 0.965; }
        for (let i = 0; i < n; i++) h[i] = clamp(h[i] + v[i], -7, 7);
      }
    }
    // where a valve pours, the water is stirred all the time
    for (const h of world.handles) {
      if (h.kind !== 'valve' || !h.moving || h.target < h.pull) continue;
      const q = world.pools[h.pool];
      if (!q || reduced) continue;
      if (sideTap(h)) {
        // from below: bubbles from the inlet and a swell where they come up
        const ix = inletX(h, q), dir = ix === q.x1 ? 1 : -1;
        if (Math.random() < dt * 14 && h.y > q.y + 6) fx.push({ kind: 'bubble', x: ix + dir * (3 + Math.random() * 10), y: h.y + (Math.random() - 0.5) * 4, vx: dir * (4 + Math.random() * 6), vy: -34 - Math.random() * 22, life: 4, max: 4, size: 1.1 + Math.random() * 1.4, color: WATER_HI, top: q });
        stirWater(q, ix + dir * 14, 0.25 + Math.random() * 0.25, 2);
      } else stirWater(q, spoutX(h) + (Math.random() - 0.5) * 4, 0.5 + Math.random() * 0.5, 1);
    }
  }
  function surfAt(q, x, t) {
    const f = poolFx(q), u = clamp((x - q.x1) / WCOL, 0, f.n - 1.001), i = Math.floor(u), k = u - i;
    return q.y + f.h[i] * (1 - k) + f.h[i + 1] * k + (reduced ? 0 : 0.45 * Math.sin(x * 0.07 + t * 1.7) + 0.25 * Math.sin(x * 0.16 - t * 2.4));
  }
  function surfPath(q, t, close) {
    ctx.beginPath();
    for (let x = q.x1, k = 0; ; x = Math.min(q.x2, x + 4), k++) {
      const y = surfAt(q, x, t);
      if (k) ctx.lineTo(x, y); else ctx.moveTo(x, y);
      if (x >= q.x2) break;
    }
    if (close) { ctx.lineTo(q.x2, q.bottom); ctx.lineTo(q.x1, q.bottom); ctx.closePath(); }
  }
  function valveOf(q) { return world.handles.find((h) => h.kind === 'valve' && h.pool === q.id) || null; }
  // the pipe of a valve runs down from the bar through the wheel; at the height sy it bends over the pool's wall to the
  // spout at sx (or, with no sx, it goes straight down into the pool), above the highest mark of its water
  function spoutY(h) { if (h.sy != null) return h.sy; const q = world.pools[h.pool]; return Math.max(h.y + VALVE_R + 18, q.y0 - Math.max(...h.notches) - 16); }
  const spoutX = (h) => (h.sx != null ? h.sx : h.x);
  const MOUTH = 7;
  // a valve at the side of the pool, low down: a short pipe goes into the wall, the water comes in from below
  const sideTap = (h) => h.pipe === 'side';
  const inletX = (h, q) => (h.x < q.x1 ? q.x1 : q.x2);
  function drawWater(t) {
    for (const q of world.pools) {
      if (q.y >= q.bottom - 0.5) continue;
      // a stream from the spout while the water comes in
      const hv = valveOf(q);
      if (hv && !sideTap(hv) && hv.moving && hv.target > hv.pull) {
        const sx = spoutX(hv), sy = spoutY(hv) + MOUTH, ey = surfAt(q, sx, t), wob = reduced ? 0 : Math.sin(t * 23) * 0.5;
        ctx.strokeStyle = WATER_LINE(0.75); ctx.lineWidth = 1.8; ctx.lineCap = 'butt';
        ctx.beginPath(); ctx.moveTo(sx, sy + 1); ctx.quadraticCurveTo(sx + wob, (sy + ey) / 2, sx - wob, ey); ctx.stroke();
      }
      const g = ctx.createLinearGradient(0, q.y, 0, q.bottom);
      g.addColorStop(0, 'rgba(12,16,22,0.3)'); g.addColorStop(1, 'rgba(4,6,10,0.66)');
      ctx.fillStyle = g; surfPath(q, t, true); ctx.fill();
      ctx.lineCap = 'round'; ctx.lineJoin = 'round';
      // the glass: two faint lines of light under the surface, following it
      ctx.save(); ctx.beginPath(); ctx.rect(q.x1 + 6, q.y - 8, q.x2 - q.x1 - 12, q.bottom - q.y + 8); ctx.clip();
      for (const [dy, a] of [[4.5, 0.13], [10, 0.06]]) {
        if (q.y + dy > q.bottom - 3) continue;
        ctx.strokeStyle = WATER_LINE(a); ctx.lineWidth = 1; ctx.save(); ctx.translate(0, dy); surfPath(q, t, false); ctx.stroke(); ctx.restore();
      }
      ctx.restore();
      ctx.strokeStyle = WATER_LINE(0.92); ctx.lineWidth = 1.3; surfPath(q, t, false); ctx.stroke();
      // the marks the valve clicks into, on both sides of the pool; the one it is going to, brighter
      if (hv) {
        ctx.lineWidth = 1.3; ctx.lineCap = 'butt';
        for (const n of hv.notches) {
          const y = q.y0 - n, on = Math.abs(n - hv.target) < 0.5;
          ctx.strokeStyle = on ? COL.light : COL.thing;
          line(q.x1 + 1, y, q.x1 + 7, y); line(q.x2 - 7, y, q.x2 - 1, y);
        }
      }
    }
  }
  // a valve: a pipe down from the bar to the water, a hand wheel on it, a white ring on the wheel's rim
  function drawValve(h, k, pull) {
    const q = world.pools[h.pool];
    if (!q) return;
    ctx.lineCap = 'butt'; ctx.lineJoin = 'round';
    ctx.strokeStyle = COL.bar; ctx.lineWidth = 5;
    if (sideTap(h)) {
      // a short pipe into the wall, with a flange where it goes in
      const ix = inletX(h, q), dir = ix === q.x1 ? -1 : 1, face = ix + dir * 2 * C.PLAT_R;
      line(h.x, h.y, ix + dir * C.PLAT_R, h.y);
      ctx.lineWidth = 4; line(face + dir * 2, h.y - 6, face + dir * 2, h.y + 6);
    } else {
      const sy = spoutY(h), sx = spoutX(h), rr = 7;
      ctx.beginPath(); ctx.moveTo(h.x, BAR + 2);
      if (Math.abs(sx - h.x) < 1) ctx.lineTo(h.x, sy + MOUTH);
      else { ctx.lineTo(h.x, sy - rr); ctx.arcTo(h.x, sy, h.x + Math.sign(sx - h.x) * rr, sy, rr); ctx.arcTo(sx, sy, sx, sy + rr, rr); ctx.lineTo(sx, sy + MOUTH); }
      ctx.stroke();
      // the spout's lip
      ctx.lineWidth = 4; line(sx - 4.6, sy + MOUTH, sx + 4.6, sy + MOUTH);
    }
    ctx.lineCap = 'round';
    // the marks it clicks into: grey dots round the wheel, and the way to the next one until it has been turned
    stopDots(h, VALVE_R + 9.5);
    turnHint(h, pull, VALVE_R + 9.5);
    // a solid hand wheel: a thick grey rim on four spokes, a light hub
    const a = winchAng(h, pull), kn = knobOf(h, pull);
    ctx.strokeStyle = litAt(h.x, h.y); ctx.lineWidth = 4.5; ctx.beginPath(); ctx.arc(h.x, h.y, VALVE_R, 0, PI2); ctx.stroke();
    ctx.lineWidth = 3;
    for (let j = 0; j < 4; j++) { const b = a + (j * Math.PI) / 2; line(h.x, h.y, h.x + Math.cos(b) * VALVE_R, h.y + Math.sin(b) * VALVE_R); }
    ctx.fillStyle = COL.light; ctx.beginPath(); ctx.arc(h.x, h.y, 4, 0, PI2); ctx.fill();
    knob(h, k, kn);
  }

  // a carriage: a grey block with round corners, in the current fill
  function carriage(x, y, w, h) {
    ctx.beginPath(); ctx.moveTo(x + 3, y); ctx.lineTo(x + w - 3, y); ctx.quadraticCurveTo(x + w, y, x + w, y + 3); ctx.lineTo(x + w, y + h - 3); ctx.quadraticCurveTo(x + w, y + h, x + w - 3, y + h); ctx.lineTo(x + 3, y + h); ctx.quadraticCurveTo(x, y + h, x, y + h - 3); ctx.lineTo(x, y + 3); ctx.quadraticCurveTo(x, y, x + 3, y); ctx.fill();
  }
  // how long the blades of a pair of shears are: the handles are made to match
  const snipLen = (ri) => { let s = 0, n = 0; for (const b of world.blades) if (b.rig === ri) { s += Math.hypot(b.x2 - b.x1, b.y2 - b.y1); n++; } return n ? s / n : 76; };
  // the puppeteer's machinery: carriages riding the bar, wheels turning
  function drawRigs(t) {
    const rigs = world.rigs || [];
    if (!rigs.length) return;
    rigs.forEach((rig, ri) => {
      const p = C.rigPos(rig, world.rigT(ri, t));
      if (rig.hand) { drawHand(rig, ri, p, t); return; }
      if (rig.t === 'car') { drawCar(rig, ri, p); return; }
      if (rig.t === 'yank') { drawYank(rig, ri, p, t); return; }
      if (rig.t === 'snip') {
        // shears: they hang on a thin rod from the bar, as everything hung from it does; the half behind is drawn here,
        // under the strings, and the half in front over them (drawSnipsFront), so the thread runs between the blades
        ctx.lineCap = 'round'; ctx.lineJoin = 'round';
        ctx.strokeStyle = COL.bar; ctx.lineWidth = 3; line(rig.cx, BAR, rig.cx, rig.cy - 3.6);
        snipHalf(rig, ri, p, -1);
        return;
      }
      if (rig.plat) {
        // a seat on a wheel: the faint circle it goes round (rails and posts of other moving ledges are drawn under them)
        if (rig.t === 'wheel') { ctx.strokeStyle = COL.faint; ctx.lineWidth = 2; ctx.beginPath(); ctx.arc(rig.cx, rig.cy, rig.r, 0, PI2); ctx.stroke(); }
        return;
      }
      if (rig.t === 'wheel') {
        // a wheel on a post from the bar: a thick grey rim on three spokes, a lighter hub with a dark axle
        ctx.lineCap = 'round';
        ctx.strokeStyle = COL.bar; ctx.lineWidth = 3; line(rig.cx, BAR, rig.cx, rig.cy);
        ctx.strokeStyle = litAt(rig.cx, rig.cy); ctx.lineWidth = 5;
        ctx.beginPath(); ctx.arc(rig.cx, rig.cy, rig.r, 0, PI2); ctx.stroke();
        ctx.lineWidth = 3.5;
        for (let k = 0; k < 3; k++) { const a = p[2] + (k * PI2) / 3; line(rig.cx, rig.cy, rig.cx + Math.cos(a) * rig.r, rig.cy + Math.sin(a) * rig.r); }
        ctx.fillStyle = COL.cable; ctx.beginPath(); ctx.arc(rig.cx, rig.cy, 5.5, 0, PI2); ctx.fill();
        ctx.fillStyle = COL.faint; ctx.beginPath(); ctx.arc(rig.cx, rig.cy, 1.8, 0, PI2); ctx.fill();
      } else {
        // a carriage: a grey block riding its track, the stretch of bar it travels
        const w = 26, h = 8, x = p[0] - w / 2, y = p[1] - h / 2;
        ctx.lineCap = 'round'; ctx.strokeStyle = COL.bar; ctx.lineWidth = 3;
        line(Math.min(rig.x0, rig.x1) - w / 2, p[1], Math.max(rig.x0, rig.x1) + w / 2, p[1]);
        ctx.fillStyle = litAt(p[0], p[1]); carriage(x, y, w, h);
      }
    });
  }
  // a carriage in hand: a grey carriage on its stretch of bar, the marks it clicks into under the bar, and a white ring
  // hanging from it on a short cord: lead the ring and the carriage follows at its own pace
  const CAR_RING = 26;
  function drawCar(rig, ri, p) {
    ctx.lineCap = 'round';
    const marks = rig.notches || [rig.x0], lo = Math.min(...marks), hi = Math.max(...marks), y = p[1];
    ctx.strokeStyle = COL.bar; ctx.lineWidth = 3; line(lo - 13, y, hi + 13, y);
    // the marks it clicks into: grey studs on its track; it covers the one it stands at
    ctx.fillStyle = COL.thing;
    for (const n of marks) { ctx.beginPath(); ctx.arc(n, y, 2.4, 0, PI2); ctx.fill(); }
    const w = 26, h = 8;
    ctx.fillStyle = litAt(p[0], y); carriage(p[0] - w / 2, y - h / 2, w, h);
    ctx.strokeStyle = COL.cable; ctx.lineWidth = 2; line(p[0], y + 4, p[0], y + CAR_RING - 6.5);
    const gb = [...grabs.values()].find((g) => g.car === ri);
    if (gb) {
      ctx.fillStyle = 'rgba(242,238,236,0.14)'; ctx.beginPath(); ctx.arc(p[0], y + CAR_RING, 13, 0, PI2); ctx.fill();
      ctx.save(); ctx.setLineDash([2, 4]); ctx.strokeStyle = 'rgba(242,238,236,0.35)'; ctx.lineWidth = 1.1; line(p[0], y + CAR_RING, gb.fx, y + CAR_RING); ctx.restore();
    }
    if (!gb) ringPing(p[0], y + CAR_RING, rig.used, ri * 1.1 + 0.8);
    ctx.strokeStyle = COL.ink; ctx.lineWidth = 1.8; ctx.beginPath(); ctx.arc(p[0], y + CAR_RING, 6.5, 0, PI2); ctx.stroke();
  }
  // what carries a moving ledge, drawn under it: a rail a door rolls along, a post that lifts a lift, a slot a wall
  // slides in
  function drawMoverTracks() {
    for (const m of world.movers) {
      const rig = world.rigs[m.rig];
      if (rig.t !== 'slide' && rig.t !== 'line') continue;
      const yA = rig.y0 != null ? rig.y0 : rig.y != null ? rig.y : BAR, yB = rig.y1 != null ? rig.y1 : yA;
      const E0 = [rig.x0, yA], E1 = [rig.x1 != null ? rig.x1 : rig.x0, yB], pl = world.platforms[m.pl];
      const at = (E) => [m.x1 + E[0] - m.a0[0], m.y1 + E[1] - m.a0[1], m.x2 + E[0] - m.a0[0], m.y2 + E[1] - m.a0[1]];
      const A = at(E0), B = at(E1), flat = Math.abs(pl.x2 - pl.x1) >= Math.abs(pl.y2 - pl.y1), across = Math.abs(E1[0] - E0[0]) >= Math.abs(E1[1] - E0[1]);
      ctx.lineCap = 'round';
      if (flat && across) {
        // a rail under the ledge, its whole way long, and two short legs from the ledge down onto it
        const yr = Math.max(A[1], A[3]) + 10, xl = Math.min(A[0], A[2], B[0], B[2]), xr = Math.max(A[0], A[2], B[0], B[2]);
        ctx.strokeStyle = COL.bar; ctx.lineWidth = 3; line(xl, yr, xr, yr);
        ctx.lineWidth = 2; line(xl, yr - 3.5, xl, yr + 3.5); line(xr, yr - 3.5, xr, yr + 3.5);
        ctx.strokeStyle = COL.thing; ctx.lineWidth = 3;
        for (const f of [0.18, 0.82]) { const x = pl.x1 + (pl.x2 - pl.x1) * f, y = pl.y1 + (pl.y2 - pl.y1) * f; line(x, y + 4, x, yr - 1); }
      } else if (flat) {
        // a lift: a post under it that slides out of a sleeve standing below its lowest place
        const cx = (pl.x1 + pl.x2) / 2, cy = (pl.y1 + pl.y2) / 2, base = Math.max(A[1], A[3], B[1], B[3]) + 34;
        ctx.strokeStyle = COL.thing; ctx.lineWidth = 3; line(cx, cy + 4, cx, base - 24);
        ctx.strokeStyle = COL.bar; ctx.lineWidth = 8; line(cx, base - 24, cx, base);
        ctx.lineWidth = 3; line(cx - 13, base, cx + 13, base);
      } else {
        // a wall that slides: the dark slot it runs in, behind it
        const xs = (pl.x1 + pl.x2) / 2, top = Math.min(A[1], A[3], B[1], B[3]), bot = Math.max(A[1], A[3], B[1], B[3]);
        ctx.strokeStyle = COL.faint; ctx.lineWidth = 3; line(xs, top, xs, bot);
      }
    }
  }
  // a vaga that is jerked from above: a grey control bar on a grey cable that runs the way it is jerked and fades into
  // the dark, like the puppeteer's forearm; a moment before each jerk the cable tightens and the vaga shivers
  function drawYank(rig, ri, p, t) {
    let half = 16;
    for (const s of world.strings) if (s.rig === ri) half = Math.max(half, Math.abs(s.rdx || 0) + 7);
    const T = rig.T || 2.4, rt = world.rigT(ri, t), tau = ((((rt / T + (rig.ph || 0)) % 1) + 1) % 1) * T;
    // the last moment before a jerk: the lamp on the sleeve brightens and the vaga shivers
    const pre = world.rigT0[ri] === Infinity ? 0 : clamp((tau - (T - 0.6)) / 0.6, 0, 1), jerk = tau < 0.2 ? 1 - tau / 0.2 : 0;
    const x = p[0] + (pre > 0.4 && !reduced ? Math.sin(t * 95) * 0.9 * (pre - 0.4) / 0.6 : 0), y = p[1];
    const sl = C.yankSleeve(rig), ux = sl[2] - sl[0], uy = sl[3] - sl[1], ls = Math.hypot(ux, uy) || 1;
    ctx.lineCap = 'round';
    // the bracket that hangs the sleeve from the bar
    if (sl[3] > BAR + 3) { ctx.strokeStyle = COL.bar; ctx.lineWidth = 3; line(sl[2], BAR, sl[2], sl[3]); }
    // the rod from the vaga up into the sleeve, then the sleeve over it, a lighter collar at its mouth
    ctx.strokeStyle = COL.light; ctx.lineWidth = 2.6; line(x, y - 7, sl[0] + (ux / ls) * 6, sl[1] + (uy / ls) * 6);
    ctx.strokeStyle = litAt((sl[0] + sl[2]) / 2, (sl[1] + sl[3]) / 2); ctx.lineWidth = 10; line(sl[0], sl[1], sl[2], sl[3]);
    ctx.strokeStyle = COL.cable; ctx.lineWidth = 3; line(sl[0] - (uy / ls) * 5, sl[1] + (ux / ls) * 5, sl[0] + (uy / ls) * 5, sl[1] - (ux / ls) * 5);
    // the lamp: dark between jerks, brightening as the next one comes, white at the jerk
    const lx = sl[0] + (ux / ls) * Math.min(ls - 4, 10), ly = sl[1] + (uy / ls) * Math.min(ls - 4, 10), lv = Math.max(pre * pre, jerk);
    ctx.fillStyle = 'rgba(255,255,255,' + (0.12 + 0.85 * lv).toFixed(3) + ')'; ctx.beginPath(); ctx.arc(lx, ly, 2.4, 0, PI2); ctx.fill();
    if (lv > 0.5) { ctx.fillStyle = 'rgba(255,255,255,' + (0.25 * (lv - 0.5) * 2).toFixed(3) + ')'; ctx.beginPath(); ctx.arc(lx, ly, 6, 0, PI2); ctx.fill(); }
    // the bar and a short cross-piece, like a puppeteer's control
    ctx.strokeStyle = litAt(x, y); ctx.lineWidth = 5; line(x - half, y, x + half, y);
    ctx.lineWidth = 4; line(x, y - 7, x, y + 7);
  }

  // ---------- the puppeteer's glove ----------
  // One glove wherever the puppeteer is seen: an ivory dress glove on a black sleeve, as in a black theatre. It is a small
  // skeleton in three dimensions drawn flat: every phalanx a tapered capsule whose outline is its shadow on the screen,
  // toned by how far its back turns to the light, with a darker crescent on its far side. The fingers bend at their three
  // joints in depth, so a closing hand foreshortens and darkens as a real one does, and they grow out of the row of
  // knuckles that ends the back of the hand. The thumb is all of a piece from the wrist, behind the back of the hand.
  // Hand space: x right, y down, z towards us. A right hand seen from its back: the fingers point +y, the thumb is on the
  // +x side, the palm faces -z.
  const G3 = (() => {
    const add = (a, b) => [a[0] + b[0], a[1] + b[1], a[2] + b[2]];
    const sub = (a, b) => [a[0] - b[0], a[1] - b[1], a[2] - b[2]];
    const mul = (a, k) => [a[0] * k, a[1] * k, a[2] * k];
    const dot = (a, b) => a[0] * b[0] + a[1] * b[1] + a[2] * b[2];
    const cross = (a, b) => [a[1] * b[2] - a[2] * b[1], a[2] * b[0] - a[0] * b[2], a[0] * b[1] - a[1] * b[0]];
    const norm = (a) => { const l = Math.hypot(a[0], a[1], a[2]) || 1; return [a[0] / l, a[1] / l, a[2] / l]; };
    const rx = (p, a) => { const c = Math.cos(a), s = Math.sin(a); return [p[0], p[1] * c - p[2] * s, p[1] * s + p[2] * c]; };
    const ry = (p, a) => { const c = Math.cos(a), s = Math.sin(a); return [p[0] * c + p[2] * s, p[1], -p[0] * s + p[2] * c]; };
    const rz = (p, a) => { const c = Math.cos(a), s = Math.sin(a); return [p[0] * c - p[1] * s, p[0] * s + p[1] * c, p[2]]; };
    const rot = (v, k, a) => { const c = Math.cos(a), s = Math.sin(a); return add(add(mul(v, c), mul(cross(k, v), s)), mul(k, dot(k, v) * (1 - c))); };
    const D = Math.PI / 180;
    // the four fingers, index to little: the knuckle, the three phalanges, the radii from the knuckle to the tip, and how far
    // each fans out from the middle of the hand when the hand opens
    const FING = [
      { at: [5.5, 16.2, 0.7], len: [7.6, 4.6, 3.6], r: [2.25, 2.05, 1.9, 1.66], sp: -11 },
      { at: [1.85, 17.0, 1.1], len: [8.3, 5.2, 3.9], r: [2.35, 2.15, 2.0, 1.76], sp: -3 },
      { at: [-1.85, 16.5, 0.9], len: [7.8, 4.9, 3.7], r: [2.2, 2.0, 1.86, 1.64], sp: 5 },
      { at: [-5.2, 15.0, 0.3], len: [6.2, 3.9, 3.3], r: [1.95, 1.8, 1.68, 1.5], sp: 13 },
    ];
    // the thumb: its root by the wrist, under the edge of the back of the hand, its long bone and its two short broad ones
    // with a round end; the radii from the root to the tip
    const THUMB = { at: [3.8, 2.6, -1.6], len: [8.0, 5.6, 4.4], r: [2.5, 2.65, 2.4, 2.05] };
    // the directions of its three bones, open (out from the index finger and a little in front of the palm, the end bent
    // in a little) and shut (its knuckle out at the side of the fist, round the bar and under it towards the fingers)
    const TH_OPEN = [[0.62, 0.74, -0.25], [0.42, 0.85, -0.3], [0.12, 0.95, -0.3]].map(norm);
    const TH_SHUT = [[0.5, 0.8, -0.33], [0.05, 0.72, -0.69], [-0.35, 0.86, 0.36]].map(norm);
    // the side of the thumb that we see: its nail side turns out from the hand as much as towards us
    const TH_OUT = [0.8, -0.1, 0.6];
    // the angles of the knuckle, middle and end joints of a finger closed in a fist
    const CURL = [66, 92, 56];
    function finger(f, c, spread) {
      const u = norm(rz([0, 1, 0], f.sp * D * (0.3 + 0.7 * spread)));
      const n = [0, 0, -1];
      // a closing finger: the middle joint leads, the knuckle and the end joint follow; a relaxed one is never quite straight
      const th = [CURL[0] * D * Math.min(1, c * 1.04) + 7 * D * (1 - c), CURL[1] * D * c + 13 * D * (1 - c), CURL[2] * D * Math.pow(c, 1.3) + 8 * D * (1 - c)];
      const pts = [f.at], backs = [];
      let T = 0;
      for (let k = 0; k < 3; k++) {
        T += th[k];
        const d = add(mul(u, Math.cos(T)), mul(n, Math.sin(T)));
        pts.push(add(pts[k], mul(d, f.len[k])));
        backs.push(add(mul(n, -Math.cos(T)), mul(u, Math.sin(T))));
      }
      return { pts, backs };
    }
    // the thumb from open (t = 0) to shut (1): each bone turns from the one pose to the other, the end ones a little later
    function thumbFree(t) {
      const ds = [0, 1, 2].map((k) => { const u = Math.max(0, Math.min(1, t * 1.15 - k * 0.075)); return norm(add(mul(TH_OPEN[k], 1 - u), mul(TH_SHUT[k], u))); });
      const pts = [THUMB.at];
      for (let k = 0; k < 3; k++) pts.push(add(pts[k], mul(ds[k], THUMB.len[k])));
      return { pts, backs: ds.map((d) => norm(sub(TH_OUT, mul(d, dot(TH_OUT, d))))) };
    }
    // where a bar of radius rb lies in the closed middle finger: on the bisector of its middle joint, touching both phalanges
    function gripCentre(fingers, rb) {
      const P = fingers[1].pts, r = FING[1].r[1];
      const a = norm(sub(P[0], P[1])), b = norm(sub(P[2], P[1]));
      const bis = norm(add(a, b)), half = Math.acos(Math.max(-1, Math.min(1, dot(a, b)))) / 2;
      return add(P[1], mul(bis, (rb + r) / Math.sin(half)));
    }
    // a hand: the curl of each finger (index to little), how far they fan out, and the thumb. On a bar (o.bar = its radius)
    // the thumb goes round the bar (lift 0) or lets go of it and comes open (1); otherwise it comes in with o.thumb (0 out
    // to the side .. 1 shut)
    function hand(o) {
      const fingers = FING.map((f, i) => finger(f, o.c[i], o.spread || 0));
      const out = { fingers, thumb: null, pivot: [0, 0, 0] };
      const tilt = o.tilt || 0;
      if (o.bar != null) {
        // the bar lies where the closed middle finger would hold it, whatever the fingers are doing just now
        const C = gripCentre(FING.map((f) => finger(f, 1, o.spread || 0)), o.bar);
        C[0] = 0.6;
        out.pivot = rx(C, tilt);
        // the thumb goes round the bar, down the side of the fist; lifted (o.lift up to 1) it lets go and comes open
        out.thumb = thumbFree(1 - (o.lift || 0));
      } else out.thumb = thumbFree(o.thumb || 0);
      return out;
    }
    return { add, sub, mul, dot, cross, norm, rx, ry, rz, D, FING, THUMB, hand };
  })();

  const GLOVE_LIT = [236, 231, 222], GLOVE_DARK = [100, 95, 88];
  const gloveTone = (k) => 'rgb(' + GLOVE_DARK.map((v, i) => Math.round(v + (GLOVE_LIT[i] - v) * clamp(k, 0, 1))).join(',') + ')';
  // the light on the stage comes from above, a little from the left and from the front; in the screen, the side of a limb
  // that faces it lies up and to the left
  const GLOVE_LIGHT = G3.norm([-0.25, -0.62, 0.74]);
  const GLX = -0.37, GLY = -0.93;
  // a tapered capsule from (x1, y1), r1 thick, to (x2, y2), r2 thick: its outline runs along the common tangents
  function gloveCapsule(x1, y1, x2, y2, r1, r2) {
    const dx = x2 - x1, dy = y2 - y1, L = Math.hypot(dx, dy);
    ctx.beginPath();
    if (L < Math.abs(r1 - r2) + 0.01) { const big = r1 > r2; ctx.arc(big ? x1 : x2, big ? y1 : y2, Math.max(r1, r2), 0, PI2); ctx.fill(); return; }
    const a = Math.atan2(dy, dx), h = Math.PI / 2 + Math.asin(clamp((r1 - r2) / L, -1, 1));
    ctx.arc(x1, y1, r1, a + h, a - h); ctx.arc(x2, y2, r2, a - h, a + h); ctx.closePath(); ctx.fill();
  }
  // lay a hand out on the screen: tilted towards us by o.tilt, mirrored into a left hand if o.mirror, then turned about its
  // pivot (the bar it holds) by o.ang in the screen, at (o.x, o.y), o.s to a unit. Its parts come out with depth and tone
  function gloveLayout(m, o) {
    const mx = o.mirror ? -1 : 1, tilt = o.tilt || 0;
    const T = (p) => { const q = G3.sub(G3.rx(p, tilt), m.pivot); q[0] *= mx; return G3.rz(q, o.ang || 0); };
    const place = (p) => { const q = T(p); return [o.x + q[0] * o.s, o.y + q[1] * o.s, q[2] * o.s]; };
    const dirOf = (d) => { const q = G3.rx(d, tilt); q[0] *= mx; return G3.rz(q, o.ang || 0); };
    const shade = (n) => 0.5 + 0.6 * G3.dot(dirOf(n), GLOVE_LIGHT);
    const parts = [];
    const chain = (c, radii, kind, fi) => {
      for (let k = 0; k < 3; k++) {
        const a = place(c.pts[k]), b = place(c.pts[k + 1]);
        parts.push({ kind, fi, k, a, b, ra: radii[k] * o.s, rb: radii[k + 1] * o.s, z: (a[2] + b[2]) / 2, tone: shade(c.backs[k]) });
      }
    };
    m.fingers.forEach((f, i) => chain(f, G3.FING[i].r, 'finger', i));
    // the thumb is one piece from its root by the wrist to its end, behind the back of the hand and the fingers: we see
    // the side of it that comes out from under the edge of the back of the hand
    const th = m.thumb, TR = G3.THUMB.r;
    const thumb = { pts: th.pts.map(place), r: TR.map((r) => r * o.s), tone: shade(th.backs[1]) };
    const kn = G3.FING.map((f) => ({ c: place(f.at), r: (f.r[0] + 0.3) * o.s }));
    const w0 = place([0, 0, 0]), w1 = place([0, 16, 0]), al = Math.hypot(w1[0] - w0[0], w1[1] - w0[1]) || 1;
    const lerp3 = (p, q, k) => G3.add(p, G3.mul(G3.sub(q, p), k));
    const f0 = m.fingers[0].pts;
    const web = { m: place(th.pts[1]), w: place(lerp3(th.pts[1], th.pts[2], 0.42)), k: place(lerp3(f0[0], f0[1], 0.22)), kc: place(G3.FING[0].at) };
    const back = { kn, axis: [(w1[0] - w0[0]) / al, (w1[1] - w0[1]) / al], tone: shade([0, 0, 1]), s: o.s, web,
      wrist: [place([4.6, 0.4, -0.4]), place([-4.6, 0.4, -0.4])],
      sides: [place([6.2, 9.4, -0.5]), place([-6.4, 10.4, -0.2])],
      stitches: [-1, 0, 1].map((k) => [place([k * 1.9, 3.4, 0.75]), place([k * 2.8, 11.0, 1.05])]) };
    return { parts, back, thumb, wrist: w0, s: o.s };
  }
  // the lower one of the two points where knuckles a and b cross (the valley between them)
  function gloveValley(a, b, down) {
    const dx = b.c[0] - a.c[0], dy = b.c[1] - a.c[1], d = Math.hypot(dx, dy) || 1;
    const x = (d * d + a.r * a.r - b.r * b.r) / (2 * d), h = Math.sqrt(Math.max(0, a.r * a.r - x * x));
    const mx = a.c[0] + (dx * x) / d, my = a.c[1] + (dy * x) / d, nx = -dy / d, ny = dx / d;
    const p1 = [mx + nx * h, my + ny * h], p2 = [mx - nx * h, my - ny * h];
    return (p1[0] - p2[0]) * down[0] + (p1[1] - p2[1]) * down[1] > 0 ? p1 : p2;
  }
  // round a knuckle from angle a0 to a1 the way that passes over its finger's side
  function gloveArcCw(a0, a1, ax) {
    let d = a1 - a0;
    while (d <= -Math.PI) d += PI2;
    while (d > Math.PI) d -= PI2;
    const mid = (s) => { const m = a0 + s / 2; return Math.cos(m) * ax[0] + Math.sin(m) * ax[1]; };
    return mid(d > 0 ? d : d + PI2) > mid(d > 0 ? d - PI2 : d);
  }
  // the back of the hand: from the wrist down its two edges to the row of knuckles, and round the knuckles valley to valley
  function gloveBackPath(B) {
    const kn = B.kn, ax = B.axis, ang = (c, p) => Math.atan2(p[1] - c[1], p[0] - c[0]);
    const row = [kn[0].c[0] - kn[3].c[0], kn[0].c[1] - kn[3].c[1]], rl = Math.hypot(row[0], row[1]) || 1;
    const lf = [kn[3].c[0] - (row[0] / rl) * kn[3].r, kn[3].c[1] - (row[1] / rl) * kn[3].r];
    const rf = [kn[0].c[0] + (row[0] / rl) * kn[0].r, kn[0].c[1] + (row[1] / rl) * kn[0].r];
    ctx.beginPath();
    ctx.moveTo(B.wrist[1][0], B.wrist[1][1]);
    ctx.quadraticCurveTo(B.sides[1][0], B.sides[1][1], lf[0], lf[1]);
    let from = ang(kn[3].c, lf);
    for (let i = 3; i >= 0; i--) {
      const K = kn[i], v = i > 0 ? gloveValley(K, kn[i - 1], ax) : rf, to = ang(K.c, v);
      ctx.arc(K.c[0], K.c[1], K.r, from, to, !gloveArcCw(from, to, ax));
      if (i > 0) from = ang(kn[i - 1].c, v);
    }
    ctx.quadraticCurveTo(B.sides[0][0], B.sides[0][1], B.wrist[0][0], B.wrist[0][1]);
    ctx.closePath();
  }
  // the back of the hand
  function gloveBackFill(B) { gloveBackPath(B); ctx.fill(); }
  // the thumb, all of a piece: its three bones as capsules in one fill, so that it bends without seams
  function gloveThumbFill(T, dx, dy, k) {
    const P = T.pts, r = T.r;
    for (let i = 0; i < 3; i++) gloveCapsule(P[i][0] + dx, P[i][1] + dy, P[i + 1][0] + dx, P[i + 1][1] + dy, r[i] * k, r[i + 1] * k);
  }
  function gloveThumb(L) {
    const T = L.thumb, d = T.r[3] * 0.2;
    ctx.fillStyle = gloveTone(T.tone - 0.3); gloveThumbFill(T, 0, 0, 1);
    ctx.fillStyle = gloveTone(T.tone); gloveThumbFill(T, GLX * d, GLY * d, 0.92);
  }
  // the web between the thumb and the index finger, in the shadow between them: it is drawn first, under them both and
  // the back of the hand, and its edge hangs in a curve from the one to the other
  function gloveWebPath(B) {
    const W = B.web, mid = [(W.w[0] + W.k[0]) / 2, (W.w[1] + W.k[1]) / 2];
    const q = [mid[0] + (W.m[0] - mid[0]) * 0.45, mid[1] + (W.m[1] - mid[1]) * 0.45];
    ctx.beginPath(); ctx.moveTo(W.m[0], W.m[1]); ctx.lineTo(W.w[0], W.w[1]); ctx.quadraticCurveTo(q[0], q[1], W.k[0], W.k[1]); ctx.lineTo(W.kc[0], W.kc[1]); ctx.closePath();
  }
  function gloveWeb(L) {
    const B = L.back, u = 0.22 * B.s, k = L.thumb.tone - 0.14;
    ctx.fillStyle = gloveTone(k - 0.3); gloveWebPath(B); ctx.fill();
    ctx.save(); ctx.translate(GLX * u, GLY * u); ctx.fillStyle = gloveTone(k); gloveWebPath(B); ctx.fill(); ctx.restore();
  }
  function gloveBack(B) {
    const u = 0.22 * B.s;
    ctx.fillStyle = gloveTone(B.tone - 0.3); gloveBackFill(B);
    ctx.save(); ctx.translate(GLX * u, GLY * u); ctx.fillStyle = gloveTone(B.tone); gloveBackFill(B); ctx.restore();
    // the three stitched points of a dress glove
    ctx.strokeStyle = gloveTone(B.tone - 0.17); ctx.lineWidth = 0.25 + 0.09 * B.s; ctx.lineCap = 'round';
    for (const [a, b] of B.stitches) { ctx.beginPath(); ctx.moveTo(a[0], a[1]); ctx.lineTo(b[0], b[1]); ctx.stroke(); }
  }
  function glovePart(p) {
    ctx.fillStyle = gloveTone(p.tone - 0.3);
    gloveCapsule(p.a[0], p.a[1], p.b[0], p.b[1], p.ra, p.rb);
    const d = Math.min(p.ra, p.rb) * 0.2;
    ctx.fillStyle = gloveTone(p.tone);
    gloveCapsule(p.a[0] + GLX * d, p.a[1] + GLY * d, p.b[0] + GLX * d, p.b[1] + GLY * d, p.ra - d, p.rb - d);
  }
  function gloveParts(L, keep) {
    const ps = L.parts.filter(keep || (() => true)).sort((a, b) => a.z - b.z);
    for (const p of ps) glovePart(p);
  }
  // the cuff of the glove and the black sleeve that goes into it. The forearm comes down the screen against f (a unit
  // vector up the arm) to the wrist w; its round sections show as ellipses e as deep as they are wide. The cuff is a band
  // a little flared at its open end, where the sleeve goes into it: the sleeve comes out of the far side of its rim
  function gloveArm(w, f, s, e, len, tone) {
    const n = [-f[1], f[0]], rot = Math.atan2(n[1], n[0]);
    const R0 = 4.8 * s, R1 = 5.3 * s, Lc = 2.6 * s, top = [w[0] + f[0] * Lc, w[1] + f[1] * Lc];
    const end = [w[0] + f[0] * len, w[1] + f[1] * len], Rs = 4.6 * s, Rt = 6.2 * s;
    // the band between the near halves of the rim at the wrist and of the open end
    const cuffPath = (dx, dy, k) => {
      ctx.beginPath();
      ctx.ellipse(w[0] + dx, w[1] + dy, R0 * k, R0 * e * k, rot, 0, Math.PI, false);
      ctx.ellipse(top[0] + dx, top[1] + dy, R1 * k, R1 * e * k, rot, Math.PI, 0, true);
      ctx.closePath();
    };
    const sleevePath = () => {
      ctx.beginPath();
      ctx.moveTo(w[0] - n[0] * Rs, w[1] - n[1] * Rs); ctx.lineTo(end[0] - n[0] * Rt, end[1] - n[1] * Rt);
      ctx.lineTo(end[0] + n[0] * Rt, end[1] + n[1] * Rt); ctx.lineTo(w[0] + n[0] * Rs, w[1] + n[1] * Rs);
      ctx.closePath();
    };
    const rimPath = () => { ctx.beginPath(); ctx.ellipse(top[0], top[1], R1, R1 * e, rot, 0, PI2); };
    return {
      tie: [w[0] + f[0] * Lc * 0.5, w[1] + f[1] * Lc * 0.5],
      // the inside of the cuff's far rim, and the sleeve going into it
      sleeve() {
        ctx.fillStyle = gloveTone(tone - 0.42); rimPath(); ctx.fill();
        ctx.fillStyle = COL.faint; sleevePath(); ctx.fill();
      },
      cuff() {
        const u = 0.2 * s;
        ctx.fillStyle = gloveTone(tone - 0.3); cuffPath(0, 0, 1); ctx.fill();
        ctx.fillStyle = gloveTone(tone); cuffPath(GLX * u, GLY * u, 0.97); ctx.fill();
      },
      // the outline alone, in the current fill (for shadows)
      shape() { sleevePath(); ctx.fill(); rimPath(); ctx.fill(); cuffPath(0, 0, 1); ctx.fill(); },
    };
  }
  // the whole glove's outline in the current fill of ctx, for its shadow
  function gloveShape(L, arm) {
    gloveWebPath(L.back); ctx.fill();
    gloveThumbFill(L.thumb, 0, 0, 1);
    for (const p of L.parts) gloveCapsule(p.a[0], p.a[1], p.b[0], p.b[1], p.ra, p.rb);
    gloveBackFill(L.back);
    arm.shape();
  }
  // game units to a unit of the glove's skeleton, on the stage
  const GS = 1.32;
  const DEG = Math.PI / 180;
  const smooth01 = (u) => { u = clamp(u, 0, 1); return u * u * (3 - 2 * u); };
  // how much light the front of a forearm takes: it leans away from us by lean and is turned by fa in the screen
  const armTone = (fa, lean) => 0.5 + 0.6 * G3.dot(G3.rz([0, Math.sin(lean), Math.cos(lean)], fa), GLOVE_LIGHT);
  // with two hands on the stage, the one on the right is his left hand
  const handMirror = (rig, ri) => (world.rigs || []).some((r, k) => k !== ri && r.hand && r.cx < rig.cx);
  // the glove closed on a bar at (x, y), turned with it by a. pose: the curl of each finger, the tilt of the hand towards
  // us, the thumb (0 round the bar .. 1 let go of it), the forearm's turn fa in the screen and its lean away from us. The
  // sleeve goes up armLen, or into the flies
  function barGlove(x, y, a, pose, s, armLen, mirror) {
    const tilt = pose.tilt;
    const m = G3.hand({ c: pose.c, spread: pose.spread == null ? 0.15 : pose.spread, bar: 2.5 / GS, lift: pose.thumb, tilt });
    const L = gloveLayout(m, { x, y, s, tilt, ang: a, mirror });
    const fa = pose.fa, f = [Math.sin(fa), -Math.cos(fa)], lean = pose.lean == null ? 0.3 : pose.lean;
    const len = armLen != null ? armLen : Math.max(10 * s, (L.wrist[1] - (BAR - 26)) / Math.max(0.35, Math.cos(fa)));
    return { L, arm: gloveArm(L.wrist, f, s, Math.sin(lean), len, armTone(fa, lean)) };
  }
  // how the hand on the stage holds its bar at time t (p: where the bar is). A rising hand hangs a little from its wrist,
  // a sinking one leans over the bar and its thumb presses; the forearm swings about an elbow high in the flies, above
  // the middle of the dance. Asleep, it lies loose on the bar, breathing; woken, it closes on the bar and takes it up
  function handPose(rig, ri, p, t) {
    const t0 = world.rigT0 ? world.rigT0[ri] : 0, rt = world.rigT(ri, t);
    const q = C.rigPos(rig, Math.max(0, rt - 0.12));
    const k = rt > 0.12 ? clamp((q[1] - p[1]) / 0.12 / 90, -1, 1) : 0;
    const pose = { c: [0.93, 1, 1, 1], tilt: (42 - 6 * k) * DEG, thumb: 0.08 + 0.3 * Math.max(0, k), lean: 0.3 };
    pose.fa = Math.atan2((rig.cx != null ? rig.cx : p[0]) - p[0], p[1] + 160) + 0.22 * (rig.t === 'dance' ? p[2] : 0);
    // once a round of the dance the hand settles its grip: the fingers ease off the bar one after another, from the index
    // to the little finger, and close on it again, and the thumb with them
    if (rig.t === 'dance' && rt > 0) {
      const fr = ((rt / rig.T + (rig.ph || 0)) % 1 + 1) % 1;
      const bump = (u) => (u > 0 && u < 1 ? Math.pow(Math.sin(Math.PI * u), 2) : 0);
      pose.c = pose.c.map((c, i) => c - 0.15 * bump((fr - 0.2 - 0.06 * i) / 0.2));
      pose.thumb += 0.35 * bump((fr - 0.16) / 0.3);
    }
    const sleep = { c: [0.76, 0.82, 0.86, 0.9], tilt: (54 + 2 * Math.sin(t * 1.3)) * DEG, thumb: 0.22 };
    if (t0 === Infinity) return Object.assign(pose, sleep);
    const w = t0 > 0 ? t - t0 : Infinity;
    if (w < 0.7) {
      // woken: a squeeze, a little too hard at first
      const u = smooth01(w / 0.3), o = Math.sin(clamp(w / 0.7, 0, 1) * Math.PI) * 0.05;
      pose.c = pose.c.map((c, i) => Math.min(1, sleep.c[i] + (c - sleep.c[i]) * u + o));
      pose.tilt = sleep.tilt + (pose.tilt - sleep.tilt) * smooth01(w / 0.55);
      pose.thumb = sleep.thumb + (pose.thumb - sleep.thumb) * u;
    }
    return pose;
  }
  // the hand on the stage as it is at time t: where its bar is, and the glove laid out round it; null once it is gone
  function stageHand(rig, ri, p, t) {
    let x = p[0], y = p[1], a = rig.t === 'dance' ? p[2] : 0, armLen = null, dt = 0;
    const m = world.master && world.master.rig === ri ? world.master : null;
    // at the start of the last chapter the hand comes down from above, open, and closes on its bar
    const lift = state === 'cameo' && cameo && cameo.hand === ri ? cameo.lift : 0;
    const pose = handPose(rig, ri, p, t);
    if (lift > 0) {
      const u = smooth01(1 - lift / 46);
      pose.c = pose.c.map((c, i) => 0.18 + 0.05 * i + (c - 0.18 - 0.05 * i) * u);
      pose.thumb = 1 - (1 - pose.thumb) * u; pose.spread = 0.55 - 0.4 * u; pose.tilt = (26 + 16 * u) * DEG;
    }
    if (m && !m.alive) {
      // cut loose: the hand drops away... and before it is gone, a thread from above catches it and someone pulls it up
      dt = Math.max(0, (state === 'rewind' && rewind ? rewind.frames[rewind.k].t : world.t) - m.t);
      // the arm above it was only ever hanging on that thread: it shrinks to a stump
      armLen = Math.max(18, (y - 22 - (BAR - 26)) * (1 - clamp(dt / 0.3, 0, 1)));
      const top = -oy / sc;
      if (dt < CATCH_T) { y += 0.5 * 900 * dt * dt; a += dt * 1.2; }
      else {
        const u = dt - CATCH_T;
        y += 0.5 * 900 * CATCH_T * CATCH_T + Math.exp(-u * 4.5) * Math.sin(u * 13) * 11;
        a += CATCH_T * 1.2 * Math.exp(-u * 2.4) * Math.cos(u * 7);
        const pu = clamp((u - 0.75) / 1.1, 0, 1), pe = pu * pu * (3 - 2 * pu);
        y += (top - 150 - y) * pe;
        if (pu >= 1) return null;
      }
      // falling, the fingers give a little and the thumb comes off the bar; caught, they clench on it again
      const loose = dt < CATCH_T ? smooth01(dt / 0.2) : Math.exp(-(dt - CATCH_T) * 8) * Math.cos((dt - CATCH_T) * 9);
      pose.c = pose.c.map((c, i) => clamp(c - (0.14 + 0.04 * i) * loose, 0, 1));
      pose.thumb = clamp(pose.thumb + loose, 0, 1);
      pose.fa = a * 0.7;
    }
    const hx = x + lift * Math.sin(a), hy = y - lift * Math.cos(a);
    return { x, y, a, m, dt, G: barGlove(hx, hy, a, pose, GS, armLen, handMirror(rig, ri)) };
  }
  // the puppeteer's hand on its control bar is drawn in two passes: what of the glove lies behind the bar (the thumb going
  // round it, the ends of the fingers), and the bar, behind the strings that hang from it; then, over the tops of those strings, the pins they are tied to, the sleeve, the
  // fingers over the front of the bar, the back of the hand and the cuff, and the thread tied round the wrist
  function drawHand(rig, ri, p, t, front) {
    const h = stageHand(rig, ri, p, t);
    if (!h) return;
    let half = 22;
    for (const s of world.strings) if (s.rig === ri) half = Math.max(half, Math.abs(s.rdx || 0) + 8);
    if (!front) {
      gloveWeb(h.G.L); gloveThumb(h.G.L);
      gloveParts(h.G.L, (q) => q.z < 0);
      ctx.save(); ctx.translate(h.x, h.y); ctx.rotate(h.a);
      ctx.strokeStyle = litAt(h.x, h.y); ctx.lineWidth = 5; ctx.lineCap = 'round';
      line(-half, 0, half, 0);
      ctx.restore();
      return;
    }
    // a light pin on the bar where each string is tied, as on a beam hanging on strings
    ctx.save(); ctx.translate(h.x, h.y); ctx.rotate(h.a);
    ctx.fillStyle = COL.joint;
    for (const s of world.strings) if (s.rig === ri) { ctx.beginPath(); ctx.arc(s.rdx || 0, s.rdy || 0, 1.9, 0, PI2); ctx.fill(); }
    ctx.restore();
    h.G.arm.sleeve();
    gloveParts(h.G.L, (q) => q.z >= 0);
    gloveBack(h.G.L.back);
    h.G.arm.cuff();
    const w = h.G.arm.tie, m = h.m;
    if (m && !m.alive) {
      // the other thread: thin and bright, from beyond the top of the screen down to the wrist, tied there
      if (h.dt > CATCH_T - 0.12) {
        const k = clamp((h.dt - (CATCH_T - 0.12)) / 0.12, 0, 1), top = -oy / sc, x0 = p[0];
        ctx.strokeStyle = COL.thread; ctx.lineWidth = 1.5; ctx.lineCap = 'round';
        line(x0, top - 20, x0 + (w[0] - x0) * k, top - 20 + (w[1] - top + 20) * k);
        if (k >= 1) { ctx.fillStyle = COL.thread; ctx.beginPath(); ctx.arc(w[0], w[1], 1.9, 0, PI2); ctx.fill(); }
      }
    } else if (m) {
      // its own thread, thicker and darker than the others, coming down from above the stage and tied round the wrist
      const g = ctx.createLinearGradient(0, BAR - 60, 0, BAR - 8);
      g.addColorStop(0, 'rgba(143,29,24,0)'); g.addColorStop(1, 'rgba(143,29,24,1)');
      ctx.strokeStyle = g; ctx.lineWidth = 3; ctx.lineCap = 'round';
      line(h.x, BAR - 60, w[0], w[1]);
      ctx.fillStyle = 'rgb(143,29,24)'; ctx.beginPath(); ctx.arc(w[0], w[1], 2.6, 0, PI2); ctx.fill();
    }
  }
  function drawHandsFront(t) {
    (world.rigs || []).forEach((rig, ri) => { if (rig.hand) drawHand(rig, ri, C.rigPos(rig, world.rigT(ri, t)), t, true); });
  }
  // his open hand reaching down into the stage at the start of an act (curl 0..1): the fingers hang a little apart, each
  // bent a little more than the one before it; as the hand closes the little finger leads, the others follow, and the
  // thumb comes in last. It is a little larger than the hand on the stage: it is nearer to us
  function drawReach(x, y, curl, t) {
    const s = GS * 1.3, rest = [0.07, 0.11, 0.16, 0.23];
    const c = rest.map((r, i) => r + (1 - r) * smooth01(curl * 1.35 - (3 - i) * 0.12));
    const thumb = 0.08 + 0.84 * smooth01((curl - 0.4) / 0.6);
    const tilt = (10 + 14 * curl) * DEG, ang = Math.sin(t * 1.3) * 0.05;
    const m = G3.hand({ c, spread: 0.8 * (1 - curl), thumb, tilt });
    // it is held by the knuckle of the middle finger
    m.pivot = G3.rx([0.6, 16.6, 0.9], tilt);
    const L = gloveLayout(m, { x, y: y - 6, s, tilt, ang });
    const fa = ang * 0.5, lean = 12 * DEG;
    const arm = gloveArm(L.wrist, [Math.sin(fa), -Math.cos(fa)], s, Math.sin(lean), Math.max(125, L.wrist[1] - (BAR - 40)) / Math.cos(fa), armTone(fa, lean));
    arm.sleeve(); gloveWeb(L); gloveThumb(L); gloveParts(L); gloveBack(L.back); arm.cuff();
  }
  // while time runs back, the same glove, big and faint, grips the bar and pulls everything up to where it was. It is
  // drawn whole on a layer of its own and laid on at once, so that its parts do not show through one another
  let layerCv = null;
  function drawPullHand(u, x) {
    const a = Math.sin(Math.PI * clamp(u, 0, 1));
    if (a <= 0.02) return;
    if (!layerCv) layerCv = document.createElement('canvas');
    if (layerCv.width !== cv.width || layerCv.height !== cv.height) { layerCv.width = cv.width; layerCv.height = cv.height; }
    const lc = layerCv.getContext('2d'), keep = ctx;
    lc.setTransform(1, 0, 0, 1, 0, 0); lc.clearRect(0, 0, layerCv.width, layerCv.height);
    lc.setTransform(keep.getTransform());
    // it reaches down from behind the batten: the whole hand under it, the sleeve going up into the dark of the flies;
    // as it pulls, the hand rocks back on its wrist
    ctx = lc;
    const G = barGlove(x, BAR + 74 - 10 * a, 0, { c: [1, 1, 1, 1], tilt: (40 - 8 * a) * DEG, thumb: 0.35, fa: 0, lean: 0.3 }, GS * 2.3, 260, false);
    G.arm.sleeve(); gloveWeb(G.L); gloveThumb(G.L); gloveParts(G.L); gloveBack(G.L.back); G.arm.cuff();
    ctx = keep;
    ctx.save(); ctx.setTransform(1, 0, 0, 1, 0, 0); ctx.globalAlpha = 0.28 * a; ctx.drawImage(layerCv, 0, 0); ctx.restore();
  }
  function drawChains() {
    ctx.lineCap = 'round'; ctx.lineJoin = 'round';
    for (const c of world.chains) {
      ctx.globalAlpha = clamp(c.alpha, 0, 1);
      // a cut elastic recoils still wound
      if (c.elastic) { const q = chainPts(c); strokeRubber(q, 1, polyLen(q)); continue; }
      ctx.strokeStyle = c.cable ? COL.cable : COL.thread; ctx.lineWidth = c.cable ? 2 : 1.5;
      ctx.beginPath(); ctx.moveTo(c.x[0], c.y[0]);
      for (let k = 1; k < c.n; k++) ctx.lineTo(c.x[k], c.y[k]);
      ctx.stroke();
    }
    ctx.globalAlpha = 1;
  }

  const LIMBS = [[I.LP, I.LK, I.LF], [I.RP, I.RK, I.RF], [I.LS, I.LE, I.LH], [I.RS, I.RE, I.RH]];
  const PX = new Float64Array(13), PY = new Float64Array(13);
  function drawPuppet(p, t) {
    if (p.mode === 'gone' || p.mode === 'cannon' || p.alpha <= 0) return;
    if (p.broken || (p.mode === 'lost' && p.y[I.HEAD] > H + 200)) return;
    const s = p.s;
    let still = 0;
    if (p.mode === 'phys' && !reduced) {
      let v = 0;
      for (let i = 0; i < 13; i++) v += Math.abs(p.x[i] - p.px[i]) + Math.abs(p.y[i] - p.py[i]);
      still = clamp(1 - v / 4, 0, 1);
    }
    for (let i = 0; i < 13; i++) { PX[i] = p.x[i]; PY[i] = p.y[i]; }
    if (still > 0) {
      // a little life while hanging: legs drift, head breathes (drawing only, physics untouched)
      const ph = p.id * 2.1;
      const free = (j) => !world.strings.some((q) => q.alive && q.pup === p.id && q.part === j);
      if (free(I.LF)) { PX[I.LF] += Math.sin(t * 1.15 + ph) * 2.2 * still; PX[I.LK] += Math.sin(t * 1.15 + ph) * 1.0 * still; }
      if (free(I.RF)) { PX[I.RF] += Math.sin(t * 1.05 + ph + 1.3) * 2.2 * still; PX[I.RK] += Math.sin(t * 1.05 + ph + 1.3) * 1.0 * still; }
      PY[I.HEAD] += Math.sin(t * 1.7 + ph) * 0.6 * still;
    }
    if (state === 'cameo' && cameo && cameo.fear > 0 && !reduced && p.mode === 'phys') {
      // they tremble while his hand is near
      const f = cameo.fear;
      for (let i = 0; i < 13; i++) { PX[i] += Math.sin(t * 53 + i * 1.9 + p.id * 3.1) * 0.75 * f; PY[i] += Math.cos(t * 47 + i * 2.3 + p.id) * 0.5 * f; }
    }
    drawBody(PX, PY, s, clamp(p.alpha, 0, 1), false, p.fragile, pupMotion(p, p.x, p.y, t));
  }

  // ---------- a puppet: made in the same light as the glove ----------
  // She is drawn as the glove is drawn: matte, in flat tones with clean edges, lit from one lamp up and to the left. Every
  // part of her is all in its shadow tone first, then its lit side over that, a little smaller and moved towards the
  // light, so that a crescent of shade is left on the side away from it; her torso and head are round, so they have one
  // tone more between. A long part (a limb, her torso) is lit across it, as a finger of the glove is: lit on the side
  // towards the lamp, in shade on the other. Her body is a warm white, her limbs a warm grey, her joints a lighter one:
  // no gloss, no glints, no glowing edges. She is not flat. A marionette twists on her strings as she goes: turned, the
  // side of her that comes towards the eye is in front of her torso, a little bigger and lighter, and the far side goes
  // in behind it, smaller and darker, as the far fingers of the glove are; her torso is narrower and its shade grows on
  // the far side. Her torso throws a little shadow on what is under it, a near arm or leg throws one on her torso, her
  // head one on her chest. None of this changes how she moves or what she touches
  const PUP = {
    dark: 0.74,                   // the shadow tone of a thing, against its lit tone
    rim: 0.2,                     // how far the lit side is moved and shrunk, against the radius of the thing
    contact: [0.34, 3.4, 2.1],    // the torso's shadow on the limbs under it: how dark; how far out from it it reaches on
                                  // the side away from the light, and how far on either side (it is close over them)
    socket: [0.24, 0.42, 0.3],    // each ball sits in a socket: how dark round it, how far out (against its radius), how
                                  // far the shade falls away from the light
    near: [0.3, 2.6],             // a near limb's shadow on her torso: how dark, how far it falls
    chin: [0.2, 5.5, 1.5, 1],     // the head's shadow on her chest: how dark; how far down her, how far from the light; how much smaller
    torso: [-9, 9, 10.8, 9.8],    // along her, from the shoulders to the hips; its radius at the shoulders, at the hips
    head: [7.5, 8.5],             // the head across her and along her: a little longer than it is wide
    arm: [4.2, 3.7, 3.7, 3.2, 3.8], leg: [4.5, 4.0, 4.0, 3.5, 4.0], // upper piece (from, to), lower piece (from, to), ball
    hand: [0.8, 3.9, 3.4], foot: [1.2, 2.9, 4.0], // how far past the wrist or the ankle; half its length; half its width
    // turned: how far round she must be before the near side starts to come out in front, and is all the way out; how
    // much narrower her torso is; how far its light moves to the near side (against its radius); how much bigger or
    // smaller a near or a far limb is; how much lighter a near one; how much darker a far one
    turn: [0.14, 0.55, 0.06, 0.12, 0.07, 0.1, 0.22],
    // the torso and the head are round: their tones from the shade in (the tone, how far moved towards the light and how
    // much shrunk, against the radius)
    round: [[0.74, 0, 0], [0.9, 0.11, 0.11], [1, 0.28, 0.28]],
    side: 0.75,                  // a long thing (a limb, a hand) is lit across it: its side towards the lamp at least this much
    limb: [[0.72, 0, 0], [1, 0.25, 0.25]], // a limb's tones from the shade in, as the round ones are given
    gloss: [244, 0.2, 0.5],      // porcelain is glazed: a bright streak on the torso and a spot on the head (the tone of
                                 // its lit side under the streak, the streak's width and how far out, against the radius)
  };
  const BODY = { ink: 255, joint: 189, limb: 130 };
  let pupK = 1; // how bright she is: the far rows of the field of the freed are darker
  let pupLite = false; // many small puppets at once (the field of the freed): no shadows thrown from one part on another
  // a warm white and warm greys, as the glove's ivory is, its shade a little warmer still; porcelain is a cooler white
  const PUP_TINT = { warm: [[1, 0.992, 0.975], [1, 0.98, 0.95]], cool: [[0.975, 0.985, 1], [0.955, 0.97, 1]] };
  let pupTint = PUP_TINT.warm;
  const pupGrey = (v, shade) => {
    const t = pupTint[shade ? 1 : 0];
    return 'rgb(' + Math.round(clamp(v * t[0] * pupK, 0, 255)) + ',' + Math.round(clamp(v * t[1] * pupK, 0, 255)) + ',' + Math.round(clamp(v * t[2] * pupK, 0, 255)) + ')';
  };
  // how she goes, for the drawing only: where her torso was, how fast it goes, and how far round she is turned (+1 when
  // she goes to our right: the limbs on our left come towards the eye)
  const pupMo = new WeakMap();
  function pupMotion(p, X, Y, t) {
    const cx = (X[I.LS] + X[I.RS] + X[I.LP] + X[I.RP]) / 4, cy = (Y[I.LS] + Y[I.RS] + Y[I.LP] + Y[I.RP]) / 4;
    let m = pupMo.get(p);
    if (!m) { m = { x: cx, y: cy, t, dt: 0, vx: 0, vy: 0, T: 0, fw: [0, 0, 0, 0] }; pupMo.set(p, m); }
    const dt = t - m.t;
    // a jump (a new try, the rewind taking hold): she starts again from where she is
    m.dt = 0;
    if (dt > 0.25 || dt < 0 || Math.hypot(cx - m.x, cy - m.y) > 60) { m.x = cx; m.y = cy; m.t = t; m.vx = m.vy = 0; return m; }
    if (dt < 1e-4) return m;
    m.dt = dt;
    const k = 1 - Math.exp(-dt / 0.08);
    m.vx += ((cx - m.x) / dt - m.vx) * k; m.vy += ((cy - m.y) / dt - m.vy) * k;
    m.x = cx; m.y = cy; m.t = t;
    // she turns towards where she goes, and back to face us when she slows
    const want = reduced ? 0 : clamp(m.vx / 120, -1, 1);
    m.T += (want - m.T) * (1 - Math.exp(-dt / (Math.abs(want) > Math.abs(m.T) ? 0.16 : 0.55)));
    return m;
  }
  // her parts as plain shapes: a capsule { c: [x1, y1, x2, y2, r1, r2] } tapers from one end to the other, an ellipse
  // { e: [x, y, rx, ry, turn] }; each made of ink, limb or joint. The torso and the head are laid out in her torso's frame.
  // T is how far round she is turned
  function pupParts(X, Y, s, T) {
    T = T || 0;
    const sx = (X[I.LS] + X[I.RS]) / 2, sy = (Y[I.LS] + Y[I.RS]) / 2, hx = (X[I.LP] + X[I.RP]) / 2, hy = (Y[I.LP] + Y[I.RP]) / 2;
    let dx = hx - sx, dy = hy - sy;
    const Lb = Math.hypot(dx, dy) || 1;
    dx /= Lb; dy /= Lb;
    // down her body (dx, dy), across it (dy, -dx): to our right in the rest pose
    const cx = (sx + hx) / 2, cy = (sy + hy) / 2, turn = Math.atan2(-dx, dy);
    const at = (u) => [cx + dx * u * s, cy + dy * u * s];
    const tw = 1 - PUP.turn[2] * Math.abs(T);
    // z: how near the eye a limb is (+1 all the way round towards it, -1 away)
    const limb = (L, R, E, z) => {
      const a = L[0], b = L[1], c = L[2], g = s * (1 + PUP.turn[4] * z);
      let ux = X[c] - X[b], uy = Y[c] - Y[b];
      const ul = Math.hypot(ux, uy) || 1;
      ux /= ul; uy /= ul;
      return {
        up: { c: [X[a], Y[a], X[b], Y[b], R[0] * g, R[1] * g], m: 'limb' },
        low: { c: [X[b], Y[b], X[c], Y[c], R[2] * g, R[3] * g], m: 'limb' },
        end: { e: [X[c] + ux * E[0] * g, Y[c] + uy * E[0] * g, E[1] * g, E[2] * g, Math.atan2(uy, ux)], m: 'limb', long: true },
        ball: { e: [X[b], Y[b], R[4] * g, R[4] * g, 0], m: 'joint' },
        z,
      };
    };
    const t0 = at(PUP.torso[0]), t1 = at(PUP.torso[1]);
    // how far a limb goes across the torso (0: it hangs at her side, 1: its elbow or knee, its hand or foot, or the middle
    // of its lower piece is well inside the torso's outline): only a limb that goes across her can be seen in front of her
    const r0 = PUP.torso[2] * s * tw, r1 = PUP.torso[3] * s * tw, sl = Math.hypot(t1[0] - t0[0], t1[1] - t0[1]) || 1;
    const inside = (x, y) => {
      const u = clamp(((x - t0[0]) * (t1[0] - t0[0]) + (y - t0[1]) * (t1[1] - t0[1])) / (sl * sl), 0, 1);
      const r = r0 + (r1 - r0) * u, d = Math.hypot(x - t0[0] - (t1[0] - t0[0]) * u, y - t0[1] - (t1[1] - t0[1]) * u);
      return clamp((r - d) / (0.45 * r), 0, 1);
    };
    const across = (L) => smooth01(Math.max(inside(X[L[1]], Y[L[1]]), inside(X[L[2]], Y[L[2]]), inside((X[L[1]] + X[L[2]]) / 2, (Y[L[1]] + Y[L[2]]) / 2)));
    const ls = [limb(LIMBS[0], PUP.leg, PUP.foot, T), limb(LIMBS[1], PUP.leg, PUP.foot, -T), limb(LIMBS[2], PUP.arm, PUP.hand, T), limb(LIMBS[3], PUP.arm, PUP.hand, -T)];
    ls.forEach((l, k) => { l.across = across(LIMBS[k]); });
    return {
      limbs: ls,
      torso: { c: [t0[0], t0[1], t1[0], t1[1], PUP.torso[2] * s * tw, PUP.torso[3] * s * tw], m: 'ink' },
      head: { e: [X[I.HEAD], Y[I.HEAD], PUP.head[0] * s, PUP.head[1] * s, turn], m: 'ink' },
      sx, sy, hx, hy, dx, dy, T,
    };
  }
  // add a shape to the path being built, moved by (ox, oy) and shrunk by k all round; each one goes round the same way, so
  // that a fill of several is their union
  function pupShape(q, ox, oy, k) {
    if (q.c) {
      const x1 = q.c[0] + ox, y1 = q.c[1] + oy, x2 = q.c[2] + ox, y2 = q.c[3] + oy, r1 = Math.max(0.1, q.c[4] - k), r2 = Math.max(0.1, q.c[5] - k);
      const L = Math.hypot(x2 - x1, y2 - y1);
      if (L < Math.abs(r1 - r2) + 0.01) {
        const big = r1 > r2, x = big ? x1 : x2, y = big ? y1 : y2, r = Math.max(r1, r2);
        ctx.moveTo(x + r, y); ctx.arc(x, y, r, 0, PI2);
        return;
      }
      const a = Math.atan2(y2 - y1, x2 - x1), h = Math.PI / 2 + Math.asin(clamp((r1 - r2) / L, -1, 1));
      ctx.moveTo(x1 + Math.cos(a + h) * r1, y1 + Math.sin(a + h) * r1);
      ctx.arc(x1, y1, r1, a + h, a - h + PI2);
      ctx.arc(x2, y2, r2, a - h, a + h);
      ctx.closePath();
    } else {
      const x = q.e[0] + ox, y = q.e[1] + oy, rx = Math.max(0.1, q.e[2] - k), ry = Math.max(0.1, q.e[3] - k), t = q.e[4];
      ctx.moveTo(x + Math.cos(t) * rx, y + Math.sin(t) * rx);
      ctx.ellipse(x, y, rx, ry, t, 0, PI2);
    }
  }
  const pupR = (q) => (q.c ? Math.min(q.c[4], q.c[5]) : Math.min(q.e[2], q.e[3]));
  // where the lit side of a thing goes: towards the lamp; but a long thing is lit across it, so that a limb hanging
  // straight down under a lamp high up has a lit side and a shaded one, as a finger of the glove has, and is not lit the
  // same on both sides as if it were drawn round with a line. Only how far across it goes is changed, and that smoothly,
  // so a limb swinging round under the lamp does not flip its light
  const LIT0 = [GLX, GLY];
  function pupLit(q) {
    let ax, ay;
    if (q.c) { ax = q.c[2] - q.c[0]; ay = q.c[3] - q.c[1]; const L = Math.hypot(ax, ay); if (L < 1e-3) return LIT0; ax /= L; ay /= L; }
    else if (q.long) { ax = Math.cos(q.e[4]); ay = Math.sin(q.e[4]); }
    else return LIT0;
    const al = GLX * ax + GLY * ay, px = GLX - al * ax, py = GLY - al * ay, pl = Math.hypot(px, py);
    if (pl < 1e-4) return LIT0;
    const k = Math.min(PUP.side, pl * 3) / pl, lx = al * ax + px * k, ly = al * ay + py * k, n = Math.hypot(lx, ly);
    return [lx / n, ly / n];
  }
  // the shapes of one tone: the shadow tone over all of them, then the lit side; (mx, my) moves the lit side further (a
  // torso turned), g shrinks it further
  const TWO = [[PUP.dark, 0, 0], [1, PUP.rim, PUP.rim]];
  function pupTones(qs, v, mx, my, g, bands) {
    const B = bands || TWO;
    ctx.fillStyle = pupGrey(v * B[0][0], true);
    ctx.beginPath(); for (const q of qs) pupShape(q, 0, 0, 0); ctx.fill();
    for (let b = 1; b < B.length; b++) {
      const tn = B[b][0], mv = B[b][1], sh = B[b][2], kk = mv / B[B.length - 1][1];
      ctx.fillStyle = pupGrey(v * tn, tn < 0.999);
      ctx.beginPath();
      for (const q of qs) { const r = pupR(q), d = pupLit(q); pupShape(q, d[0] * r * mv + mx * r * kk, d[1] * r * mv + my * r * kk, r * sh + r * g * kk); }
      ctx.fill();
    }
  }
  // a glaze catches the light in a streak along the lit side of the torso and a spot on the head
  function pupGloss(P, s, head) {
    const G = PUP.gloss;
    const dx = P.dx, dy = P.dy, ax = dy, ay = -dx, la = GLX * ax + GLY * ay, ld = GLX * dx + GLY * dy, sa = la < 0 ? -1 : 1;
    const c = P.torso.c, r = Math.min(c[4], c[5]), cx = (c[0] + c[2]) / 2, cy = (c[1] + c[3]) / 2, o = r * G[2];
    ctx.strokeStyle = ctx.fillStyle = pupGrey(255); ctx.lineCap = 'round'; ctx.lineWidth = r * G[1];
    if (!head) {
      const u0 = (-6 + 4 * ld) * s, u1 = (2 + 4 * ld) * s, bx = cx + ax * sa * o, by = cy + ay * sa * o;
      ctx.beginPath(); ctx.moveTo(bx + dx * u0, by + dy * u0); ctx.lineTo(bx + dx * u1, by + dy * u1); ctx.stroke();
      return;
    }
    const h = P.head.e, rh = Math.min(h[2], h[3]);
    ctx.beginPath(); ctx.ellipse(h[0] + GLX * rh * 0.42, h[1] + GLY * rh * 0.42, rh * 0.24, rh * 0.15, Math.atan2(GLY, GLX) + Math.PI / 2, 0, PI2); ctx.fill();
  }
  // a limb: its two pieces and the hand or the foot in one fill for each tone (the ball at the joint covers where they
  // meet), and the ball over them
  // a piece of a limb (c, as a capsule) from its end at the ball (j: where that end is in c, 0 or 2) as far along it as t,
  // less far on the side towards the light
  function pupSocket(c, j, t, o) {
    const f = 2 - j, x = c[j], y = c[j + 1], L = Math.hypot(c[f] - x, c[f + 1] - y);
    if (L < 1e-3) return;
    const ux = (c[f] - x) / L, uy = (c[f + 1] - y) / L, d = Math.min(L, t - (GLX * ux + GLY * uy) * o);
    const r = c[4 + j / 2], rf = c[5 - j / 2];
    pupShape({ c: [x, y, x + ux * d, y + uy * d, r, r + (rf - r) * d / L] }, 0, 0, 0);
  }
  function pupLimb(l, deep) {
    const z = l.z, tone = z >= 0 ? 1 + PUP.turn[5] * z : 1 + PUP.turn[6] * z;
    pupTones([l.up, l.low, l.end], BODY.limb * tone, 0, 0, 0, PUP.limb);
    if (deep) {
      // the shade of the socket round the ball, on the two pieces where they go into it, a little further along the side
      // away from the light: each piece again, only as far as the shade reaches, so that nothing has to be cut to it
      const R = l.ball.e[2], S = PUP.socket;
      ctx.fillStyle = 'rgba(30,22,14,' + S[0] + ')';
      ctx.beginPath(); pupSocket(l.up.c, 2, R * (1 + S[1]), R * S[2]); pupSocket(l.low.c, 0, R * (1 + S[1]), R * S[2]); ctx.fill();
    }
    pupTones([l.ball], BODY.joint * tone, 0, 0, 0);
  }
  // many small puppets at once (the field of the freed): the same two tones, but every limb, the torso and the head in
  // a few strokes and fills, the way the puppets were once drawn, and no shadows from one part on another
  function pupLiteDraw(X, Y, s, crazed) {
    pupTint = crazed ? PUP_TINT.cool : PUP_TINT.warm;
    const v = BODY.limb, j = BODY.joint, w = 7.8 * s, d = PUP.limb[1][1] * w / 2;
    ctx.lineCap = 'round'; ctx.lineJoin = 'round';
    // each limb lit across it, as it is in the full drawing (from its shoulder or hip to its hand or foot)
    const limbs = (k) => {
      ctx.beginPath();
      for (const L of LIMBS) {
        const o = k ? pupLit({ c: [X[L[0]], Y[L[0]], X[L[2]], Y[L[2]]] }) : LIT0, dx = o[0] * k, dy = o[1] * k;
        ctx.moveTo(X[L[0]] + dx, Y[L[0]] + dy); ctx.lineTo(X[L[1]] + dx, Y[L[1]] + dy); ctx.lineTo(X[L[2]] + dx, Y[L[2]] + dy);
      }
      ctx.stroke();
    };
    ctx.strokeStyle = pupGrey(v * PUP.limb[0][0], true); ctx.lineWidth = w; limbs(0);
    ctx.strokeStyle = pupGrey(v); ctx.lineWidth = w - 2 * d; limbs(d);
    const R = PUP.arm[4] * s, dj = R * PUP.rim;
    const balls = (dx, dy, r) => { ctx.beginPath(); for (const L of LIMBS) { const x = X[L[1]] + dx, y = Y[L[1]] + dy; ctx.moveTo(x + r, y); ctx.arc(x, y, r, 0, PI2); } ctx.fill(); };
    ctx.fillStyle = pupGrey(j * PUP.dark, true); balls(0, 0, R);
    ctx.fillStyle = pupGrey(j); balls(GLX * dj, GLY * dj, R - dj);
    const sx = (X[I.LS] + X[I.RS]) / 2, sy = (Y[I.LS] + Y[I.RS]) / 2, hx = (X[I.LP] + X[I.RP]) / 2, hy = (Y[I.LP] + Y[I.RP]) / 2;
    const rt = 10.3 * s, dt = rt * PUP.rim, lt = pupLit({ c: [sx, sy, hx, hy] });
    ctx.strokeStyle = pupGrey(BODY.ink * PUP.dark, true); ctx.lineWidth = 2 * rt; line(sx, sy, hx, hy);
    ctx.strokeStyle = pupGrey(BODY.ink); ctx.lineWidth = 2 * (rt - dt); line(sx + lt[0] * dt, sy + lt[1] * dt, hx + lt[0] * dt, hy + lt[1] * dt);
    const rh = 8 * s, dh = rh * PUP.rim;
    ctx.fillStyle = pupGrey(BODY.ink * PUP.dark, true); ctx.beginPath(); ctx.arc(X[I.HEAD], Y[I.HEAD], rh, 0, PI2); ctx.fill();
    ctx.fillStyle = pupGrey(BODY.ink); ctx.beginPath(); ctx.arc(X[I.HEAD] + GLX * dh, Y[I.HEAD] + GLY * dh, rh - dh, 0, PI2); ctx.fill();
    if (crazed) crazing(sx, sy, hx, hy, X[I.HEAD], Y[I.HEAD], s);
    pupTint = PUP_TINT.warm;
  }
  // the shadow of the shapes `from`, moved by (ox, oy) and shrunk by k, on the shapes `onto` only
  function pupCast(onto, from, ox, oy, k, a) {
    ctx.save();
    ctx.beginPath(); for (const q of onto) pupShape(q, 0, 0, 0);
    ctx.clip();
    ctx.fillStyle = 'rgba(30,22,14,' + a + ')';
    ctx.beginPath(); for (const q of from) pupShape(q, ox, oy, k); ctx.fill();
    ctx.restore();
  }
  // mo: how she goes (pupMotion), or nothing for a puppet that is not moving on the stage
  function pupDraw(X, Y, s, crazed, mo) {
    if (pupLite) { pupLiteDraw(X, Y, s, crazed); return; }
    const T = mo ? mo.T : 0, P = pupParts(X, Y, s, T), small = s * sc < 0.42;
    pupTint = crazed ? PUP_TINT.cool : PUP_TINT.warm;
    // a near limb that goes across her torso comes out in front of it once she is far enough round, and goes back
    // behind once she has come back round or it no longer crosses her; the change is quick, so that a limb is not seen
    // through for long
    const near = [], far = [];
    P.limbs.forEach((l, k) => {
      if (mo) {
        const on = l.z > PUP.turn[1] && l.across > 0.5, off = l.z < PUP.turn[0] || l.across < 0.15;
        const want = on ? 1 : off ? 0 : mo.fw[k] > 0.5 ? 1 : 0;
        mo.fw[k] = mo.dt > 0 ? clamp(mo.fw[k] + (want ? 1 : -1) * mo.dt / 0.09, 0, 1) : mo.fw[k];
        l.w = smooth01(mo.fw[k]);
      } else l.w = 0;
      (l.w > 0.004 ? near : far).push(l);
    });
    for (const l of far) pupLimb(l, !small);
    // while a near limb is still coming round, it is drawn behind her too, and shows in front only as much as it has come
    for (const l of near) if (l.w < 0.996) pupLimb(l, !small);
    if (!small) {
      // only the pieces next to the torso can be in its shadow
      const under = [];
      for (const l of far) under.push(l.up, l.ball);
      for (const l of near) if (l.w < 0.5) under.push(l.up, l.ball);
      // the torso grown by as much as the shadow reaches on either side, and moved away from the light by the rest
      const a = PUP.contact[2] * s, o = PUP.contact[1] * s - a, c = P.torso.c, ox = -GLX * o, oy = -GLY * o;
      pupCast([{ c: [c[0] + ox, c[1] + oy, c[2] + ox, c[3] + oy, c[4] + a, c[5] + a] }], under, 0, 0, 0, PUP.contact[0]);
    }
    // turned, the lit side of her torso moves to the near side and its shade grows on the far one
    const ax = P.dy, ay = -P.dx, tm = -PUP.turn[3] * T;
    const ink = crazed ? PUP.gloss[0] : BODY.ink;
    pupTones([P.torso], ink, ax * tm, ay * tm, Math.abs(T) * 0.06, PUP.round);
    if (crazed) pupGloss(P, s, false);
    if (!small) {
      // the shadows on her torso, cut out by it in one go: her head's under the chin (straight down her body from the
      // head, and a little away from the light), and a near limb's
      const C = PUP.chin, dn = C[1] * s, o = C[2] * s, on = PUP.near[1] * s;
      ctx.save();
      ctx.beginPath(); pupShape(P.torso, 0, 0, 0); ctx.clip();
      ctx.fillStyle = 'rgba(30,22,14,' + C[0] + ')';
      ctx.beginPath(); pupShape(P.head, P.dx * dn - GLX * o, P.dy * dn - GLY * o, C[3] * s); ctx.fill();
      for (const l of near) {
        ctx.fillStyle = 'rgba(30,22,14,' + (PUP.near[0] * l.w).toFixed(3) + ')';
        ctx.beginPath(); for (const q of [l.up, l.low, l.end]) pupShape(q, -GLX * on, -GLY * on, 0); ctx.fill();
      }
      ctx.restore();
    }
    for (const l of near) { ctx.globalAlpha = l.w; pupLimb(l, !small); }
    ctx.globalAlpha = 1;
    pupTones([P.head], ink, ax * tm * 0.6, ay * tm * 0.6, 0, PUP.round);
    if (crazed) pupGloss(P, s, true);
    if (crazed) crazing(P.sx, P.sy, P.hx, P.hy, X[I.HEAD], Y[I.HEAD], s);
    pupTint = PUP_TINT.warm;
  }
  // her outline in one fill: a ghost, a shadow on the cloth
  function pupOutline(X, Y, s) {
    const P = pupParts(X, Y, s, 0);
    ctx.beginPath();
    for (const l of P.limbs) { pupShape(l.up, 0, 0, 0); pupShape(l.low, 0, 0, 0); pupShape(l.end, 0, 0, 0); }
    pupShape(P.torso, 0, 0, 0); pupShape(P.head, 0, 0, 0);
    ctx.fill();
  }
  // a puppet that is fading is drawn whole on a layer of her own and laid down faint, so that her parts do not show through
  // one another
  const pupCv = document.createElement('canvas'), pupCtx = pupCv.getContext('2d');
  function pupFaint(X, Y, s, alpha, crazed, mo) {
    let x0 = Infinity, y0 = Infinity, x1 = -Infinity, y1 = -Infinity;
    for (let i = 0; i < 13; i++) { x0 = Math.min(x0, X[i]); x1 = Math.max(x1, X[i]); y0 = Math.min(y0, Y[i]); y1 = Math.max(y1, Y[i]); }
    const pad = 13 * s, M = ctx.getTransform();
    const xs = [x0 - pad, x1 + pad], ys = [y0 - pad, y1 + pad];
    let bx = Infinity, by = Infinity, ex = -Infinity, ey = -Infinity;
    for (const x of xs) for (const y of ys) {
      const u = M.a * x + M.c * y + M.e, v = M.b * x + M.d * y + M.f;
      bx = Math.min(bx, u); ex = Math.max(ex, u); by = Math.min(by, v); ey = Math.max(ey, v);
    }
    bx = Math.floor(bx); by = Math.floor(by);
    const w = Math.ceil(ex) - bx, h = Math.ceil(ey) - by;
    if (w <= 0 || h <= 0 || w > 4096 || h > 4096) return;
    if (pupCv.width < w || pupCv.height < h) { pupCv.width = Math.max(pupCv.width, w); pupCv.height = Math.max(pupCv.height, h); }
    pupCtx.setTransform(1, 0, 0, 1, 0, 0); pupCtx.clearRect(0, 0, w, h);
    pupCtx.setTransform(M.a, M.b, M.c, M.d, M.e - bx, M.f - by);
    const keep = ctx;
    ctx = pupCtx;
    try { pupDraw(X, Y, s, crazed, mo); } finally { ctx = keep; }
    ctx.save(); ctx.setTransform(1, 0, 0, 1, 0, 0); ctx.globalAlpha = alpha;
    ctx.drawImage(pupCv, 0, 0, w, h, bx, by, w, h);
    ctx.restore();
  }
  // one puppet from position arrays; a ghost is the same outline, flat and faint
  function drawBody(X, Y, s, alpha, flat, crazed, mo) {
    if (alpha <= 0.003) return;
    if (flat) { ctx.globalAlpha = alpha; ctx.fillStyle = COL.ink; pupOutline(X, Y, s); ctx.globalAlpha = 1; return; }
    if (alpha < 0.995) { pupFaint(X, Y, s, alpha, crazed, mo); return; }
    pupDraw(X, Y, s, crazed, mo);
  }
  // porcelain: a few fine cracks in the glaze of the body and the head, set in the body's own frame so that they move
  // with her. Along the body from the shoulders (0) to the hips (1); across it from one edge (-1) to the other (1)
  const CRACKS = [
    [[0.14, -0.96], [0.3, -0.4], [0.25, 0.12], [0.42, 0.5]],
    [[0.3, -0.4], [0.41, -0.66]],
    [[0.62, 0.96], [0.7, 0.3], [0.84, 0.44]],
  ];
  // on the head: from the crown, a little to one side, towards the face (up the body, across it)
  const HEAD_CRACK = [[0.8, -0.52], [0.3, -0.14], [-0.1, 0.06]];
  function crazing(sx, sy, hx, hy, cx, cy, s) {
    const dx = hx - sx, dy = hy - sy, L = Math.hypot(dx, dy) || 1, ux = dx / L, uy = dy / L, w = 10.5 * s, r = 8 * s;
    ctx.strokeStyle = pupGrey(154, true); ctx.lineWidth = 0.9 * s;
    ctx.beginPath();
    for (const c of CRACKS) c.forEach(([a, b], k) => { const x = sx + ux * a * L - uy * b * w, y = sy + uy * a * L + ux * b * w; if (k) ctx.lineTo(x, y); else ctx.moveTo(x, y); });
    HEAD_CRACK.forEach(([a, b], k) => { const x = cx - ux * a * r - uy * b * r, y = cy - uy * a * r + ux * b * r; if (k) ctx.lineTo(x, y); else ctx.moveTo(x, y); });
    ctx.stroke();
  }

  // the same curve the core draws for a string, but from recorded positions
  function pathFrom(ax, ay, bx, by, len) {
    const dx = bx - ax, dy = by - ay, d = Math.sqrt(dx * dx + dy * dy), pts = [];
    if (d >= len - 0.5) { pts.push([ax, ay], [bx, by]); return pts; }
    const sag = (Math.sqrt(Math.max(0, len * len - d * d)) / 2) * 0.85, cx = ax + dx / 2, cy = ay + dy / 2 + 2 * sag;
    for (let k = 0; k <= 12; k++) {
      const u = k / 12, v = 1 - u;
      pts.push([v * v * ax + 2 * v * u * cx + u * u * bx, v * v * ay + 2 * v * u * cy + u * u * by]);
    }
    return pts;
  }
  const GX = new Float64Array(13), GY = new Float64Array(13);
  function fromSnap(f, k) {
    const o = k * 26;
    for (let i = 0; i < 13; i++) { GX[i] = f.pos[o + i * 2]; GY[i] = f.pos[o + i * 2 + 1]; }
  }

  // the scene while time runs backwards: everything comes from the recording
  function drawRewindScene(t) {
    const rw = rewind, f = rw.frames[rw.k];
    for (let i = 0; i < world.sparks.length; i++) {
      if (f.sparks[i]) continue;
      const sp = world.sparks[i];
      ctx.fillStyle = COL.ink; starPath(sp.x, sp.y, 6, 0); ctx.fill();
    }
    for (let i = 0; i < world.hooks.length; i++) {
      const hk = world.hooks[i];
      if (f.hooks[i] !== 0) continue;
      let ax = hk.ax, ay = hk.ay, hx = hk.x, hy = hk.y;
      if (hk.rig != null) { const a = C.rigAnchor(world.rigs[hk.rig], hk, world.rigT(hk.rig, f.t)); ax = a[0]; ay = a[1]; hx = a[0]; hy = a[1] + hk.len; }
      if (hk.beam != null) { const a = endAt(f, { t: 'k', id: hk.beam, u: hk.bu }); ax = a[0]; ay = a[1]; hx = a[0]; hy = a[1] + hk.len; }
      ctx.strokeStyle = COL.thread; ctx.lineWidth = 1.5;
      if (hk.len > 1) { if (hk.k) strokeRubber([[ax, ay], [hx, hy - 4.5]], 1 / (hk.rest || 1), hk.len * (hk.rest || 1)); else line(ax, ay, hx, hy - 4.5); }
      hookLoop(hx, hy, hk.len <= 1);
    }
    if (world.curtains.length) drawTravellers();
    if (world.hoops.length) drawHoops(f.t, false, f.ho, false);
    if (world.pins.length && f.pn) drawPins(f.pn);
    for (let i = 0; i < world.planks.length; i++) drawPlank(f.pk[i * 4], f.pk[i * 4 + 1], f.pk[i * 4 + 2], f.pk[i * 4 + 3], world.planks[i]);
    ctx.lineCap = 'round';
    for (let i = 0; i < f.alive.length; i++) {
      if (!f.alive[i] || (world.strings[i] && world.strings[i].hand)) continue;
      const si = stringInfo(world.strings[i], world), pts = snapPath(si, f);
      if (si.hT != null) { strokeHardening(pts, clamp((f.t - si.h0) / Math.max(1e-6, si.hT - si.h0), 0, 1), 1.5, 2, 1); continue; }
      if (si.elastic) { const a = pts[0], b = pts[pts.length - 1]; strokeRubber(pts, Math.hypot(b[0] - a[0], b[1] - a[1]) / si.len, si.len); continue; }
      ctx.strokeStyle = si.cable ? COL.cable : COL.thread; ctx.lineWidth = si.cable ? 2 : 1.5; poly(pts);
    }
    drawLatches((i) => !!f.alive[i]);
    drawSnipsFront(f.t);
    drawHandsFront(f.t);
    if (world.handles.length) drawHandles(f.hd);
    if (world.harps.length && f.hp) drawHarps(t, f.hp);
    if (world.fans.length) drawFans(f.t, f.fo);
    if (world.cannons.length) drawCannons(f.t, f.cn);
    for (let i = 0; i < world.weights.length; i++) if (!f.wts[i * 3 + 2]) drawWeightAt(world.weights[i], f.wts[i * 3], f.wts[i * 3 + 1], 0, f.wm ? f.wm[i] : world.weights[i].m);
    if (world.blades.length) {
      world.placeBlades(f.t);
      for (const b of world.blades) {
        if (b.w == null) continue;
        const i = b.w, gone = f.wts[i * 3 + 2], dx = f.wts[i * 3] - world.weights[i].x, dy = f.wts[i * 3 + 1] - world.weights[i].y;
        if (gone) { b.x1 = b.x2 = b.y1 = b.y2 = -9999; continue; }
        b.x1 += dx; b.y1 += dy; b.x2 += dx; b.y2 += dy;
      }
      drawBlades();
    }
    const n = world.puppets.length;
    for (let k = 0; k < n; k++) {
      const s = world.puppets[k].s;
      // a short smear of where the puppet is coming back from
      for (const back of [8, 4]) {
        const fb = rw.frames[Math.min(rw.frames.length - 1, rw.k + back)];
        if (fb.meta[k * 2 + 1] === 2 || fb.meta[k * 2 + 1] === 4 || fb.meta[k * 2] <= 0) continue;
        fromSnap(fb, k); drawBody(GX, GY, s, 0.1 * (back === 4 ? 2 : 1) * fb.meta[k * 2], true);
      }
      if (f.meta[k * 2 + 1] === 2 || f.meta[k * 2 + 1] === 4) continue;
      fromSnap(f, k); drawBody(GX, GY, s, clamp(f.meta[k * 2], 0, 1), false, world.puppets[k].fragile, pupMotion(world.puppets[k], GX, GY, t));
    }
    if (world.hoops.length) drawHoops(f.t, true, f.ho, false);
    if (world.palms.length) drawPalms(f);
  }

  // the previous try (or the hint) replayed in sync with the clock of this try
  function drawGhost(t) {
    if (!ghost) return;
    const hint = ghost.kind === 'hint';
    if (!hint && !ghostOn) return;
    const a = hint ? 1 : 0.75;
    ctx.lineCap = 'round'; ctx.lineJoin = 'round';
    ctx.setLineDash([2, 6]); ctx.lineWidth = 1.2;
    ctx.strokeStyle = 'rgba(242,238,236,' + (0.2 * a).toFixed(3) + ')';
    for (const path of ghost.paths) if (path.length > 1) poly(path);
    ctx.setLineDash([]);
    for (const m of ghost.marks) {
      if (m.lift) continue;
      ctx.strokeStyle = m.drag ? 'rgba(242,238,236,' + (0.5 * a).toFixed(3) + ')' : 'rgba(' + RED + ',' + (0.6 * a).toFixed(3) + ')'; ctx.lineWidth = 1.3;
      ctx.beginPath(); ctx.arc(m.cx, m.cy, 5.5, 0, PI2); ctx.stroke();
    }
    const wt = world.t;
    const fi = Math.round(wt / (REC_EVERY * C.DT));
    if (fi < ghost.frames.length) {
      const f = ghost.frames[fi];
      ctx.lineWidth = 1;
      for (let i = 0; i < f.alive.length; i++) {
        if (!f.alive[i]) continue;
        const si = ghost.strings[i];
        if (!si) continue;
        ctx.strokeStyle = 'rgba(' + RED + ',' + (0.28 * a).toFixed(3) + ')';
        poly(snapPath(si, f));
      }
      const n = f.meta.length / 2;
      for (let k = 0; k < n && k < world.puppets.length; k++) {
        if (f.meta[k * 2 + 1] === 2) continue;
        fromSnap(f, k);
        drawBody(GX, GY, world.puppets[k].s, (hint ? 0.26 : 0.16) * clamp(f.meta[k * 2], 0, 1), true);
      }
    }
    // the hint shows the finger a moment before each cut
    if (hint) {
      for (const m of ghost.marks) {
        const dtc = wt - m.t;
        let x, y, al;
        if (m.drag) {
          // the finger takes hold and draws the ring or the string to its mark
          if (dtc < -0.3 || dtc > 0.5) continue;
          const k = clamp((dtc + 0.1) / 0.5, 0, 1), e = k * k * (3 - 2 * k);
          al = Math.sin(Math.PI * clamp((dtc + 0.3) / 0.8, 0, 1)); x = m.x + (m.tx - m.x) * e; y = m.y + (m.ty - m.y) * e;
        } else if (m.lift) {
          // the finger lets go: it rests on the string and fades as it lifts
          if (dtc < -0.35 || dtc > 0.15) continue;
          al = dtc < 0 ? Math.min(1, (dtc + 0.35) / 0.15) : 1 - dtc / 0.15; x = m.x; y = m.y - (dtc > 0 ? dtc * 60 : 0);
        } else {
          if (dtc < -0.45 || dtc > 0.12) continue;
          const k = clamp((dtc + 0.45) / 0.45, 0, 1), e = k * k * (3 - 2 * k);
          al = Math.sin(Math.PI * Math.min(1, (dtc + 0.45) / 0.57));
          x = m.x - 44 + 88 * e; y = m.y + 12 - 24 * e;
        }
        ctx.fillStyle = 'rgba(242,238,236,' + (0.18 * al).toFixed(3) + ')';
        ctx.beginPath(); ctx.arc(x, y, 13, 0, PI2); ctx.fill();
        ctx.strokeStyle = 'rgba(242,238,236,' + (0.7 * al).toFixed(3) + ')'; ctx.lineWidth = 1.2;
        ctx.beginPath(); ctx.arc(x, y, 13, 0, PI2); ctx.stroke();
      }
    }
  }

  function drawFx() {
    for (const f of fx) {
      const a = clamp(f.life / f.max, 0, 1);
      if (f.kind === 'ring') {
        const u = 1 - a, r = f.r0 + (f.r1 - f.r0) * (1 - Math.pow(1 - u, 3));
        ctx.globalAlpha = a * 0.8; ctx.strokeStyle = f.color; ctx.lineWidth = 1.2;
        ctx.beginPath(); ctx.arc(f.x, f.y, Math.max(0.1, r), 0, PI2); ctx.stroke();
      } else if (f.kind === 'bubble') {
        ctx.globalAlpha = Math.min(1, a * 1.6) * 0.7; ctx.strokeStyle = f.color; ctx.lineWidth = 0.9;
        ctx.beginPath(); ctx.arc(f.x, f.y, f.size, 0, PI2); ctx.stroke();
      } else if (f.kind === 'shard') {
        // a chip: an uneven little triangle, turned as it spins; it stays white until it fades at the end
        const s = f.size, c = Math.cos(f.rot), n = Math.sin(f.rot), q = 0.45 + f.form * 0.5;
        const P = (x, y) => [f.x + x * c - y * n, f.y + x * n + y * c];
        const a1 = P(s, 0), a2 = P(-0.5 * s, q * s), a3 = P(-0.7 * s, -0.6 * s);
        ctx.globalAlpha = clamp(f.life / 0.6, 0, 1); ctx.fillStyle = f.color;
        ctx.beginPath(); ctx.moveTo(a1[0], a1[1]); ctx.lineTo(a2[0], a2[1]); ctx.lineTo(a3[0], a3[1]); ctx.closePath(); ctx.fill();
      } else {
        ctx.globalAlpha = a * (f.kind === 'mote' ? 0.8 : 1); ctx.fillStyle = f.color;
        ctx.beginPath(); ctx.arc(f.x, f.y, f.size, 0, PI2); ctx.fill();
      }
    }
    ctx.globalAlpha = 1;
  }

  let lessons = store.get('lessons', {});
  function learned(kind) { if (!lessons[kind]) { lessons[kind] = true; store.set('lessons', lessons); } }
  function drawLesson(t) {
    if (!level.lesson || lessons[level.lesson] || state !== 'play' || window.__nitiNoIntro) return;
    if (level.lesson === 'aim' && world.cannons.length) {
      const c = world.cannons.find((q) => q.aim) || world.cannons[0], cyc = 2.6, u = (t % cyc) / cyc;
      if (u > 0.72) return;
      const k = clamp((u - 0.12) / 0.45, 0, 1), e = k * k * (3 - 2 * k), al = Math.sin(Math.PI * Math.min(1, u / 0.72));
      const hp = C.aimHandle(c, ((c.ang + 20 * Math.sin(e * Math.PI)) * Math.PI) / 180), x = hp[0], y = hp[1];
      ctx.fillStyle = 'rgba(242,238,236,' + (0.16 * al).toFixed(3) + ')'; ctx.beginPath(); ctx.arc(x, y, 13, 0, PI2); ctx.fill();
      ctx.strokeStyle = 'rgba(242,238,236,' + (0.6 * al).toFixed(3) + ')'; ctx.lineWidth = 1.2; ctx.beginPath(); ctx.arc(x, y, 13, 0, PI2); ctx.stroke();
      return;
    }
    if ((level.lesson === 'winch' || level.lesson === 'valve') && world.handles.length) {
      // a finger takes the knob and turns the crank (or the valve's wheel) a quarter round
      const h = world.handles.find((q) => q.kind === level.lesson);
      if (!h) return;
      const cyc = 2.8, u = (t % cyc) / cyc;
      if (u > 0.7 || h.moving || grabs.size) return;
      const k = clamp((u - 0.14) / 0.4, 0, 1), e = k * k * (3 - 2 * k), al = Math.sin(Math.PI * Math.min(1, u / 0.7));
      const dir = h.notches.some((n) => n > h.pull) ? 1 : -1, kn = knobOf(h, h.pull + dir * h.step * e), x = kn[0], y = kn[1];
      ctx.fillStyle = 'rgba(242,238,236,' + (0.16 * al).toFixed(3) + ')'; ctx.beginPath(); ctx.arc(x, y, 13, 0, PI2); ctx.fill();
      ctx.strokeStyle = 'rgba(242,238,236,' + (0.6 * al).toFixed(3) + ')'; ctx.lineWidth = 1.2; ctx.beginPath(); ctx.arc(x, y, 13, 0, PI2); ctx.stroke();
      return;
    }
    if (level.lesson === 'car' && world.cars) {
      // a finger takes the ring under the carriage and leads it along to its farthest mark
      const r = world.rigs[world.cars[0]], cyc = 2.8, u = (t % cyc) / cyc;
      if (u > 0.7 || r.moving || grabs.size) return;
      const marks = r.notches || [r.x0], far = marks.reduce((a, b) => (Math.abs(b - r.x) > Math.abs(a - r.x) ? b : a), r.x);
      const k = clamp((u - 0.14) / 0.4, 0, 1), e = k * k * (3 - 2 * k), a = Math.sin(Math.PI * Math.min(1, u / 0.7));
      const x = r.x + (far - r.x) * e, y = (r.y != null ? r.y : BAR) + CAR_RING;
      ctx.fillStyle = 'rgba(242,238,236,' + (0.16 * a).toFixed(3) + ')'; ctx.beginPath(); ctx.arc(x, y, 13, 0, PI2); ctx.fill();
      ctx.strokeStyle = 'rgba(242,238,236,' + (0.6 * a).toFixed(3) + ')'; ctx.lineWidth = 1.2; ctx.beginPath(); ctx.arc(x, y, 13, 0, PI2); ctx.stroke();
      return;
    }
    if (level.lesson === 'harp' && world.harps.length) {
      // a finger takes the middle of the gold string, pulls it back to its last mark and lets go
      const h = world.harps[0], cyc = 2.8, u = (t % cyc) / cyc;
      if (u > 0.7 || h.depth > 0.5 || grabs.size) return;
      const k = clamp((u - 0.14) / 0.38, 0, 1), e = k * k * (3 - 2 * k), a = Math.sin(Math.PI * Math.min(1, u / 0.7));
      const n = h.d[h.d.length - 1], p = C.harpPts(h, 0)[h.kind === 'ledge' ? 0 : 1];
      const x = (h.kind === 'ledge' ? (h.x1 + h.x2) / 2 : p[0]) - h.nx * n * e, y = (h.kind === 'ledge' ? (h.y1 + h.y2) / 2 : p[1]) - h.ny * n * e;
      ctx.fillStyle = 'rgba(242,238,236,' + (0.16 * a).toFixed(3) + ')'; ctx.beginPath(); ctx.arc(x, y, 13, 0, PI2); ctx.fill();
      ctx.strokeStyle = 'rgba(242,238,236,' + (0.6 * a).toFixed(3) + ')'; ctx.lineWidth = 1.2; ctx.beginPath(); ctx.arc(x, y, 13, 0, PI2); ctx.stroke();
      // the string follows the ghost finger, faintly
      if (e > 0.02 && h.kind !== 'ledge') {
        ctx.strokeStyle = 'rgba(' + GOLD + ',' + (0.35 * a).toFixed(3) + ')'; ctx.lineWidth = 1.2;
        ctx.beginPath(); ctx.moveTo(h.x1, h.y1); ctx.lineTo(x, y); ctx.lineTo(h.x2, h.y2); ctx.stroke();
      }
      return;
    }
    if (level.lesson === 'ring' && world.handles.length) {
      const h = world.handles[0], cyc = 2.6, u = (t % cyc) / cyc;
      if (u > 0.72) return;
      const k = clamp((u - 0.12) / 0.4, 0, 1), e = k * k * (3 - 2 * k), a = Math.sin(Math.PI * Math.min(1, u / 0.72));
      const x = h.x, y = h.y + h.pull + Math.min(h.max, 80) * e;
      ctx.fillStyle = 'rgba(242,238,236,' + (0.16 * a).toFixed(3) + ')'; ctx.beginPath(); ctx.arc(x, y, 13, 0, PI2); ctx.fill();
      ctx.strokeStyle = 'rgba(242,238,236,' + (0.6 * a).toFixed(3) + ')'; ctx.lineWidth = 1.2; ctx.beginPath(); ctx.arc(x, y, 13, 0, PI2); ctx.stroke();
    }
  }
  function drawTutorial(t) {
    if (idx !== 0 || firstCut || state !== 'play') return;
    const s = world.strings.find((q) => q.alive);
    if (!s) return;
    const pts = world.stringPath(s, 16), m = pts[7];
    const cyc = 2.4, u = (t % cyc) / cyc;
    if (u > 0.62) return;
    const k = u / 0.62, e = k * k * (3 - 2 * k), a = Math.sin(Math.PI * k);
    const x0 = m[0] - 52, y0 = m[1] + 16, x1 = m[0] + 52, y1 = m[1] - 16;
    const x = x0 + (x1 - x0) * e, y = y0 + (y1 - y0) * e;
    ctx.strokeStyle = 'rgba(242,238,236,' + (0.35 * a).toFixed(3) + ')'; ctx.lineWidth = 2; ctx.lineCap = 'round';
    line(x0 + (x - x0) * 0.35, y0 + (y - y0) * 0.35, x, y);
    ctx.fillStyle = 'rgba(242,238,236,' + (0.16 * a).toFixed(3) + ')';
    ctx.beginPath(); ctx.arc(x, y, 13, 0, PI2); ctx.fill();
    ctx.strokeStyle = 'rgba(242,238,236,' + (0.6 * a).toFixed(3) + ')'; ctx.lineWidth = 1.2;
    ctx.beginPath(); ctx.arc(x, y, 13, 0, PI2); ctx.stroke();
  }

  function drawTrails() {
    ctx.lineCap = 'round';
    for (const tr of trails.values()) {
      const pts = tr.pts;
      for (let k = 1; k < pts.length; k++) {
        const age = clock - pts[k].t, a = clamp(1 - age / 0.22, 0, 1);
        if (a <= 0) continue;
        ctx.strokeStyle = 'rgba(242,238,236,' + (0.75 * a).toFixed(3) + ')';
        ctx.lineWidth = (0.6 + 2.6 * a) / Math.max(0.6, sc);
        line(pts[k - 1].x, pts[k - 1].y, pts[k].x, pts[k].y);
      }
    }
  }

  // ---------- atmosphere: the stage is a theatre in the dark ----------
  // a back curtain that only the light shows; a follow-spot on every puppet and the light of the doors fall on it, and
  // the set and the puppets throw their shadows onto it; dust floats in the light. All of it stays behind the play: the
  // black, the white puppets, the red strings and the grey things read exactly as before.
  // the colour of the light in each chapter: warm all through, paler for the shears, a narrow warm lamp in the dark, red
  // at the end
  const MOODS = [null, [236, 238, 242], [236, 238, 242], [236, 238, 242], [236, 238, 242], [238, 238, 240], [232, 236, 244], [236, 238, 242], [236, 238, 242], [228, 234, 246], [246, 226, 224]];
  const LK = 0.5; // the light map: pixels per css pixel (light is soft, so it can be small)
  const SH_X = 6, SH_Y = 12; // where a shadow falls on the back wall: a little to the right and below
  let curtCv = null, curtKey = '', lightCv = null, lctx = null, haloCv = null;
  const spots = []; // one follow-spot per puppet, easing after her
  const motes = [];
  let atmoLast = 0, upT = 0, upDur = 0, firstOpenDone = false;
  // the house lights go down when she falls and come back with the rewind; when she is free the door floods the stage
  let houseK = 1, winK = 0;
  function moodOf() { return MOODS[(level && level.ch) || 1] || MOODS[1]; }
  // the back curtain: soft vertical folds and the weave of the cloth, drawn once for the size of the screen
  function curtain() {
    const w = Math.max(1, Math.round(cw)), h = Math.max(1, Math.round(ch)), m = moodOf();
    const key = w + 'x' + h + ':' + m.join(',') + ':' + baseOx.toFixed(1) + ':' + baseOy.toFixed(1) + ':' + sc.toFixed(4);
    if (curtCv && curtKey === key) return curtCv;
    curtKey = key;
    if (!curtCv) curtCv = document.createElement('canvas');
    curtCv.width = w; curtCv.height = h;
    const g = curtCv.getContext('2d'), img = g.createImageData(w, h), px = img.data;
    // the folds are measured on the stage, so they keep their size with it
    const pad = Math.ceil(14 * sc) + 2, prof = new Float32Array(w + 2 * pad), TAU = Math.PI * 2;
    for (let i = 0; i < prof.length; i++) {
      const u = (i - pad - baseOx) / sc;
      const f = Math.pow(0.5 + 0.5 * Math.sin((TAU * u) / 29 + 1.3 * Math.sin((TAU * u) / 127 + 1.7)), 1.6);
      const f2 = 0.5 + 0.5 * Math.sin((TAU * u) / 11.3 + 0.6 + 0.9 * Math.sin((TAU * u) / 61));
      const v = 0.26 + 0.6 * f + 0.14 * f2;
      // in four flat tones, as on the GPU
      prof[i] = v < 0.42 ? 0.2 : v < 0.62 ? 0.42 : v < 0.82 ? 0.66 : 0.92;
    }
    const A = 0.15, r = m[0] * A, gg = m[1] * A, b = m[2] * A;
    for (let y = 0; y < h; y++) {
      const wy = (y - baseOy) / sc;
      // the cloth hangs a little unevenly; above the bar it is lost in the dark of the flies
      const sway = Math.round((5 * Math.sin(wy / 170 + 0.4) + 2 * Math.sin(wy / 61)) * sc);
      const top = 0.3 + 0.7 * clamp((wy - (BAR - 70)) / 110, 0, 1);
      let o = y * w * 4;
      for (let x = 0; x < w; x++, o += 4) {
        const L = prof[clamp(x + pad + sway, 0, prof.length - 1)] * top;
        px[o] = r * L; px[o + 1] = gg * L; px[o + 2] = b * L; px[o + 3] = 255;
      }
    }
    g.putImageData(img, 0, 0);
    return curtCv;
  }
  // how much of a door shows: a door whose floor folds away fades with it
  function doorVis(d) {
    const pl = world.platforms[d.plat];
    if (!pl.off) return 1;
    if (pl.inv) return 0.16;
    return 1 - clamp((world.t - pl.openT) / 0.35, 0, 1);
  }
  function stepSpots(dt) {
    const ps = world.puppets, rw = state === 'rewind' && rewind ? rewind.frames[rewind.k] : null;
    while (spots.length < ps.length) spots.push({ x: 0, y: 0, a: 0, set: false });
    spots.length = ps.length;
    ps.forEach((p, i) => {
      const s = spots[i];
      let x, y, on;
      if (rw) { const q = torsoOf(rw.pos, i); x = q[0]; y = q[1]; on = rw.meta[i * 2 + 1] !== 2 && rw.meta[i * 2 + 1] !== 4 && rw.meta[i * 2] > 0.3; }
      else {
        x = (p.x[I.LS] + p.x[I.RS] + p.x[I.LP] + p.x[I.RP]) / 4; y = (p.y[I.LS] + p.y[I.RS] + p.y[I.LP] + p.y[I.RP]) / 4;
        // the spot loses her when she falls, and lets her go into the door
        on = p.mode === 'phys' || (p.mode === 'save' && p.alpha > 0.4);
      }
      if (!s.set) { s.x = x; s.y = y; s.set = true; }
      if (p.mode !== 'gone' && p.mode !== 'cannon') { const k = 1 - Math.exp(-dt * 5.5); s.x += (x - s.x) * k; s.y += (y - s.y) * k; }
      s.a += ((on ? 1 : 0) - s.a) * (1 - Math.exp(-dt * (on ? 3.5 : 1.8)));
    });
  }
  // the outline of a puppet, filled, for her shadow
  function shadowBody(L, X, Y, s, dx, dy) {
    const keep = ctx;
    ctx = L; L.save(); L.translate(dx, dy);
    try { pupOutline(X, Y, s); } finally { L.restore(); ctx = keep; }
  }
  // a shadow falls away from a door that is near
  function shadowPush(x, y) {
    let dx = SH_X, dy = SH_Y;
    for (const d of world.doors) {
      const vx = x - d.x, vy = y - (d.y - d.h / 2), dd = Math.hypot(vx, vy) || 1, k = clamp(1 - dd / 150, 0, 1) * doorVis(d);
      dx += (vx / dd) * 12 * k; dy += (vy / dd) * 12 * k;
    }
    return [dx, dy];
  }
  // the light on the back wall: a grey picture of it, white where it is brightest
  function lightMap(t) {
    const lw = Math.max(1, Math.ceil(cw * LK)), lh = Math.max(1, Math.ceil(ch * LK));
    if (!lightCv) { lightCv = document.createElement('canvas'); lctx = lightCv.getContext('2d'); }
    if (lightCv.width !== lw || lightCv.height !== lh) { lightCv.width = lw; lightCv.height = lh; }
    const L = lctx;
    L.setTransform(1, 0, 0, 1, 0, 0); L.globalCompositeOperation = 'source-over'; L.fillStyle = '#000'; L.fillRect(0, 0, lw, lh);
    L.setTransform(sc * LK, 0, 0, sc * LK, ox * LK, oy * LK);
    L.globalCompositeOperation = 'lighter';
    const glow = (x, y, r, a) => {
      if (a <= 0.004 || r <= 1) return;
      const g = L.createRadialGradient(x, y, 0, x, y, r);
      g.addColorStop(0, 'rgba(255,255,255,' + a.toFixed(3) + ')');
      g.addColorStop(0.35, 'rgba(255,255,255,' + (a * 0.62).toFixed(3) + ')');
      g.addColorStop(0.7, 'rgba(255,255,255,' + (a * 0.2).toFixed(3) + ')');
      g.addColorStop(1, 'rgba(255,255,255,0)');
      L.fillStyle = g; L.fillRect(x - r, y - r, 2 * r, 2 * r);
    };
    // a follow-spot throws a clean round pool on the curtain behind her: an even disc with a short soft edge, no haze
    const pool = (x, y, r, a) => {
      if (a <= 0.004 || r <= 1) return;
      const g = L.createRadialGradient(x, y, 0, x, y, r);
      const A = 'rgba(255,255,255,' + a.toFixed(3) + ')', B = 'rgba(255,255,255,' + (a * 0.5).toFixed(3) + ')';
      g.addColorStop(0, A); g.addColorStop(0.92, A); g.addColorStop(0.935, B); g.addColorStop(0.985, B);
      g.addColorStop(1, 'rgba(255,255,255,0)');
      L.fillStyle = g; L.fillRect(x - r, y - r, 2 * r, 2 * r);
    };
    L.globalCompositeOperation = 'lighten';
    for (const s of spots) pool(s.x, s.y - 14, 118, 0.62 * s.a * (0.55 + 0.45 * houseK));
    // a door does not glow: it is a lit opening, and only when she is free does a little light reach the cloth (while
    // she goes through, her spot is still on her); where it meets another light, the brighter one shows
    world.doors.forEach((d) => { const g = winK; if (g > 0.02) glow(d.x, d.y - d.h / 2, 56 + 30 * g, 0.38 * g * doorVis(d)); });
    L.globalCompositeOperation = 'lighter';
    if (level.dark) for (const q of lightsOf(t)) pool(q.x, q.y, q.r * 0.79, 0.75);
    // shadows on the curtain: the set and the puppets
    L.globalCompositeOperation = 'source-over';
    L.strokeStyle = 'rgba(0,0,0,0.85)'; L.fillStyle = 'rgba(0,0,0,0.85)'; L.lineCap = 'round'; L.lineJoin = 'round';
    for (const pl of world.platforms) {
      if (pl.off || pl.harp != null || pl.rim != null || pl.fold != null) continue;
      L.lineWidth = pl.r * 2; L.beginPath(); L.moveTo(pl.x1 + SH_X, pl.y1 + SH_Y); L.lineTo(pl.x2 + SH_X, pl.y2 + SH_Y); L.stroke();
    }
    for (const b of world.planks) { L.lineWidth = b.r * 2; L.beginPath(); L.moveTo(b.ax + SH_X, b.ay + SH_Y); L.lineTo(b.bx + SH_X, b.by + SH_Y); L.stroke(); }
    for (const w of world.weights) if (!w.gone) { L.beginPath(); L.arc(w.x + SH_X, w.y + SH_Y, w.r, 0, PI2); L.fill(); }
    L.save(); L.translate(SH_X, SH_Y); propShadows(L); L.restore();
    const rw = state === 'rewind' && rewind ? rewind.frames[rewind.k] : null;
    world.puppets.forEach((p, k) => {
      if (rw) {
        if (rw.meta[k * 2 + 1] === 2 || rw.meta[k * 2 + 1] === 4 || rw.meta[k * 2] <= 0.05) return;
        fromSnap(rw, k); const q = shadowPush(GX[I.HEAD], GY[I.HEAD]);
        shadowBody(L, GX, GY, p.s, q[0], q[1]);
        return;
      }
      if (p.mode === 'gone' || p.mode === 'cannon' || p.alpha <= 0.05) return;
      const q = shadowPush(p.x[I.HEAD], p.y[I.HEAD]);
      L.globalAlpha = clamp(p.alpha, 0, 1);
      shadowBody(L, p.x, p.y, p.s, q[0], q[1]);
      L.globalAlpha = 1;
    });
    L.globalCompositeOperation = 'source-over';
    return lightCv;
  }
  // ---------- the back of the stage on the GPU: velvet folds, lit pixel by pixel ----------
  // The follow-spot is a lamp high above: it throws a round pool with a clean edge on the curtain and shows its beam in
  // the haze on the way down. A door is a lit opening, and lights the cloth only when she is free (as without WebGL):
  // then it is a lamp standing close to the cloth, its light rakes across the folds and
  // carves them out. The set and the puppets throw two shadows: a short one from the spot and a long one away from a
  // door. Without WebGL the flat light map above does the same work, only simpler.
  const BACK_FS = [
    'precision highp float;',
    'uniform vec2 uRes, uO, uCO, uShK, uShT;',
    'uniform float uPx, uSc, uT, uBar, uNS, uND, uNK, uTopCss;',
    'uniform vec4 uView;',
    'uniform vec3 uMood, uDoorCol;',
    'uniform vec4 uSpot[4];',
    'uniform vec4 uDoor[4];',
    'uniform vec4 uDoorB[4];',
    'uniform vec4 uDark[3];',
    'uniform vec4 uK;', // albedo, haze, door glow, door power
    'uniform sampler2D uSh;',
    'const float TAU = 6.28318531;',
    'float hash(vec2 p) { p = fract(p * vec2(123.34, 456.21)); p += dot(p, p + 45.32); return fract(p.x * p.y); }',
    'float vnoise(vec2 p) { vec2 i = floor(p), f = fract(p); f = f * f * (3.0 - 2.0 * f);',
    '  return mix(mix(hash(i), hash(i + vec2(1.0, 0.0)), f.x), mix(hash(i + vec2(0.0, 1.0)), hash(i + vec2(1.0, 1.0)), f.x), f.y); }',
    // a step from 0 to 1 where x passes a, with an edge as wide as a pixel (or a little more where the GPU cannot tell)
    'float stp(float x, float a) {',
    '#ifdef FW',
    '  float w = max(fwidth(x), 1e-4) * 0.7;',
    '#else',
    '  float w = 0.025;',
    '#endif',
    '  return smoothstep(a - w, a + w, x);',
    '}',
    // the light on the cloth in four flat tones, as the puppets and the glove are lit
    // the map of the shadows is small: read between its pixels on a smooth curve, not straight lines, so that its
    // edges, made harder below, do not show the pixels (four reads; a cubic B-spline)
    'vec4 cub(float v) { vec4 n = vec4(1.0, 2.0, 3.0, 4.0) - v, s = n * n * n; float x = s.x, y = s.y - 4.0 * s.x, z = s.z - 4.0 * s.y + 6.0 * s.x; return vec4(x, y, z, 6.0 - x - y - z) / 6.0; }',
    'float shTex(vec2 uv) {',
    '  vec2 st = uv / uShT - 0.5, f = fract(st); st -= f;',
    '  vec4 xc = cub(f.x), yc = cub(f.y), c = st.xxyy + vec2(-0.5, 1.5).xyxy, s = vec4(xc.xz + xc.yw, yc.xz + yc.yw);',
    '  vec4 o = (c + vec4(xc.yw, yc.yw) / s) * uShT.xxyy;',
    '  float a = texture2D(uSh, o.xz).r, b = texture2D(uSh, o.yz).r, d = texture2D(uSh, o.xw).r, e = texture2D(uSh, o.yw).r;',
    '  float sx = s.x / (s.x + s.y), sy = s.z / (s.z + s.w);',
    '  return mix(mix(e, d, sx), mix(b, a, sx), sy);',
    '}',
    'float toon(float x) { return 0.08 + 0.3 * stp(x, 0.15) + 0.32 * stp(x, 0.42) + 0.3 * stp(x, 0.8); }',
    // the depth of the cloth across it: big folds, round in front and pinched at the back, with smaller ones on them
    // (with its slope, worked out by hand so it is computed once)
    'vec2 Z(float u) {',
    '  float b = TAU * u / 127.0 + 1.7, a1 = TAU * u / 29.0 + 1.3 * sin(b), da1 = TAU / 29.0 + 1.3 * cos(b) * TAU / 127.0;',
    '  float q = max(0.0, 0.5 - 0.5 * sin(a1)), p7 = pow(q, 0.7);',
    '  float c2 = TAU * u / 61.0, a2 = TAU * u / 11.3 + 0.6 + 0.9 * sin(c2), da2 = TAU / 11.3 + 0.9 * cos(c2) * TAU / 61.0;',
    '  float a3 = TAU * u / 53.0 + 2.1;',
    '  return vec2(6.5 * (1.0 - q * p7) + 0.9 * sin(a2) + 1.9 * sin(a3),',
    '    6.5 * 1.7 * p7 * 0.5 * cos(a1) * da1 + 0.9 * cos(a2) * da2 + 1.9 * cos(a3) * TAU / 53.0);',
    '}',
    'void main() {',
    '  vec2 css = vec2(gl_FragCoord.x, uRes.y - gl_FragCoord.y) / uPx;',
    '  vec2 w = (css - uO) / uSc;',
    '  vec2 c = (css - uCO) / uSc;',
    // the cloth hangs a little unevenly and breathes
    '  float a1 = c.y / 170.0 + 0.4, a2 = c.y / 61.0, a3 = c.y / 83.0 - uT * 0.45;',
    '  float u = c.x + 5.0 * sin(a1) + 2.0 * sin(a2) + 1.1 * sin(a3);',
    '  float dsw = cos(a1) * (5.0 / 170.0) + cos(a2) * (2.0 / 61.0) + cos(a3) * (1.1 / 83.0);',
    '  vec2 zz = Z(u); float z = zz.x, dz = zz.y;',
    '  vec3 n = normalize(vec3(-dz, -dz * dsw, 1.0));',
    '  vec3 P = vec3(w, z);',
    '  float ao = 0.32 + 0.68 * smoothstep(-2.0, 7.5, z);',
    // velvet: its pile catches the light where the cloth turns away from the eye
    '  float sheen = pow(1.0 - n.z, 1.3);',
    '  float top = 0.22 + 0.78 * clamp((c.y - (uBar - 70.0)) / 120.0, 0.0, 1.0);',
    '  float grain = 1.0;',
    // the shadows: red is the spot\'s, green and blue are the doors\'
    '  vec2 uv = css * uShK;',
    '  vec3 sa = texture2D(uSh, uv).rgb * 0.3 + (texture2D(uSh, uv + vec2(uShT.x, 0.0)).rgb + texture2D(uSh, uv - vec2(uShT.x, 0.0)).rgb',
    '    + texture2D(uSh, uv + vec2(0.0, uShT.y)).rgb + texture2D(uSh, uv - vec2(0.0, uShT.y)).rgb) * 0.175;',
    '  vec3 sb = (texture2D(uSh, uv + uShT * vec2(2.4, 2.4)).rgb + texture2D(uSh, uv + uShT * vec2(-2.4, 2.4)).rgb',
    '    + texture2D(uSh, uv + uShT * vec2(2.4, -2.4)).rgb + texture2D(uSh, uv + uShT * vec2(-2.4, -2.4)).rgb) * 0.25;',
    // the spot is small and far: the edge of its shadow is harder than the small map of it would give
    '  float shS = smoothstep(0.1, 0.7, shTex(uv)); vec2 shD = mix(sa.gb, sb.gb, 0.55);',
    '  float smoke = 0.5;',
    // the follow-spot hangs high in front, a little to the left: the folds turn their left sides to it
    '  vec3 ls = normalize(vec3(-0.22, -0.45, 1.0)); vec2 bd = normalize(vec2(-0.22, -0.45));',
    '  float dls = max(dot(n, ls), 0.0);',
    '  float beamTop = smoothstep(uTopCss - 6.0, uTopCss + 70.0, css.y);',
    '  float spot = 0.0, haze = 0.0, F = toon(ao * (dls * dls * 0.95 + dls * sheen * 0.7 + 0.03));',
    '  for (int i = 0; i < 4; i++) {',
    '    if (float(i) >= uNS) break;',
    '    vec4 s = uSpot[i];',
    '    if (s.w < 0.004) continue;',
    '    float d = length((w - s.xy) / vec2(s.z, s.z * 1.08));',
    '    float ee = 1.1 / (s.z * uSc * uPx), pool = 0.5 * (1.0 - smoothstep(1.0 - ee, 1.0 + ee, d)) + 0.5 * (1.0 - smoothstep(0.93 - ee, 0.93 + ee, d));',
    '    spot = max(spot, s.w * pool);',
    // the beam in the haze, from the lamp down to the pool
    '  }',
    '  spot *= F * (1.0 - 0.9 * shS);',
    '  float door = 0.0, glow = 0.0;',
    '  for (int i = 0; i < 4; i++) {',
    '    if (float(i) >= uND) break;',
    '    vec4 d = uDoor[i]; vec4 e = uDoorB[i];',
    '    if (d.w < 0.004) continue;',
    '    vec3 Ld = vec3(d.xy, 22.0) - P;',
    '    float dist = length(Ld);',
    '    float diff = max(dot(n, Ld / dist), 0.0);',
    '    float fall = (1.0 - smoothstep(0.5 * e.x, e.x, dist)) / (1.0 + dist * dist / 1500.0);',
    '    float sh = e.z < 0.5 ? shD.x : shD.y;',
    '    float fd = fall * (0.75 + 0.5 * diff), pd = 0.16 * stp(fd, 0.12) + 0.24 * stp(fd, 0.3) + 0.4 * stp(fd, 0.6);',
    // where the light of two doors meets, the brighter one lights the cloth: lights do not add up here
    '    door = max(door, d.w * pd * toon(ao * (diff * diff * 0.6 + diff * 0.25 + diff * sheen * 0.8 + 0.04) / 1.1) * (1.0 - 0.95 * sh));',
    // a little of the light hangs in the air around the opening
    '    vec2 r = (w - vec2(d.x, d.y + d.z * 0.12)) / vec2(e.w * 0.5 + 16.0 + 14.0 * e.y, d.z * 0.5 + 16.0 + 14.0 * e.y);',
    '    glow += e.y * exp(-dot(r, r) * 1.5) * (0.7 + 0.3 * smoke);',
    '  }',
    '  float dark = 0.0;',
    '  for (int i = 0; i < 3; i++) {',
    '    if (float(i) >= uNK) break;',
    '    vec4 k = uDark[i];',
    '    float d = length(w - k.xy) / k.z;',
    '    float ek = 1.1 / (k.z * uSc * uPx);',
    '    dark += k.w * (0.5 * (1.0 - smoothstep(0.71 - ek, 0.71 + ek, d)) + 0.5 * (1.0 - smoothstep(0.78 - ek, 0.78 + ek, d))) * toon(ao * (0.8 * max(dot(n, normalize(vec3(k.xy - w, 240.0))), 0.0) + 0.2));',
    '  }',
    '  float alb = uK.x * top;',
    // where the light of a door and of a spot meet, the brighter of the two lights the cloth: they do not add up
    '  vec3 col = alb * max(uMood * (spot + dark) * uK.w, uDoorCol * door);',
    '  col += uMood * haze * uK.y + uDoorCol * glow * uK.z;',
    '  col += (hash(gl_FragCoord.xy) - 0.5) / 255.0;',
    '  gl_FragColor = vec4(col, 1.0);',
    '}',
  ].join('\n');
  let bg = null; // the GPU back: its context, program, uniforms and the shadow texture
  let backQ = 0; // pixels of the back per css pixel (0: as many as the screen has, up to two)
  // if the frames come slowly, the back is drawn with fewer pixels, but never fewer than the css has: below that the
  // hard edges of the shadows on the cloth show their pixels. A step down stays only if the frames then come quicker:
  // a screen held at thirty frames (a phone saving its battery) is no quicker with fewer pixels, and the back would
  // go coarse for nothing; then the pixels come back and the watch stops
  let paceAcc = 0, paceN = 0, paceSlow = 0, paceTry = null, paceDone = false;
  function watchPace(dt) {
    if (!bg || paceDone || document.hidden || clock < 1.5 || window.__nitiBackQ) return;
    paceAcc += dt; paceN++;
    if (paceN < 40) return;
    const avg = paceAcc / paceN;
    paceAcc = 0; paceN = 0;
    if (paceTry) {
      if (avg > paceTry.avg * 0.88) { backQ = paceTry.q; paceDone = true; }
      paceTry = null; paceSlow = 0;
      return;
    }
    const q = backQ || Math.min(2, dpr);
    paceSlow = avg > 0.021 ? paceSlow + 1 : 0;
    if (paceSlow >= 2 && q > 1) { paceTry = { q: backQ, avg }; backQ = Math.max(1, q * 0.7); paceSlow = 0; }
  }
  const shCv = document.createElement('canvas'), shCtx = shCv.getContext('2d');
  function initBackGL(cv) {
    if (!cv || window.__nitiNoGL) return null;
    let gl = null;
    try { gl = cv.getContext('webgl', { alpha: false, antialias: false, depth: false, stencil: false, premultipliedAlpha: false, powerPreference: 'low-power' }); } catch (e) { gl = null; }
    if (!gl) return null;
    const mk = (type, src) => { const s = gl.createShader(type); gl.shaderSource(s, src); gl.compileShader(s); return gl.getShaderParameter(s, gl.COMPILE_STATUS) ? s : (console.warn(gl.getShaderInfoLog(s)), null); };
    const fw = gl.getExtension('OES_standard_derivatives');
    const vs = mk(gl.VERTEX_SHADER, 'attribute vec2 p; void main() { gl_Position = vec4(p, 0.0, 1.0); }'), fs = mk(gl.FRAGMENT_SHADER, (fw ? '#extension GL_OES_standard_derivatives : enable\n#define FW 1\n' : '') + BACK_FS);
    if (!vs || !fs) return { gl, failed: true };
    const prog = gl.createProgram();
    gl.attachShader(prog, vs); gl.attachShader(prog, fs); gl.linkProgram(prog);
    if (!gl.getProgramParameter(prog, gl.LINK_STATUS)) return { gl, failed: true };
    gl.useProgram(prog);
    const buf = gl.createBuffer();
    gl.bindBuffer(gl.ARRAY_BUFFER, buf);
    // one triangle that covers the screen
    gl.bufferData(gl.ARRAY_BUFFER, new Float32Array([-1, -1, 3, -1, -1, 3]), gl.STATIC_DRAW);
    const ap = gl.getAttribLocation(prog, 'p');
    gl.enableVertexAttribArray(ap); gl.vertexAttribPointer(ap, 2, gl.FLOAT, false, 0, 0);
    const tex = gl.createTexture();
    gl.bindTexture(gl.TEXTURE_2D, tex);
    gl.texParameteri(gl.TEXTURE_2D, gl.TEXTURE_MIN_FILTER, gl.LINEAR); gl.texParameteri(gl.TEXTURE_2D, gl.TEXTURE_MAG_FILTER, gl.LINEAR);
    gl.texParameteri(gl.TEXTURE_2D, gl.TEXTURE_WRAP_S, gl.CLAMP_TO_EDGE); gl.texParameteri(gl.TEXTURE_2D, gl.TEXTURE_WRAP_T, gl.CLAMP_TO_EDGE);
    const loc = {};
    for (const k of ['uRes', 'uO', 'uCO', 'uShK', 'uShT', 'uPx', 'uSc', 'uT', 'uBar', 'uTopCss', 'uNS', 'uND', 'uNK', 'uView', 'uMood', 'uDoorCol', 'uSpot', 'uDoor', 'uDoorB', 'uDark', 'uK', 'uSh']) loc[k] = gl.getUniformLocation(prog, k);
    gl.uniform1i(loc.uSh, 0);
    // a GPU that is really the processor (no graphics card to hand) draws the back with few pixels from the start
    let soft = false;
    try { const dbg = gl.getExtension('WEBGL_debug_renderer_info'); soft = /swiftshader|llvmpipe|software|basic render/i.test(String(gl.getParameter(dbg ? dbg.UNMASKED_RENDERER_WEBGL : gl.RENDERER))); } catch (e) { /* unknown */ }
    if (soft) backQ = 0.5;
    return { gl, prog, loc, tex, soft, spot: new Float32Array(16), door: new Float32Array(16), doorB: new Float32Array(16), dark: new Float32Array(12) };
  }
  // the shadows, in a small picture: red where the spot cannot reach, green and blue where the first and second door cannot
  // under a door's lamp a ledge is a shelf: all the cloth behind it, away from the lamp, is in its shade
  function shelfShade(S, d, x1, y1, x2, y2, r) {
    const F = 7, ax = x1 + (x1 - d.x) * F, ay = y1 + (y1 - d.ly) * F, bx = x2 + (x2 - d.x) * F, by = y2 + (y2 - d.ly) * F;
    S.beginPath(); S.moveTo(x1, y1); S.lineTo(x2, y2); S.lineTo(bx, by); S.lineTo(ax, ay); S.closePath(); S.fill();
    S.lineWidth = r * 2; S.beginPath(); S.moveTo(x1, y1); S.lineTo(x2, y2); S.stroke();
  }
  // the machinery throws its shadow on the cloth as the puppets and the ledges do: a plain silhouette of every grey
  // thing (wheels, the hand, shears, fans, winches, valves, carriages, hooks, blades, cannons), in S's own fill
  function propShadows(S) {
    const disc = (x, y, r) => { S.beginPath(); S.arc(x, y, r, 0, PI2); S.fill(); };
    const seg = (x1, y1, x2, y2, w) => { S.lineWidth = w; S.beginPath(); S.moveTo(x1, y1); S.lineTo(x2, y2); S.stroke(); };
    const ring = (x, y, r, w) => { S.lineWidth = w; S.beginPath(); S.arc(x, y, r, 0, PI2); S.stroke(); };
    for (const s of world.strings) if (s.kind === 'pulley') for (const K of s.span > 1 ? [s.K, s.K2] : [s.K]) disc(K.x, K.y + WHEEL_R, WHEEL_R);
    const rt = state === 'rewind' && rewind ? rewind.frames[rewind.k].t : world.t;
    (world.rigs || []).forEach((rig, ri) => {
      const p = C.rigPos(rig, world.rigT(ri, rt));
      if (rig.hand) {
        const m = world.master && world.master.rig === ri ? world.master : null;
        if (m && !m.alive) return;
        const h = stageHand(rig, ri, p, rt);
        if (!h) return;
        let half = 22;
        for (const st of world.strings) if (st.rig === ri) half = Math.max(half, Math.abs(st.rdx || 0) + 8);
        S.save(); S.translate(h.x, h.y); S.rotate(h.a); seg(-half, 0, half, 0, 5); S.restore();
        // the glove and its sleeve
        const keep = ctx; ctx = S; gloveShape(h.G.L, h.G.arm); ctx = keep;
        return;
      }
      if (rig.t === 'car') {
        S.fillRect(p[0] - 13, p[1] - 4, 26, 8);
        seg(p[0], p[1] + 4, p[0], p[1] + CAR_RING - 6.5, 2); ring(p[0], p[1] + CAR_RING, 6.5, 1.8);
        return;
      }
      if (rig.t === 'yank') {
        let half = 16;
        for (const st of world.strings) if (st.rig === ri) half = Math.max(half, Math.abs(st.rdx || 0) + 7);
        const sl = C.yankSleeve(rig);
        seg(p[0] - half, p[1], p[0] + half, p[1], 5); seg(p[0], p[1] - 7, p[0], p[1] + 7, 4);
        seg(p[0], p[1] - 7, sl[0], sl[1], 2.6); seg(sl[0], sl[1], sl[2], sl[3], 10);
        return;
      }
      if (rig.t === 'snip') {
        // the two halves as snipHalf draws them: the shank and the loop off to its own side, the boss round the screw
        const a0 = ((rig.ang || 0) * Math.PI) / 180, Lh = snipLen(ri) * (rig.grip || 1);
        for (const sd of [-1, 1]) {
          const a = a0 + sd * p[2], ux = Math.cos(a), uy = Math.sin(a), nx = -uy, ny = ux, shank = Lh * 0.27, rl = Lh * 0.125, rw = Lh * 0.088, off = (rw - 0.6) * sd;
          const lx = rig.cx - ux * (shank + rl) + nx * off, ly = rig.cy - uy * (shank + rl) + ny * off;
          seg(rig.cx, rig.cy, lx + ux * (rl - 1.2), ly + uy * (rl - 1.2), 4);
          S.lineWidth = 3.4; S.beginPath(); S.ellipse(lx, ly, rl - 1.7, rw - 1.7, a, 0, PI2); S.stroke();
        }
        disc(rig.cx, rig.cy, 4.6);
        return;
      }
      if (rig.plat) return;
      if (rig.t === 'wheel') {
        ring(rig.cx, rig.cy, rig.r, 5);
        for (let k = 0; k < 3; k++) { const a = p[2] + (k * PI2) / 3; seg(rig.cx, rig.cy, rig.cx + Math.cos(a) * rig.r, rig.cy + Math.sin(a) * rig.r, 3.5); }
        disc(rig.cx, rig.cy, 5.5);
      } else S.fillRect(p[0] - 13, p[1] - 4, 26, 8);
    });
    for (const hk of world.hooks) if (hk.state === 'ready') ring(hk.x, hk.y, 4.5, 1.5);
    for (const b of world.blades) {
      if (holderOf(b)) seg(b.x1 - b.dx, b.y1 - b.dy + 3, b.x1, b.y1, 3);
      bladeShape(S, b);
    }
    for (const fn of world.fans) {
      const ux = fn.ux, uy = fn.uy, fx = fn.x + ux * 7.5, fy = fn.y + uy * 7.5;
      seg(fn.x - ux * 6, fn.y - uy * 6, fn.x + ux * 5, fn.y + uy * 5, 9);
      S.beginPath(); S.ellipse(fx, fy, 13 * 0.6 + 1.6, 13 + 1.6, Math.atan2(uy, ux), 0, PI2); S.fill();
    }
    world.handles.forEach((h) => {
      if (h.kind === 'winch' || h.kind === 'valve') {
        const kn = knobOf(h, h.pull);
        if (h.kind === 'winch') { disc(h.x, h.y, WINCH_R + 2); seg(h.x, h.y, kn[0], kn[1], 5); }
        else {
          ring(h.x, h.y, VALVE_R, 4.5);
          const a = winchAng(h, h.pull);
          for (let j = 0; j < 4; j++) { const b = a + (j * Math.PI) / 2; seg(h.x, h.y, h.x + Math.cos(b) * VALVE_R, h.y + Math.sin(b) * VALVE_R, 3); }
        }
        ring(kn[0], kn[1], 6.5, 1.8);
      } else ring(h.x, h.y + h.pull, 6.5, 1.8);
    });
    for (const c of world.cannons) {
      S.beginPath(); S.moveTo(c.x, c.y); S.lineTo(c.x - 13, c.y + 25); S.lineTo(c.x + 13, c.y + 25); S.closePath(); S.fill();
      S.save(); S.translate(c.x, c.y); S.rotate((c.ang * Math.PI) / 180); seg(-12, 0, c.len - 4, 0, 22); S.restore();
    }
    for (const h of world.hoops) { S.lineWidth = 3; S.beginPath(); S.ellipse(h.x, h.y, h.r + 1, h.r * HOOP_K, Math.atan2(h.uy, h.ux), 0, PI2); S.stroke(); }
    for (const c of world.curtains) { const a = world.platforms[c.folds[0]].x1, b = world.platforms[c.folds[c.folds.length - 1]].x1; S.fillRect(Math.min(a, b) - 2.8, c.y1, Math.abs(b - a) + 5.6, c.y2 - c.y1 + 3); }
    const rwp = state === 'rewind' && rewind ? rewind.frames[rewind.k].pn : null;
    world.pins.forEach((q, i) => { const o = i * 4; if (rwp) seg(rwp[o], rwp[o + 1], rwp[o + 2], rwp[o + 3], q.r * 2); else seg(q.ax, q.ay, q.bx, q.by, q.r * 2); });
    for (const h of world.harps) if (h.kind === 'ledge') { const q = C.harpPts(h, h.depth); seg(q[0][0], q[0][1], q[1][0], q[1][1], 10); }
  }
  function castShadows(S, door) {
    for (const pl of world.platforms) {
      if (pl.off || pl.harp != null || pl.rim != null || pl.fold != null) continue;
      if (door) { shelfShade(S, door, pl.x1, pl.y1, pl.x2, pl.y2, pl.r); continue; }
      S.lineWidth = pl.r * 2; S.beginPath(); S.moveTo(pl.x1, pl.y1); S.lineTo(pl.x2, pl.y2); S.stroke();
    }
    for (const b of world.planks) {
      if (door) { shelfShade(S, door, b.ax, b.ay, b.bx, b.by, b.r); continue; }
      S.lineWidth = b.r * 2; S.beginPath(); S.moveTo(b.ax, b.ay); S.lineTo(b.bx, b.by); S.stroke();
    }
    if (door) { S.save(); S.translate(door.x, door.ly); S.scale(DOOR_K, DOOR_K); S.translate(-door.x, -door.ly); }
    for (const w of world.weights) if (!w.gone) { S.beginPath(); S.arc(w.x, w.y, w.r, 0, PI2); S.fill(); }
    propShadows(S);
    const rw = state === 'rewind' && rewind ? rewind.frames[rewind.k] : null;
    world.puppets.forEach((p, k) => {
      let X = p.x, Y = p.y, a = clamp(p.alpha, 0, 1);
      if (rw) {
        if (rw.meta[k * 2 + 1] === 2 || rw.meta[k * 2 + 1] === 4 || rw.meta[k * 2] <= 0.05) return;
        fromSnap(rw, k); X = GX; Y = GY; a = 1;
      } else if (p.mode === 'gone' || p.mode === 'cannon' || p.alpha <= 0.05) return;
      // close to the lamp of a door the shadow grows huge and soft, and is lost
      if (door) { const dd = Math.hypot(X[I.HEAD] - door.x, Y[I.HEAD] - door.ly); a *= clamp((dd - 20) / 40, 0, 1); }
      if (a <= 0.02) return;
      S.globalAlpha = a;
      shadowBody(S, X, Y, p.s, 0, 0);
      S.globalAlpha = 1;
    });
    if (door) S.restore();
  }
  const DOOR_K = 1.65; // how much bigger a shadow is on the cloth than the thing in front of a door
  const SPOT_SH = [8.5, 17]; // where the spot throws a shadow on the cloth: it hangs high in front, a little to the left
  function shadowMask() {
    const lw = Math.max(1, Math.ceil(cw * LK)), lh = Math.max(1, Math.ceil(ch * LK)), S = shCtx;
    if (shCv.width !== lw || shCv.height !== lh) { shCv.width = lw; shCv.height = lh; }
    S.setTransform(1, 0, 0, 1, 0, 0); S.globalCompositeOperation = 'source-over'; S.fillStyle = '#000'; S.fillRect(0, 0, lw, lh);
    S.globalCompositeOperation = 'lighter'; S.lineCap = 'round'; S.lineJoin = 'round';
    S.setTransform(sc * LK, 0, 0, sc * LK, (ox + SPOT_SH[0] * sc) * LK, (oy + SPOT_SH[1] * sc) * LK);
    S.strokeStyle = S.fillStyle = '#f00';
    castShadows(S, null);
    S.setTransform(sc * LK, 0, 0, sc * LK, ox * LK, oy * LK);
    world.doors.forEach((d, i) => {
      if (i > 1 || doorVis(d) <= 0.01) return;
      S.strokeStyle = S.fillStyle = i ? '#00f' : '#0f0';
      castShadows(S, { x: d.x, ly: d.y - d.h * 0.5 });
    });
    S.globalCompositeOperation = 'source-over';
    return [lw, lh];
  }
  function drawBackGL(t) {
    const g = bg.gl, L = bg.loc;
    const q = window.__nitiBackQ || backQ || Math.min(2, dpr), bw = Math.max(1, Math.round(cw * q)), bh = Math.max(1, Math.round(ch * q));
    if (backCv.width !== bw || backCv.height !== bh) { backCv.width = bw; backCv.height = bh; }
    g.viewport(0, 0, bw, bh);
    const [lw, lh] = shadowMask();
    g.activeTexture(g.TEXTURE0); g.bindTexture(g.TEXTURE_2D, bg.tex);
    g.texImage2D(g.TEXTURE_2D, 0, g.RGB, g.RGB, g.UNSIGNED_BYTE, shCv);
    g.uniform2f(L.uRes, bw, bh); g.uniform1f(L.uPx, bw / cw);
    g.uniform2f(L.uO, ox, oy); g.uniform1f(L.uSc, sc);
    // the curtain hangs far behind the play: on a big stage it moves at half the speed of the world
    g.uniform2f(L.uCO, baseOx - cam.x * sc * 0.5, baseOy - cam.y * sc * 0.5);
    g.uniform2f(L.uShK, LK / lw, LK / lh); g.uniform2f(L.uShT, 1 / lw, 1 / lh);
    g.uniform1f(L.uT, reduced ? 0 : t); g.uniform1f(L.uBar, BAR); g.uniform1f(L.uTopCss, BAR * sc + oy);
    g.uniform4f(L.uView, -ox / sc, -oy / sc, cw / sc, ch / sc);
    const m = moodOf();
    g.uniform3f(L.uMood, m[0] / 255, m[1] / 255, m[2] / 255); g.uniform3f(L.uDoorCol, 1, 0.975, 0.94);
    const sp = bg.spot; sp.fill(0);
    const ns = Math.min(4, spots.length);
    for (let k = 0; k < ns; k++) { const s = spots[k]; sp[k * 4] = s.x; sp[k * 4 + 1] = s.y - 14; sp[k * 4 + 2] = 124; sp[k * 4 + 3] = s.a * (0.5 + 0.5 * houseK); }
    g.uniform4fv(L.uSpot, sp); g.uniform1f(L.uNS, ns);
    const dr = bg.door, db = bg.doorB; dr.fill(0); db.fill(0);
    const nd = Math.min(4, world.doors.length);
    for (let k = 0; k < nd; k++) {
      const d = world.doors[k], gl0 = doorGlow[k] || 0;
      const vis = doorVis(d) * (world.pools.length && world.flooded(d) ? 0.22 : 1);
      // the cloth round a door is lit only when she is free: while she goes through, her spot is still on her, and two
      // lights would lie one over the other there; the opening itself brightens instead
      dr[k * 4] = d.x; dr[k * 4 + 1] = d.y - d.h * 0.5; dr[k * 4 + 2] = d.h; dr[k * 4 + 3] = vis * 8.4 * winK * (0.55 + 0.45 * houseK);
      db[k * 4] = 200 + 50 * gl0 + 170 * winK; db[k * 4 + 1] = vis * (0.55 + 0.6 * gl0 + 0.8 * winK); db[k * 4 + 2] = k === 1 ? 1 : 0; db[k * 4 + 3] = d.w;
    }
    g.uniform4fv(L.uDoor, dr); g.uniform4fv(L.uDoorB, db); g.uniform1f(L.uND, nd);
    const dk = bg.dark; dk.fill(0);
    let nk = 0;
    if (level.dark) for (const q2 of lightsOf(t)) { if (nk >= 3) break; dk[nk * 4] = q2.x; dk[nk * 4 + 1] = q2.y; dk[nk * 4 + 2] = q2.r; dk[nk * 4 + 3] = 0.7; nk++; }
    g.uniform4fv(L.uDark, dk); g.uniform1f(L.uNK, nk);
    const K = window.__nitiBackK || [0.3, 0, 0, 1];
    g.uniform4f(L.uK, K[0], K[1], K[2], K[3]);
    g.drawArrays(g.TRIANGLES, 0, 3);
  }
  // the back of the stage: the curtain where the light falls on it, black everywhere else. It lives on its own canvas
  // under the stage: the browser lays it under the play, and the stage canvas is only cleared, never filled
  let backCv = $('back'), backCtx = null;
  if (backCv) {
    bg = initBackGL(backCv);
    if (bg && bg.failed) { bg = null; swapBack(); }
    else if (!bg) backCtx = backCv.getContext('2d');
    else backCv.addEventListener('webglcontextlost', lostBack);
  }
  // a canvas once given to WebGL cannot draw in 2D: a fresh one takes its place
  function swapBack() {
    const n = document.createElement('canvas');
    n.id = 'back'; n.setAttribute('aria-hidden', 'true');
    backCv.replaceWith(n); backCv = n; backCtx = n.getContext('2d');
  }
  // the phone may take the GPU back (the page put away, memory short): the back goes on in 2D at once, and asks for
  // the GPU again a moment later
  function lostBack(e) { e.preventDefault(); bg = null; swapBack(); setTimeout(regainGL, 1500); }
  let compCv = null, compCtx = null;
  function drawBackdrop(t) {
    const dt = clamp(t - atmoLast, 0, 0.05); atmoLast = t;
    stepSpots(dt); stepMotes(dt);
    const wantH = state === 'lost' || state === 'rewind' ? 0.45 : 1, wantW = state === 'won' ? 1 : 0;
    houseK += (wantH - houseK) * (1 - Math.exp(-dt * 3));
    winK += (wantW - winK) * (1 - Math.exp(-dt * (wantW ? 1.4 : 6)));
    if (bg) {
      drawBackGL(t);
      ctx.setTransform(1, 0, 0, 1, 0, 0); ctx.clearRect(0, 0, cw * dpr, ch * dpr);
      return;
    }
    const cu = curtain(), lm = lightMap(t);
    let K = backCtx, kc = backCv;
    if (!K) {
      if (!compCv) { compCv = document.createElement('canvas'); compCtx = compCv.getContext('2d'); }
      K = compCtx; kc = compCv;
    }
    if (kc.width !== cu.width || kc.height !== cu.height) { kc.width = cu.width; kc.height = cu.height; }
    K.globalCompositeOperation = 'copy'; K.drawImage(cu, 0, 0);
    K.globalCompositeOperation = 'multiply'; K.drawImage(lm, 0, 0, lm.width / LK, lm.height / LK);
    K.globalCompositeOperation = 'source-over';
    ctx.setTransform(1, 0, 0, 1, 0, 0);
    if (K === backCtx) ctx.clearRect(0, 0, cw * dpr, ch * dpr);
    else ctx.drawImage(compCv, 0, 0, cw * dpr, ch * dpr);
  }
  // dust in the air: it is there everywhere, but only the light shows it
  function stepMotes(dt) {
    const vx = -ox / sc, vy = -oy / sc, vw = cw / sc, vh = ch / sc;
    if (!motes.length) for (let k = 0; k < 40; k++) motes.push({ x: vx + Math.random() * vw, y: vy + Math.random() * vh, vx: 0, vy: 0, s: 0.45 + Math.random() * 0.55, ph: Math.random() * 9 });
    const damp = Math.exp(-dt * 0.9);
    for (const m of motes) {
      if (!reduced) {
        m.vx = m.vx * damp + (Math.random() - 0.5) * 26 * dt; m.vy = m.vy * damp + ((Math.random() - 0.5) * 26 - 2.5) * dt;
        m.x += m.vx * dt; m.y += m.vy * dt;
      }
      // what drifts out of the view comes back in on the other side
      m.x = vx + ((((m.x - vx) % vw) + vw) % vw); m.y = vy + ((((m.y - vy) % vh) + vh) % vh);
    }
  }
  function drawMotes(t) {
    if (reduced) return;
    // only the light shows the dust, and only faintly: the spot's pool and its beam (on the GPU back), and a door when
    // she is free
    const vy = -oy / sc, BX = -0.439, BY = -0.898;
    for (const m of motes) {
      let b = 0;
      for (const s of spots) {
        if (s.a < 0.02) continue;
        const px = m.x - s.x, py = m.y - (s.y - 14), q = Math.hypot(px, py) / 110;
        if (q < 1) b += (1 - q * q) * 0.3 * s.a;
        if (!bg) continue;
        const al = (s.y - 14 - vy + 160) / -BY, tt = 1 - (px * BX + py * BY) / al;
        if (tt <= 0.2 || tt >= 1) continue;
        const lat = Math.abs(px * BY - py * BX) / (10 + (124 * 0.95 - 10) * tt);
        if (lat < 1) b += (1 - lat) * 0.32 * s.a * (1 - tt * 0.5);
      }
      if (bg) world.doors.forEach((d, i) => { const q = Math.hypot(m.x - d.x, m.y - (d.y - d.h * 0.45)) / (62 + 30 * Math.max(doorGlow[i] || 0, winK)); if (q < 1) b += (1 - q * q) * 0.38 * doorVis(d) * winK; });
      const a = Math.min(0.3, b * (0.6 + 0.4 * Math.sin(t * 1.6 + m.ph)));
      if (a < 0.03) continue;
      ctx.fillStyle = 'rgba(255,244,228,' + a.toFixed(3) + ')';
      ctx.beginPath(); ctx.arc(m.x, m.y, m.s, 0, PI2); ctx.fill();
    }
  }
  // ---------- the house curtain: heavy red velvet over the stage ----------
  // Each half hangs from a row of carriers on a track, one at every turn of its pleats. Only the carrier at the leading
  // edge is hauled. Going off, it runs into the next carrier and pushes it along, then the two push the third: the
  // pleats gather into a tight pack at the edge that sweeps aside, taking up more cloth as it goes, while the rest of
  // the half still hangs as it did. Coming on, the leading carrier drags the others out one by one by the cloth between
  // them. Below every carrier the cloth hangs as a chain does, so the hem comes after the top and swings when it stops,
  // and at the foot of the pack the pleats fan out a little, as heavy cloth does. The cloth between two carriers keeps
  // its length: the closer they come, the deeper it folds. Footlights light it from below and a spot from the front, a
  // little to the left; the velvet's pile shines where the cloth turns away from the eye.
  const DR_N = 24;
  const DRAPE_VS = [
    'attribute vec4 a;', // x, y in the half's own frame (css px, the leading edge to the right); where on the cloth (in pleats) and how wide the pleat is there
    'attribute vec2 b;', // where the leading edge is on this row, and how much cloth the pleat holds
    'uniform vec2 uView;',
    'uniform float uMir;',
    'varying vec4 v; varying vec2 w;',
    'void main() { v = a; w = b; float x = uMir > 0.5 ? uView.x - a.x : a.x;',
    '  gl_Position = vec4(x / uView.x * 2.0 - 1.0, 1.0 - a.y / uView.y * 2.0, 0.0, 1.0); }',
  ].join('\n');
  const DRAPE_FS = [
    'precision highp float;',
    'uniform vec2 uView;',
    'uniform float uMir, uSeed, uLit, uPx, uT, uWaves;',
    'varying vec4 v; varying vec2 w;',
    'const float TAU = 6.28318531;',
    'float hash(vec2 p) { p = fract(p * vec2(123.34, 456.21)); p += dot(p, p + 45.32); return fract(p.x * p.y); }',
    'float vnoise(vec2 p) { vec2 i = floor(p), f = fract(p); f = f * f * (3.0 - 2.0 * f);',
    '  return mix(mix(hash(i), hash(i + vec2(1.0, 0.0)), f.x), mix(hash(i + vec2(0.0, 1.0)), hash(i + vec2(1.0, 1.0)), f.x), f.y); }',
    'void main() {',
    '  float x = v.x, y = v.y, g = max(v.w, 0.4), yn = clamp(y / uView.y, 0.0, 1.0), s = v.z / uWaves;',
    // beyond the leading edge: the shadow the cloth leaves on the stage
    '  float past = x - w.x;',
    '  float shade = 0.5 * pow(1.0 - clamp(past / 26.0, 0.0, 1.0), 2.0) * uLit;',
    // the pleats turn at the carriers; they wander a little down the fall and breathe in the air
    '  float g3 = TAU * (yn * 0.7 + s * 2.1 + uSeed), g4 = uT * 0.9 + yn * 2.6 + s * 4.0 + uSeed * 9.0;',
    '  float ph = v.z + 0.05 * sin(g3) + 0.025 * sin(g4);',
    '  float sn = sin(TAU * ph), cs = cos(TAU * ph), q = 0.5 - 0.5 * sn, p6 = pow(q, 0.6);',
    // a pleat too narrow for the pixels shows as the even shade of its folds
    '  float aa = smoothstep(0.9, 2.8, g * uPx);',
    '  float prof = mix(0.5, 1.0 - q * p6, aa);', // round in front, pinched at the back
    // the cloth between two carriers keeps its length: the closer they are, the deeper it folds
    '  float A = (sqrt(max(w.y * w.y - g * g, 0.0)) + 1.5) * (0.85 + 0.25 * yn);',
    '  float dz = A * 1.6 * p6 * 0.5 * cs * TAU * 0.5 / g * aa;',
    '  float side = uMir > 0.5 ? -1.0 : 1.0;',
    '  vec3 n = normalize(vec3(-dz * side, 0.0, 1.0));',
    // gathered tight, the front of each fold is a round tube and its back has closed to a dark slit
    '  float f = fract(v.z), u = clamp((fract(v.z * 2.0) - 0.5) * 2.0, -1.0, 1.0);',
    '  float tight = smoothstep(0.62, 0.3, g / w.y) * aa;',
    '  vec3 nt = f < 0.5 ? vec3(u * 0.93 * side, 0.0, sqrt(1.0 - 0.865 * u * u)) : normalize(vec3(-u * 0.9 * side, 0.0, 0.5));',
    '  n = normalize(mix(n, nt, tight));',
    '  prof = mix(prof, f < 0.5 ? 1.0 - 0.4 * u * u : 0.14 + 0.1 * (1.0 - u * u), tight);',
    // at the leading edge the cloth rolls away toward the gap
    '  n = normalize(mix(n, vec3(side, 0.0, 0.32), smoothstep(7.0, 0.5, -past)));',
    '  float sx = uMir > 0.5 ? uView.x - x : x;', // where on the screen
    // a spot from the front, a little to the left and above, in a soft pool in the middle
    '  vec3 Lk = normalize(vec3(-0.45, -0.25, 1.0));',
    '  float dk = max(dot(n, Lk), 0.0);',
    '  vec2 pc = (vec2(sx, y) - uView * vec2(0.5, 0.44)) / vec2(uView.x * 0.6, uView.y * 0.36);',
    '  float pool = 1.0 - smoothstep(0.3, 1.1, length(pc));',
    // footlights: from below, warm, brightest at the hem
    '  vec3 Lf = normalize(vec3(0.2, 0.8, 1.0));',
    '  float df = max(dot(n, Lf), 0.0);',
    '  float foot = 0.06 + 0.94 * pow(yn, 2.4);',
    // up in the flies it is dark
    '  float flies = 0.25 + 0.75 * smoothstep(0.0, 0.3, yn);',
    '  float ao = 0.12 + 0.88 * smoothstep(0.02, 0.92, prof);',
    '  float sheen = pow(1.0 - n.z, 1.5);',
    '  float pile = 0.88 + 0.24 * vnoise(vec2(v.z * 13.0 + uSeed * 31.0, y * 0.03));', // streaks of the pile, along the fall of the cloth, and moving with it
    '  float key = pool * (0.1 + 0.95 * dk * dk), fill = foot * (0.08 + 1.25 * df * df);',
    '  vec3 col = vec3(0.62, 0.03, 0.042) * ao * pile * flies * (key + fill * vec3(1.0, 0.8, 0.7) + 0.03);',
    '  col += vec3(0.95, 0.3, 0.26) * sheen * ao * flies * (0.45 * key * dk + 0.6 * fill * df * vec3(1.0, 0.85, 0.6));',
    // a soft shoulder for the brightest light, as film has
    '  col = vec3(1.0) - exp(-col * 1.7);',
    // the hem has a seam a little above the floor
    '  float hb = uView.y - y;',
    '  col *= mix(0.5, 1.0, smoothstep(0.6, 2.4, abs(hb - 17.0))) * mix(0.55, 1.0, smoothstep(0.0, 4.0, hb));',
    '  col *= mix(0.45, 1.0, smoothstep(0.0, 1.6, -past));',
    '  col *= uLit;',
    '  col += (hash(gl_FragCoord.xy) - 0.5) / 255.0;',
    '  float cov = 1.0 - smoothstep(-0.6, 0.6, past);', // the cloth, with a soft pixel at its edge
    '  gl_FragColor = vec4(col * cov, cov) + vec4(0.0, 0.0, 0.0, shade * (1.0 - cov));',
    '}',
  ].join('\n');
  let dg = null, drCv = null;
  function initDrapeGL() {
    if (!bg || window.__nitiNoGL) return null;
    const st = $('stage');
    if (!st) return null;
    drCv = document.createElement('canvas');
    drCv.id = 'drape'; drCv.setAttribute('aria-hidden', 'true');
    st.after(drCv);
    let gl = null;
    try { gl = drCv.getContext('webgl', { alpha: true, premultipliedAlpha: true, antialias: true, depth: false, stencil: false, powerPreference: 'low-power' }); } catch (e) { gl = null; }
    if (!gl) { drCv.remove(); drCv = null; return null; }
    const mk = (type, src) => { const s = gl.createShader(type); gl.shaderSource(s, src); gl.compileShader(s); return gl.getShaderParameter(s, gl.COMPILE_STATUS) ? s : (console.warn(gl.getShaderInfoLog(s)), null); };
    const vs = mk(gl.VERTEX_SHADER, DRAPE_VS), fs = mk(gl.FRAGMENT_SHADER, DRAPE_FS);
    const prog = vs && fs ? gl.createProgram() : null;
    if (prog) { gl.attachShader(prog, vs); gl.attachShader(prog, fs); gl.linkProgram(prog); }
    if (!prog || !gl.getProgramParameter(prog, gl.LINK_STATUS)) { drCv.remove(); drCv = null; return null; }
    gl.useProgram(prog);
    const buf = gl.createBuffer();
    gl.bindBuffer(gl.ARRAY_BUFFER, buf);
    const ap = gl.getAttribLocation(prog, 'a'), bp = gl.getAttribLocation(prog, 'b');
    gl.enableVertexAttribArray(ap); gl.vertexAttribPointer(ap, 4, gl.FLOAT, false, 24, 0);
    gl.enableVertexAttribArray(bp); gl.vertexAttribPointer(bp, 2, gl.FLOAT, false, 24, 16);
    gl.enable(gl.BLEND); gl.blendFunc(gl.ONE, gl.ONE_MINUS_SRC_ALPHA);
    const loc = {};
    for (const k of ['uView', 'uMir', 'uSeed', 'uLit', 'uPx', 'uT', 'uWaves']) loc[k] = gl.getUniformLocation(prog, k);
    drCv.addEventListener('webglcontextlost', (e) => {
      e.preventDefault(); dg = null; drape.on = false; drape.L = null;
      if (drCv) { drCv.remove(); drCv = null; }
      setTimeout(regainGL, 1500);
    });
    return { gl, prog, loc, buf, data: new Float32Array(0) };
  }
  // the two halves, each in its own frame (the left one's): the carriers on the track and, below each, its pleat line
  // as a hanging chain
  const drape = { L: null, R: null, last: -9, want: null, on: false };
  // a half for this screen. Its pleats are uneven, a broad one here and a run of narrow ones there; how much cloth a
  // pleat holds is the same everywhere, so the narrow ones fold deeper and the broadest hang almost flat
  function drapeDims() {
    const mid = cw / 2, ov = 5, wd = mid + ov + 6, gm = 3.6;
    return { cw, mid, ov, wd, gm, fab: (wd / 6.8) * 0.675 };
  }
  function makeHalf(seed) {
    const D = drapeDims(), N = DR_N;
    // where on the cloth (in pleats) a point s of the closed half is: 0 just past the screen's edge, 1 the leading edge
    const at = (s) => s * 6.8 + 0.3 * Math.sin(PI2 * (s * 1.3 + seed)) + 0.14 * Math.sin(PI2 * (s * 3.1 + seed * 1.7));
    const sOf = (p) => { let lo = -3, hi = 1.01; for (let k = 0; k < 40; k++) { const m = (lo + hi) / 2; if (at(m) < p) lo = m; else hi = m; } return (lo + hi) / 2; };
    // a carrier at every half pleat, counted back from the leading edge until well past the screen's edge
    const top = at(1), ph = [], rest = [], top2 = Math.round(top * 2) / 2;
    for (let j = 0; ; j++) {
      const x = -6 + sOf(top - j * 0.5) * D.wd;
      ph.push(top2 - j * 0.5); rest.push(x);
      if (x < -70) break;
    }
    ph.reverse(); rest.reverse();
    const n = ph.length;
    const h = { D, n, ph: Float32Array.from(ph), rest: Float32Array.from(rest), g: new Float32Array(n), lo: new Float32Array(n),
      cx: new Float32Array(n), cv: new Float32Array(n), x: new Float32Array(n * N), v: new Float32Array(n * N) };
    for (let j = 0; j < n - 1; j++) {
      h.g[j] = rest[j + 1] - rest[j];
      // gathered tight, the front of a fold stays round and its back closes to a slit
      const front = ((ph[j] % 1) + 1) % 1 < 0.25;
      h.lo[j] = Math.min(h.g[j], D.gm * (front ? 1.45 : 0.55));
    }
    let pack = 0;
    for (let j = 0; j < n - 1; j++) pack += h.lo[j];
    h.end = -pack - 70;
    return h;
  }
  // at rest for where its leading carrier is: closed, each carrier where it hangs; drawn aside, the pack holds the rest
  function placeHalf(h, top) {
    const { n } = h, N = DR_N;
    let pk = top;
    for (let j = n - 1; j >= 0; j--) {
      const c = Math.min(h.rest[j], pk);
      h.cx[j] = c; h.cv[j] = 0;
      for (let i = 0; i < N; i++) { h.x[j * N + i] = c; h.v[j * N + i] = 0; }
      if (j) pk = c - h.lo[j - 1];
    }
    fanHalf(h);
  }
  // across a row the cloth between two pleat lines can neither be squeezed thinner than a fold of velvet nor drawn out
  // flatter than it is; toward the hem the pack spreads a little, as heavy cloth does
  function fanHalf(h) {
    const { n, D } = h, N = DR_N, X = h.x, V = h.v;
    for (let i = 1; i < N; i++) {
      const yn = i / (N - 1), fan = 0.22 * Math.pow(yn, 1.5);
      for (let j = n - 2; j >= 0; j--) {
        const a = j * N + i, b = a + N, g = h.g[j], lo = h.lo[j] + Math.min(g - h.lo[j], 14) * fan, hi = g * (1.12 + 0.1 * yn), d = X[b] - X[a];
        if (d < lo) { X[a] = X[b] - lo; if (V[a] > V[b]) V[a] = V[b]; }
        else if (d > hi) { X[a] = X[b] - hi; if (V[a] < V[b]) V[a] = V[b]; }
      }
    }
  }
  // what a pleat does to its two carriers: gathered tight it pushes them apart (> 0), drawn out flat it pulls them together
  function pleatPush(d, g, lo) {
    const c = 0.6 * g;
    if (d < c) { const u = (c - d) / Math.max(1, c - lo); return 2600 * u * u; }
    if (d > 0.97 * g) return -900 * (d - 0.97 * g);
    return 0;
  }
  // settle: how much the carriers are drawn back to their places, as the stagehands even the cloth out once it is in
  function stepHalf(h, top, dt, w2, settle) {
    const { n, D } = h, N = DR_N, X = h.x, V = h.v, lim = D.mid + D.ov, L = n - 1;
    const sub = Math.max(1, Math.ceil(dt / 0.004)), hs = dt / sub;
    for (let k = 0; k < sub; k++) {
      // the leading carrier goes where the line hauls it
      const nx = h.cx[L] + (top - h.cx[L]) / (sub - k);
      h.cv[L] = hs > 0 ? (nx - h.cx[L]) / hs : 0; h.cx[L] = nx;
      // the others roll on the track and slow by themselves; their pleats push and pull them
      for (let j = L - 1; j >= 0; j--) {
        let a = -6 * h.cv[j] - pleatPush(h.cx[j + 1] - h.cx[j], h.g[j], h.lo[j]);
        if (j) a += pleatPush(h.cx[j] - h.cx[j - 1], h.g[j - 1], h.lo[j - 1]);
        if (settle > 0) {
          a += settle * 70 * (h.cx[j + 1] - h.cx[j] - h.g[j]);
          if (j) a -= settle * 70 * (h.cx[j] - h.cx[j - 1] - h.g[j - 1]);
        }
        h.cv[j] += a * hs;
      }
      for (let j = L - 1; j >= 0; j--) {
        h.cx[j] += h.cv[j] * hs;
        const d = h.cx[j + 1] - h.cx[j], g = h.g[j];
        if (d < h.lo[j]) { h.cx[j] = h.cx[j + 1] - h.lo[j]; if (h.cv[j] > h.cv[j + 1]) h.cv[j] = h.cv[j + 1]; }
        else if (d > g * 1.1) { h.cx[j] = h.cx[j + 1] - g * 1.1; if (h.cv[j] < h.cv[j + 1]) h.cv[j] = h.cv[j + 1]; }
      }
      // below its carrier each pleat line hangs as a chain: each bit pulled toward its neighbours by the weight it
      // carries, the air damps it; the halves meet in the middle and cannot pass each other
      for (let j = 0; j < n; j++) {
        const o = j * N;
        X[o] = h.cx[j]; V[o] = h.cv[j];
        for (let i = 1; i < N; i++) {
          const p = o + i, up = N - i, dn = N - i - 1;
          const a = w2 * (N - 1) * (up * (X[p - 1] - X[p]) - (dn ? dn * (X[p] - X[p + 1]) : 0)) - 2.4 * V[p] + 26 * (V[p - 1] - V[p] + (dn ? V[p + 1] - V[p] : 0));
          V[p] += a * hs;
        }
        for (let i = 1; i < N; i++) {
          const p = o + i;
          X[p] += V[p] * hs;
          if (X[p] > lim) { X[p] = lim; if (V[p] > 0) V[p] *= -0.15; }
        }
      }
      fanHalf(h);
    }
  }
  // e: 0 closed, 1 open. Returns false once the curtain has left the stage
  function stepDrape(e, t) {
    const dt = clamp(t - drape.last, 0, 0.05), D = drapeDims();
    // the line is hauled hand over hand: the cloth goes in a few long pulls, not at one even speed
    const haul = (k) => k - 0.2 * Math.sin(PI2 * 3 * k) / (PI2 * 3);
    const at = (h, k) => D.mid + D.ov + (h.end - (D.mid + D.ov)) * haul(clamp(k, 0, 1));
    const k = e * e * (3 - 2 * e);
    if (!drape.L || t - drape.last > 0.15 || drape.L.D.cw !== cw) {
      drape.L = makeHalf(0.11); drape.R = makeHalf(0.37); drape.pe = null;
      placeHalf(drape.L, at(drape.L, k)); placeHalf(drape.R, at(drape.R, k - 0.012));
    }
    drape.last = t;
    // closed or closing in, the cloth is evened out; drawn aside, it stays as it gathered
    const pe = drape.pe == null ? e : drape.pe;
    drape.pe = e;
    const settle = e <= 0.001 ? 1 : e < pe - 1e-6 ? 1 - clamp(e / 0.25, 0, 1) : 0;
    stepHalf(drape.L, at(drape.L, k), dt, 15, settle);
    // the other half is a little heavier and a moment late: the two never move as one
    stepHalf(drape.R, at(drape.R, k - 0.012), dt, 13, settle);
    for (const h of [drape.L, drape.R]) for (let p = 0; p < h.x.length; p++) if (h.x[p] > -30) return true;
    return false;
  }
  // the cloth of a half as triangles: a band for each pleat, one more for the cloth past the outermost carrier, and the
  // shadow past the leading edge
  function drapeMesh(h) {
    const { n, D } = h, N = DR_N, X = h.x, lead = (n - 1) * N, per = (n + 1) * (N - 1) * 6 * 6;
    if (dg.data.length < per) dg.data = new Float32Array(per);
    const d = dg.data, fab = D.fab, ph = h.ph, g0 = D.wd / 13.6, out0 = ph[0] - 30 / g0;
    let o = 0;
    // one corner of band k on row r, on its outer side or its leading side
    const corner = (k, r, right) => {
      const lx = X[lead + r];
      let x, p, g;
      if (k < 0) { x = right ? X[r] : X[r] - 60; p = right ? ph[0] : out0; g = g0; }
      else if (k < n - 1) { const xa = X[k * N + r], xb = X[(k + 1) * N + r]; x = right ? xb : xa; p = ph[k + right]; g = xb - xa; }
      else { x = right ? lx + 26 : lx; p = ph[k]; g = g0; }
      d[o++] = x; d[o++] = -4 + (r / (N - 1)) * (ch + 8); d[o++] = p; d[o++] = g; d[o++] = lx; d[o++] = fab;
    };
    for (let k = -1; k < n; k++) {
      for (let i = 0; i < N - 1; i++) {
        corner(k, i, 0); corner(k, i, 1); corner(k, i + 1, 0);
        corner(k, i + 1, 0); corner(k, i, 1); corner(k, i + 1, 1);
      }
    }
    return o / 6;
  }
  function drawDrapeGL(lit) {
    const g = dg.gl, L = dg.loc, q = window.__nitiBackQ ? Math.min(2, dpr) : bg && bg.soft ? 0.75 : Math.min(2, dpr);
    const bw = Math.max(1, Math.round(cw * q)), bh = Math.max(1, Math.round(ch * q));
    if (drCv.width !== bw || drCv.height !== bh) { drCv.width = bw; drCv.height = bh; }
    g.viewport(0, 0, bw, bh);
    g.clearColor(0, 0, 0, 0); g.clear(g.COLOR_BUFFER_BIT);
    g.uniform2f(L.uView, cw, ch); g.uniform1f(L.uPx, bw / cw); g.uniform1f(L.uT, reduced ? 0 : clock);
    g.uniform1f(L.uLit, lit);
    [drape.L, drape.R].forEach((h, side) => {
      const cnt = drapeMesh(h);
      g.bindBuffer(g.ARRAY_BUFFER, dg.buf);
      g.bufferData(g.ARRAY_BUFFER, dg.data.subarray(0, cnt * 6), g.DYNAMIC_DRAW);
      g.uniform1f(L.uMir, side); g.uniform1f(L.uSeed, side ? 0.37 : 0.11); g.uniform1f(L.uWaves, h.ph[h.n - 1]);
      g.drawArrays(g.TRIANGLES, 0, cnt);
    });
  }
  // without the GPU: the same cloth on the stage's canvas, each pleat a band shaded from its back fold to its front
  function drawDrape2D(lit) {
    const N = DR_N, yAt = (i) => -4 + (i / (N - 1)) * (ch + 8);
    ctx.save(); ctx.setTransform(dpr, 0, 0, dpr, 0, 0); ctx.globalAlpha = 1; ctx.globalCompositeOperation = 'source-over';
    const red = (l) => 'rgb(' + Math.round(clamp(196 * l, 0, 255)) + ',' + Math.round(clamp(18 * l, 0, 255)) + ',' + Math.round(clamp(16 * l, 0, 255)) + ')';
    [drape.L, drape.R].forEach((h, side) => {
      const X = h.x, n = h.n, sx = (x) => (side ? cw - x : x), lead = (n - 1) * N;
      // the shadow past the leading edge
      const mi = (N * 0.6) | 0, le = X[lead + mi];
      const sh = ctx.createLinearGradient(sx(le), 0, sx(le + 26), 0);
      sh.addColorStop(0, 'rgba(0,0,0,' + (0.5 * lit).toFixed(3) + ')'); sh.addColorStop(1, 'rgba(0,0,0,0)');
      ctx.fillStyle = sh; ctx.beginPath();
      for (let i = 0; i < N; i++) ctx.lineTo(sx(X[lead + i]), yAt(i));
      for (let i = N - 1; i >= 0; i--) ctx.lineTo(sx(X[lead + i] + 26), yAt(i));
      ctx.fill();
      for (let k = -1; k < n - 1; k++) {
        ctx.beginPath();
        for (let i = 0; i < N; i++) { const x = k < 0 ? X[i] - 60 : X[k * N + i]; ctx.lineTo(sx(x), yAt(i)); }
        for (let i = N - 1; i >= 0; i--) ctx.lineTo(sx(X[(k + 1) * N + i]), yAt(i));
        ctx.closePath();
        const x0 = k < 0 ? X[mi] - 60 : X[k * N + mi], x1 = X[(k + 1) * N + mi];
        const tight = k < 0 ? 0 : clamp(1 - (x1 - x0) / h.g[k], 0, 1);
        const hi = (0.62 + 0.2 * tight) * lit, lo = (0.2 - 0.12 * tight) * lit, front = (k & 1) === 0;
        const gr = ctx.createLinearGradient(sx(x0), 0, sx(x1), 0);
        gr.addColorStop(0, red(front ? lo : hi)); gr.addColorStop(0.5, red(front ? hi * 0.95 : hi * 0.75)); gr.addColorStop(1, red(front ? hi : lo));
        ctx.fillStyle = gr; ctx.fill();
      }
      // dark up in the flies, warm footlight at the hem, and the dark line of the leading edge
      ctx.beginPath();
      for (let i = 0; i < N; i++) ctx.lineTo(sx(X[i] - 60), yAt(i));
      for (let i = N - 1; i >= 0; i--) ctx.lineTo(sx(X[lead + i]), yAt(i));
      ctx.closePath();
      const v = ctx.createLinearGradient(0, 0, 0, ch);
      v.addColorStop(0, 'rgba(0,0,0,0.66)'); v.addColorStop(0.35, 'rgba(0,0,0,0.2)'); v.addColorStop(0.8, 'rgba(0,0,0,0)'); v.addColorStop(1, 'rgba(40,6,4,0)');
      ctx.fillStyle = v; ctx.fill();
      ctx.strokeStyle = 'rgba(0,0,0,0.55)'; ctx.lineWidth = 1.2; ctx.beginPath();
      for (let i = 0; i < N; i++) ctx.lineTo(sx(X[lead + i]), yAt(i));
      ctx.stroke();
    });
    ctx.restore();
  }
  // what the curtain is asked for this frame (0 closed, 1 open), and how lit it is; nobody asking: it opens and leaves
  function wantDrape(e, lit) { drape.want = e; drape.lit = lit == null ? 1 : lit; }
  function drawCurtain(t) {
    const want = drape.want, lit = drape.lit == null ? 1 : drape.lit;
    drape.want = null;
    if (want == null && !drape.on) return;
    drape.on = stepDrape(want == null ? 1 : want, t) || want != null;
    if (!drape.on) { drape.L = null; if (drCv) drCv.style.display = 'none'; return; }
    if (dg) { drCv.style.display = 'block'; drawDrapeGL(lit); }
    else drawDrape2D(lit);
  }

  dg = initDrapeGL();
  // a lost GPU comes back on fresh canvases: when asked for again after the loss and whenever the page is shown,
  // a few times at most, and only where it was there to begin with
  const glHad = !!bg, drHad = !!dg;
  let glTries = 0, drTries = 0;
  function regainGL() {
    if (document.hidden || window.__nitiNoGL) return;
    if (glHad && !bg && glTries < 4) {
      glTries++;
      const n = document.createElement('canvas');
      n.id = 'back'; n.setAttribute('aria-hidden', 'true');
      const g = initBackGL(n);
      if (!g || g.failed || g.gl.isContextLost()) { setTimeout(regainGL, 4000 * glTries); return; }
      n.addEventListener('webglcontextlost', lostBack);
      backCv.replaceWith(n); backCv = n; backCtx = null; bg = g;
    }
    if (drHad && bg && !dg && !drape.on && drTries < 4) { drTries++; dg = initDrapeGL(); }
  }
  document.addEventListener('visibilitychange', regainGL);

  // the very first open: a velvet curtain, lit from below, parts on the stage
  let drapeT = -1, drapeClose = false;
  function drawDrape(t) {
    if (drapeT < 0) return;
    // played again after the finale: the curtain opens while time runs back
    if (drapeClose && state !== 'won') { drapeClose = false; drapeT = t - 0.55; }
    // the first time, the lights come up on the closed curtain before it parts
    const hold = drapeClose ? 0 : 0.75, dur = drapeClose ? 2.4 : 2.6;
    const u = clamp((t - drapeT - hold) / dur, 0, 1);
    const lit = drapeClose ? 1 : clamp((t - drapeT) / 0.5, 0, 1);
    if (u >= 1 && !drapeClose) { drapeT = -1; return; }
    wantDrape(drapeClose ? 1 - u : u, lit * lit * (3 - 2 * lit));
  }
  // a new level: the lights come up
  function lightsUp(dur) { upT = clock; upDur = reduced || window.__nitiNoIntro ? 0 : dur; }
  // above the batten is the dark of the flies, where the name of the scene hangs: nothing of the play shows up there.
  // What rises past the batten (a balloon let go, the puppeteer's sleeve, the stage stepping up for the result) goes on
  // behind the dark. The band stops a little above the batten, so what rides on it stays whole
  function drawFlies() {
    if (window.__nitiOverview) return;
    const y = Math.round((baseOy + (BAR - 6) * sc) * dpr);
    if (y <= 0) return;
    ctx.save(); ctx.setTransform(1, 0, 0, 1, 0, 0); ctx.globalAlpha = 1; ctx.globalCompositeOperation = 'source-over';
    ctx.fillStyle = COL.void; ctx.fillRect(0, 0, cv.width, y);
    ctx.restore();
  }
  // the foot of the screen belongs to the words (the stage direction, the result): what falls below the stage fades out
  // before it gets there. Only the play is wiped there, the curtain behind it goes on
  function eraseFoot() {
    if (window.__nitiOverview) return;
    const y0 = (baseOy + H * sc) * dpr, f = 18 * dpr;
    if (y0 >= cv.height) return;
    ctx.save(); ctx.setTransform(1, 0, 0, 1, 0, 0); ctx.globalAlpha = 1; ctx.globalCompositeOperation = 'destination-out';
    const g = ctx.createLinearGradient(0, y0 - 2 * dpr, 0, y0 + f);
    g.addColorStop(0, 'rgba(0,0,0,0)'); g.addColorStop(1, 'rgba(0,0,0,1)');
    ctx.fillStyle = g; ctx.fillRect(0, y0 - 2 * dpr, cv.width, f + 2 * dpr);
    ctx.fillStyle = COL.void; ctx.fillRect(0, y0 + f, cv.width, cv.height - y0 - f);
    ctx.restore();
  }
  function drawLightsUp(t) {
    if (upDur <= 0) return;
    const u = clamp((t - upT) / upDur, 0, 1);
    if (u >= 1) { upDur = 0; return; }
    ctx.setTransform(1, 0, 0, 1, 0, 0);
    ctx.fillStyle = 'rgba(0,0,0,' + (1 - u * u * (3 - 2 * u)).toFixed(3) + ')'; ctx.fillRect(0, 0, cw * dpr, ch * dpr);
  }

  function render(t) {
    applyCam();
    if (state === 'rewind' && rewind && rewind.frames[rewind.k].pls) {
      // the world is replaced after the rewind, so its ledges can simply be set back frame by frame
      const f = rewind.frames[rewind.k].pls;
      world.platforms.forEach((q, i) => { q.x1 = f[i * 7]; q.y1 = f[i * 7 + 1]; q.x2 = f[i * 7 + 2]; q.y2 = f[i * 7 + 3]; q.off = !!f[i * 7 + 4]; q.pressed = !!f[i * 7 + 5]; q.openT = -9; });
      world.t = rewind.frames[rewind.k].t;
    }
    if (state === 'rewind' && rewind && rewind.frames[rewind.k].cx) { const f = rewind.frames[rewind.k].cx; world.rigs.forEach((r, k) => { if (r.t === 'car') r.x = f[k]; }); world.moveRigs(rewind.frames[rewind.k].t); }
    // a little curtain goes back with its ring
    if (state === 'rewind' && rewind && rewind.frames[rewind.k].cg) { const f = rewind.frames[rewind.k].cg; world.curtains.forEach((c, k) => world.placeCurtain(c, f[k], true)); }
    // the water goes back with the valves
    if (state === 'rewind' && rewind && rewind.frames[rewind.k].hd && world.pools.length) { const f = rewind.frames[rewind.k].hd; world.handles.forEach((h, k) => { if (h.pool != null && world.pools[h.pool]) world.pools[h.pool].y = world.pools[h.pool].y0 - f[k]; }); }
    drawBackdrop(t);
    ctx.setTransform(dpr * sc, 0, 0, dpr * sc, dpr * ox, dpr * oy);
    const wl = -ox / sc, wr = (cw - ox) / sc;
    for (const pl of world.platforms) if (pl.pad && pl.hitT > (pl.seenHit || -9)) { pl.seenHit = pl.hitT; pl.uiHit = t; }
    drawBar(wl, wr, state === 'rewind');
    if (state === 'rewind' && rewind && !reduced) drawPullHand(rewind.u, (Math.max(0, wl) + Math.min(LW(), wr)) / 2);
    if (world.movers.length) drawMoverTracks();
    drawDoor(t);
    drawPlatforms(t);
    drawRigs(state === 'rewind' && rewind ? rewind.frames[rewind.k].t : world.t);
    if (state === 'rewind') {
      drawRewindScene(t);
      if (world.pools.length) drawWater(t);
      if (world.wings) drawWings();
    } else {
      drawGhost(t);
      drawSparks(t);
      drawHooks(t);
      drawBlades();
      drawPlanks();
      if (world.fans.length) drawFans(t, null);
      drawChains();
      drawStrings(t);
      drawSnipsFront(world.t);
      drawHandsFront(world.t);
      if (world.harps.length) drawHarps(t, null);
      if (world.handles.length) drawHandles(null);
      if (world.cannons.length) drawCannons(t, null);
      if (world.curtains.length) drawTravellers();
      if (world.hoops.length) drawHoops(world.t, false, null, false);
      if (world.pins.length) drawPins(null);
      drawWeights();
      for (const p of world.puppets) drawPuppet(p, t);
      if (world.pools.length) drawWater(t);
      if (world.hoops.length) drawHoops(world.t, true, null, false);
      if (world.palms.length) drawPalms(null);
      if (world.wings) drawWings();
      if (state === 'cameo' && cameo && cameo.hand == null) { const q = cameoPose(cameo); drawReach(q.x, q.y, q.curl, cameo.t); }
      drawMotes(t);
      drawTutorial(t);
      drawLesson(t);
    }
    eraseFoot();
    if (state !== 'rewind' && level.dark) drawDark(t);
    drawFx();
    drawTrails();
    drawFlies();
    drawLightsUp(t);
    drawDrape(t);
    drawAct();
    drawCurtain(t);
  }

  // ---------- darkness: only a moving spotlight lights the stage; the door, glints of the strings and of the sparks stay ----------
  let darkCv = null, wonAt = -1;
  function lightsOf(t) {
    // the world knows its lights (the same ones decide which hooks are awake)
    if (world.lights) return world.lights();
    const out = [];
    for (const L of [].concat(level.dark)) {
      if (L.follow != null) {
        const p = world.puppets[L.follow];
        if (!p || p.mode === 'gone') continue;
        out.push({ x: (p.x[I.LS] + p.x[I.RS] + p.x[I.LP] + p.x[I.RP]) / 4, y: (p.y[I.LS] + p.y[I.RS] + p.y[I.LP] + p.y[I.RP]) / 4, r: L.r || 110 });
      } else if (L.path) {
        const u = 0.5 - 0.5 * Math.cos(2 * Math.PI * (world.t / (L.T || 4) + (L.ph || 0)));
        const a = L.path[0], b = L.path[1];
        out.push({ x: a[0] + (b[0] - a[0]) * u, y: a[1] + (b[1] - a[1]) * u, r: L.r || 95 });
      }
    }
    return out;
  }
  function drawDark(t) {
    // the lights go down after a short look at the stage, and come up again when she is through
    let fade = clamp((world.t - 0.7) / 0.9, 0, 1);
    if (state === 'won') { if (wonAt < 0) wonAt = t; fade *= 1 - clamp((t - wonAt) / 0.6, 0, 1); } else wonAt = -1;
    if (fade <= 0) { drawNight(t, 0); return; }
    const W = Math.round(cw * dpr), H = Math.round(ch * dpr);
    if (!darkCv) darkCv = document.createElement('canvas');
    if (darkCv.width !== W || darkCv.height !== H) { darkCv.width = W; darkCv.height = H; }
    const d = darkCv.getContext('2d');
    d.setTransform(1, 0, 0, 1, 0, 0); d.globalCompositeOperation = 'source-over'; d.clearRect(0, 0, W, H);
    d.fillStyle = 'rgba(0,0,0,' + (0.97 * fade).toFixed(3) + ')'; d.fillRect(0, 0, W, H);
    d.globalCompositeOperation = 'destination-out';
    for (const L of lightsOf(t)) {
      const sx = (L.x * sc + ox) * dpr, sy = (L.y * sc + oy) * dpr, r = L.r * sc * dpr;
      // a clean edge in two steps, as the pools of the spot have: the light, a ring of half light, the dark
      const e = 1 / Math.max(r, 1), g = d.createRadialGradient(sx, sy, 0, sx, sy, r);
      g.addColorStop(0, 'rgba(0,0,0,1)'); g.addColorStop(0.71 - e, 'rgba(0,0,0,1)'); g.addColorStop(0.71 + e, 'rgba(0,0,0,0.6)');
      g.addColorStop(0.78 - e, 'rgba(0,0,0,0.6)'); g.addColorStop(0.78 + e, 'rgba(0,0,0,0)'); g.addColorStop(1, 'rgba(0,0,0,0)');
      d.fillStyle = g; d.beginPath(); d.arc(sx, sy, r, 0, PI2); d.fill();
    }
    d.globalCompositeOperation = 'source-over';
    ctx.save(); ctx.setTransform(1, 0, 0, 1, 0, 0); ctx.drawImage(darkCv, 0, 0); ctx.restore();
    drawNight(t, fade);
    // what still shows in the dark
    ctx.globalAlpha = 0.3 * fade + (1 - fade);
    ctx.lineCap = 'round';
    for (const s of world.strings) {
      if (!s.alive || s.hand) continue;
      const pts = s.kind === 'pulley' ? ropeOver([world.ex(s.A), world.ey(s.A)], [world.ex(s.B), world.ey(s.B)], s.K, s.span > 1 ? s.K2 : null, s.wrap) : world.stringPath(s, 16);
      if (s.hT != null && !s.cable) { strokeHardening(pts, world.grey(s), 1.2, 1.2, 0); continue; }
      if (s.elastic) { strokeRubber(pts, world.stretch(s), s.len, 1.2); continue; }
      ctx.strokeStyle = s.cable ? COL.cable : COL.thread; ctx.lineWidth = 1.2; poly(pts);
    }
    ctx.globalAlpha = 0.45 * fade + (1 - fade);
    drawSparks(t);
    ctx.globalAlpha = 1;
    // a lit plate shines in the dark
    if (world.hasPlates) for (const pl of world.platforms) if (pl.plate && plateOn(pl, world.t) > 0) drawPane(pl, world.t, 1);
    if (world.hoops.some((h) => h.done)) { drawHoops(world.t, false, null, true); drawHoops(world.t, true, null, true); }
    // where light is the rule the puppets carry no light of their own (it would wake every hook they pass), so they
    // show in the dark as faintly as the threads do
    if (world.lightRule) for (const p of world.puppets) if (p.mode !== 'gone' && p.alpha > 0) drawBody(p.x, p.y, p.s, 0.42 * fade * clamp(p.alpha, 0, 1), false, p.fragile, pupMotion(p, p.x, p.y, t));
    drawDoor(t);
  }

  // ---------- light as a rule: lamps over the stage, and hooks that catch only in the light ----------
  // the look of a sleeping and a waking hook is still being chosen: window.__nightStyle 'A' | 'B' | 'C'
  const nightStyle = () => (typeof window !== 'undefined' && window.__nightStyle) || 'A';
  const wakeT = new Map(), WAKE_T = 0.45;
  let wakeW = null;
  // a lamp hangs from the bar above the pool it lights: a dark can with a lens; lit, a warm cone runs down to the pool,
  // and a thin gold arc round the lens shows how much of the light is left
  function lamp(L, on, rem, fade) {
    const x = L.at[0], y = L.at[1], fy = BAR + 14;
    if (on > 0) {
      const g = ctx.createLinearGradient(0, fy, 0, y);
      g.addColorStop(0, 'rgba(' + WARM + ',' + (0.16 * on * fade).toFixed(3) + ')'); g.addColorStop(1, 'rgba(' + WARM + ',0)');
      const r = (L.r || 100) * 0.55;
      ctx.fillStyle = g; ctx.beginPath(); ctx.moveTo(x - 5, fy); ctx.lineTo(x + 5, fy); ctx.lineTo(x + r, y); ctx.lineTo(x - r, y); ctx.closePath(); ctx.fill();
    }
    ctx.fillStyle = COL.thing;
    ctx.fillRect(x - 1, BAR, 2, 5);
    ctx.beginPath(); ctx.moveTo(x - 5, BAR + 4); ctx.lineTo(x + 5, BAR + 4); ctx.lineTo(x + 7, fy); ctx.lineTo(x - 7, fy); ctx.closePath(); ctx.fill();
    ctx.fillStyle = on > 0 ? 'rgba(' + WARM + ',' + (0.55 + 0.45 * on).toFixed(3) + ')' : GREY[1];
    ctx.beginPath(); ctx.ellipse(x, fy, 6, 2.2, 0, 0, PI2); ctx.fill();
    if (on <= 0) { ctx.strokeStyle = COL.cable; ctx.lineWidth = 1; ctx.stroke(); }
    if (on > 0 && rem != null && rem < 1) {
      ctx.strokeStyle = COL.gold; ctx.lineWidth = 1.3; ctx.lineCap = 'round';
      ctx.beginPath(); ctx.arc(x, BAR + 9, 11, -Math.PI / 2, -Math.PI / 2 + PI2 * clamp(rem, 0, 1)); ctx.stroke();
    }
  }
  function drawNight(t, fade) {
    const defs = world.lightDefs || [];
    if (!defs.length && !world.lightRule) return;
    ctx.save();
    // a spotlight on a carriage: a warm cone from its lens down to its pool
    for (const L of world.lights ? world.lights() : []) {
      if (L.kind !== 'beam') continue;
      const fy = L.fy + 13, r = L.r * 0.55, g = ctx.createLinearGradient(0, fy, 0, L.y);
      g.addColorStop(0, 'rgba(' + WARM + ',' + (0.16 * fade).toFixed(3) + ')'); g.addColorStop(1, 'rgba(' + WARM + ',0)');
      ctx.fillStyle = g; ctx.beginPath(); ctx.moveTo(L.fx - 5, fy); ctx.lineTo(L.fx + 5, fy); ctx.lineTo(L.x + r, L.y); ctx.lineTo(L.x - r, L.y); ctx.closePath(); ctx.fill();
      ctx.fillStyle = COL.thing;
      ctx.beginPath(); ctx.moveTo(L.fx - 5, L.fy + 4); ctx.lineTo(L.fx + 5, L.fy + 4); ctx.lineTo(L.fx + 7, fy); ctx.lineTo(L.fx - 7, fy); ctx.closePath(); ctx.fill();
      ctx.fillStyle = 'rgba(' + WARM + ',1)'; ctx.beginPath(); ctx.ellipse(L.fx, fy, 6, 2.2, 0, 0, PI2); ctx.fill();
    }
    for (const L of defs) {
      if (!L.at) continue;
      let on = 1, rem = null;
      if (L.plate != null) {
        const pl = world.platforms[L.plate];
        on = 0;
        if (pl && pl.pressed) {
          if (L.dur) { const left = L.dur - (world.t - pl.pressT); on = clamp(left / 0.25, 0, 1); rem = left / L.dur; } else on = 1;
        }
      }
      ctx.globalAlpha = on > 0 ? 1 : 0.8 * fade + (1 - fade);
      lamp(L, on, rem, fade);
    }
    ctx.globalAlpha = 1;
    if (world.lightRule) {
      const S = nightStyle();
      if (wakeW !== world) { wakeT.clear(); wakeW = world; }
      ctx.lineCap = 'round';
      for (const hk of world.hooks) {
        if (hk.state !== 'ready') { wakeT.delete(hk.id); continue; }
        const awake = world.lit(hk.x, hk.y), top = hk.len > 1 ? hk.y - 4.5 : null;
        let w = wakeT.get(hk.id);
        if (!w) wakeT.set(hk.id, (w = { awake, at: -9 }));
        if (awake && !w.awake) w.at = t;
        w.awake = awake;
        if (!awake) {
          // asleep: A a grey ring on a dim thread; B a broken red ring; C nothing but the thread, faint
          if (top != null) { ctx.globalAlpha = S === 'C' ? 0.3 : 0.45; ctx.strokeStyle = COL.thread; ctx.lineWidth = 1.2; line(hk.ax, hk.ay, hk.x, top); }
          ctx.globalAlpha = 1;
          if (S === 'A') {
            if (hk.len <= 1) { ctx.fillStyle = COL.thing; ctx.beginPath(); ctx.arc(hk.x, hk.y, 2.4, 0, PI2); ctx.fill(); }
            ctx.strokeStyle = COL.cable; ctx.lineWidth = 1.5; ctx.beginPath(); ctx.arc(hk.x, hk.y, 4.5, 0, PI2); ctx.stroke();
          } else if (S === 'B') {
            ctx.globalAlpha = 0.7; ctx.strokeStyle = COL.thread; ctx.lineWidth = 1.5; ctx.setLineDash([2.2, 2.5]);
            ctx.beginPath(); ctx.arc(hk.x, hk.y, 4.5, 0, PI2); ctx.stroke(); ctx.setLineDash([]); ctx.globalAlpha = 1;
          }
          continue;
        }
        // awake: the hook itself is drawn with the others; here only the sign that it woke
        const u = reduced ? 1 : (t - w.at) / WAKE_T;
        if (S === 'A') {
          ctx.strokeStyle = 'rgba(' + GOLD + ',0.55)'; ctx.lineWidth = 1; ctx.beginPath(); ctx.arc(hk.x, hk.y, 8, 0, PI2); ctx.stroke();
        } else if (S === 'B') {
          ctx.strokeStyle = 'rgba(255,255,255,0.9)'; ctx.lineWidth = 1.3; ctx.beginPath(); ctx.arc(hk.x, hk.y, 4.5, Math.PI * 1.1, Math.PI * 1.45); ctx.stroke();
        }
        if (u < 1 && S !== 'B') {
          const e = 1 - (1 - u) * (1 - u);
          ctx.strokeStyle = 'rgba(' + GOLD + ',' + (0.9 * (1 - u)).toFixed(3) + ')'; ctx.lineWidth = 1.4;
          ctx.beginPath(); ctx.arc(hk.x, hk.y, 4.5 + 13 * e, 0, PI2); ctx.stroke();
        } else if (u < 1) {
          ctx.strokeStyle = 'rgba(255,255,255,' + (0.8 * (1 - u)).toFixed(3) + ')'; ctx.lineWidth = 1.2;
          ctx.beginPath(); ctx.arc(hk.x, hk.y, 4.5 + 6 * u, 0, PI2); ctx.stroke();
        }
      }
    }
    ctx.restore();
  }

  // ---------- menu ----------
  const ROMAN = ['I', 'II', 'III', 'IV', 'V', 'VI', 'VII', 'VIII', 'IX', 'X'];
  // ten chapters of twelve: each brings something new and has its own character
  const PER_CHAPTER = 12;
  const CHAPTERS = [
    { name: 'Threads', diary: 'One fell through the door. An accident.', nu: 'the cut; one swipe across two threads; order; the pendulum; the slide; a marionette on four threads', feat: 'every level has a stage of its own: a switchback of slides, a wall with a narrow window; by the end two and three puppets, flying towards each other' },
    { name: 'Hooks', diary: 'They fall on their own. I’ll hang hooks — let them hang again.', nu: 'a hook on a thread that catches a free puppet; the peg; a hook under a shelf; the trapeze — a bar on threads with a loop beneath; the porcelain puppet, who breaks in a long fall', feat: 'a hook brakes the flight and chooses the path; changes from hook to hook, a leap from pendulum to trapeze; a hook lowers the porcelain puppet gently; the first stages wider than the screen' },
    { name: 'Trampolines', diary: 'I’ll make the floor soft. Let them bounce back to me.', nu: 'the trampoline; the golden string — pull it back and let go, and it throws the puppet across itself; a grey ledge on golden springs; the hoop — fly through it and it opens what it is linked to', feat: 'the deeper you pull, the farther the string throws: toss a puppet to a hook, onto a trampoline or onto another string; a throw on a tether; two puppets crossing in the air; a soft throw for the porcelain one; three strings in a row over the abyss' },
    { name: 'Together', diary: 'I’ll tie them together — let them drag each other down.', nu: 'the battering sandbag; linked pairs; the double pendulum; the seesaw; buttons and gates; a floor that appears; two buttons at once; a grey cable with a lock; the open hand — whoever flies into it is caught and held', feat: 'puppets and sandbags help each other: a sandbag sets a puppet swinging and opens the way, the seesaw launches, one puppet holds a wall open for another' },
    { name: 'Elastic and Balloons', diary: 'Elastic will bring any of them back.', nu: 'the elastic: a lift on an elastic, the slingshot, the rubber hook, an elastic between two puppets; the balloon pulls upward, rolls along a sloping ceiling, presses a button from below and bursts on a needle; the fan blows where it faces; the wings — off one side of the stage and back in from the other', feat: 'for the first time a puppet can fly higher than where she started, or drift down slowly under a balloon parachute; a wind switched on by a button; a hatch in the ceiling' },
    { name: 'The Control Bar', diary: 'I’ll work them myself.', nu: 'carriages, wheels, moving platforms and doors, the lift, a button that starts a machine; the jolt — the control bar is yanked up and the puppet flies; the carriage in your hand — lead it by the white ring, with a puppet or a hook', feat: 'the stage moves by itself: aim at a moving target and catch the rhythm; leaps from wheel to wheel and from wheel to string; a round dance of three puppets on one wheel' },
    { name: 'Pulleys and Water', diary: 'I’ll hang them on counterweights. I’ll pour in water. What is heavy sinks and does not let go.', nu: 'a rope over a wheel, the counterweight sandbag, two puppets on one rope, two ropes at once; the rigging — a ledge on ropes you pull yourself by the white ring; the winch — turn the handle and it winds the thread; water and the tap — each quarter turn raises or lowers the water by one mark; a sandbag with a hole, lighter as the sand runs out; the folding screen, which stops whatever flies into it until its ring folds it aside', feat: 'solutions by weight: the heavier side does the lifting, and in water the puppet floats while the sandbag sinks; a door under water won’t open, and a puppet swims to a ledge at the waterline by herself; wind over water; the pulley paired with a rubber hook, a linked pair, a parachute and a window that closes' },
    { name: 'Scissors', diary: 'No hand can break a grey cable.', nu: 'scissors on a button; a pendulum with a blade; grey cables, cut only by a machine; the greying thread — grey creeps down from the bar and the thread turns to cable; skittles — each one that falls knocks over the next', feat: 'levels as machines: a sandbag, a friend or a balloon closes the scissors at the right moment; scissors together with a hook, an elastic and a linked pair; a race against the grey — be quick before the thread turns to cable' },
    { name: 'Darkness', diary: 'I’ll put out the light. No one finds a door in the dark.', nu: 'a stage in darkness; a hook in the dark sleeps and catches no one, and only light wakes it: a lamp that a button lights for a moment, a lantern on a thread or in her hand, a wandering beam, a spotlight on a carriage you lead', feat: 'light becomes a tool: take it from a hook that must sleep, bring it to the one that must wake; the rest you read from memory and from the glint of the threads' },
    { name: 'The Last Thread', diary: 'I’ll come myself.', nu: 'the puppeteer’s hand works the control bar and swings the puppets; a second hand with a hook; a hand that sleeps until a button wakes it; the puppeteer’s own thread, which lets everyone go at once', feat: 'everything together, to the dance of the hand: hooks, seesaws, buttons and walls, a sandbag from the hand, the control bar in the dark; the last level — the puppeteer’s own thread' },
  ];
  function phraseOf(lv) {
    if (!lv.notes) return '';
    const nm = (n) => n[0] + (n[1] === '#' ? '♯' : '');
    return lv.solution.map((a) => a[1].map((id) => lv.notes[typeof id === 'string' ? id : String(id)]).filter(Boolean).map(nm).join('+')).filter(Boolean).join(' → ');
  }
  // ---------- the legend: every kind of thing on the stage, drawn the way the stage draws it ----------
  const LEGEND = [
    ['Thread', 'cut it', (c) => { c.line(42, 0, 42, 44, COL.thread, 1.6); c.pup(42, 44); }],
    ['Elastic', 'pulls back', (c) => { c.spring(42, 0, 42, 44, 1.4); c.pup(42, 44); }],
    ['Cable', 'can’t be cut', (c) => { c.line(42, 0, 42, 44, COL.cable, 2.2); c.pup(42, 44); }],
    ['Greying', 'be quick', (c) => { c.line(42, 0, 42, 22, COL.cable, 2.2); c.line(42, 22, 42, 44, COL.thread, 1.6); c.dot(42, 22, 2.4, COL.joint); c.pup(42, 44); }],
    ['String', 'pluck it', (c) => { c.dot(12, 40, 2.6, COL.thing); c.dot(72, 40, 2.6, COL.thing); c.line(12, 40, 42, 62, COL.gold, 1.7); c.line(42, 62, 72, 40, COL.gold, 1.7); for (const y of [50, 58, 66]) c.line(38, y, 46, y, COL.thing, 1.6); c.ring(42, 62, 9, 'rgba(242,238,236,0.5)', 1.1); c.line(42, 30, 42, 18, 'rgba(242,238,236,0.45)', 1.1); c.line(38, 22, 42, 16, 'rgba(242,238,236,0.45)', 1.1); c.line(46, 22, 42, 16, 'rgba(242,238,236,0.45)', 1.1); }],
    ['Hook', 'catches', (c) => { c.line(42, 0, 42, 36, COL.thread, 1.6); c.ring(42, 41, 5, COL.thread, 1.6); }],
    ['Hook asleep', 'wakes in light', (c) => {
      // in the dark: a grey ring on a dim thread; in the light: the red ring with a gold halo
      c.line(24, 0, 24, 40, 'rgba(236,47,38,0.45)', 1.3); c.ring(24, 45, 5, COL.cable, 1.6);
      c.poly([[54, 0], [66, 0], [80, 62], [40, 62]], 'rgba(255,233,196,0.13)');
      c.line(60, 0, 60, 40, COL.thread, 1.6); c.ring(60, 45, 5, COL.thread, 1.6); c.ring(60, 45, 9, 'rgba(227,176,75,0.6)', 1);
    }],
    ['Lamp', 'a button lights it', (c) => {
      c.line(8, 4, 76, 4, COL.bar, 3);
      c.poly([[36, 7], [48, 7], [51, 18], [33, 18]], COL.thing);
      c.poly([[38, 19], [46, 19], [70, 74], [14, 74]], 'rgba(255,233,196,0.16)');
      c.dot(42, 19, 4.2, 'rgba(255,233,196,0.96)');
    }],
    ['Lantern', 'carry it or drop it', (c) => {
      c.line(42, 0, 42, 30, COL.thread, 1.4);
      c.poly([[34, 31], [50, 31], [55, 57], [29, 57]], COL.thing);
      c.poly([[37, 36], [47, 36], [50, 53], [34, 53]], 'rgba(255,233,196,0.96)');
      c.line(26, 58, 58, 58, COL.thing, 2.4);
    }],
    ['Carriage', 'lead it', (c) => { c.line(8, 14, 76, 14, COL.bar, 3); for (const x of [16, 68]) c.dot(x, 14, 2.4, COL.thing); c.poly([[29, 10], [55, 10], [55, 18], [29, 18]], COL.thing); c.line(42, 18, 42, 33, COL.cable, 2); c.ring(42, 40, 6.5, COL.ink, 1.8); c.line(34, 18, 34, 58, COL.thread, 1.4); c.line(50, 18, 50, 58, COL.thread, 1.4); c.line(54, 40, 66, 40, 'rgba(242,238,236,0.45)', 1.1); c.line(62, 36, 66, 40, 'rgba(242,238,236,0.45)', 1.1); c.line(62, 44, 66, 40, 'rgba(242,238,236,0.45)', 1.1); }],
    ['Winch', 'crank it', (c) => {
      // the thread it winds hangs from the bar; the rope runs along the bar and down onto the coil on the drum
      c.line(20, 8, 20, 64, COL.thread, 1.4); c.line(20, 8, 44.5, 8, COL.cable, 2);
      for (const [x, y] of [[37.6, 29.6], [37.6, 58.4], [66.4, 58.4]]) c.dot(x, y, 2, COL.thing);
      c.dot(52, 44, 13, COL.thing); c.ring(52, 44, 7.5, COL.cable, 3); c.line(44.5, 8, 44.5, 44, COL.cable, 2);
      c.line(52, 44, 66.4, 29.6, COL.light, 4.6); c.dot(52, 44, 3.8, COL.light);
      c.dot(66.4, 29.6, 6.5, COL.void); c.ring(66.4, 29.6, 6.5, COL.ink, 1.8);
    }],
    ['Ring', 'pull down', (c) => { c.line(14, 6, 60, 6, COL.cable, 2); c.line(60, 6, 60, 46, COL.cable, 2); c.ring(60, 53, 7, COL.ink, 2); c.line(20, 6, 20, 58, COL.thread, 1.4); c.line(10, 58, 34, 58, COL.thing, 6); }],
    ['Slide', 'downhill', (c) => {
      // a ramp that curves out at the bottom, and the way she goes along it
      c.curve(10, 22, 44, 62, 74, 52, COL.thing, 9);
      c.curve(16, 12, 44, 48, 66, 40, 'rgba(242,238,236,0.45)', 1.1);
      c.line(66, 40, 60, 37.5, 'rgba(242,238,236,0.45)', 1.1); c.line(66, 40, 61.5, 44, 'rgba(242,238,236,0.45)', 1.1);
    }],
    ['Gate', 'on a button', (c) => { c.line(42, 10, 42, 74, COL.thing, 9); c.line(42, 20, 42, 66, COL.light, 1.6); c.dot(42, 10, 3, COL.joint); }],
    ['Floor-to-be', 'on a button', (c) => { c.dash(10, 60, 74, 60, COL.cable, 1.6); c.door(42, 58, 0.3); }],
    ['Button', 'weigh down', (c) => { c.line(10, 56, 74, 56, COL.thing, 9); c.line(24, 51.2, 60, 51.2, COL.bar, 7); c.line(26, 49, 58, 49, COL.light, 5); }],
    ['Trampoline', 'bounces up', (c) => { c.line(14, 56, 14, 44, COL.thing, 6); c.line(70, 56, 70, 44, COL.thing, 6); c.curve(14, 44, 42, 54, 70, 44, COL.light, 3); }],
    ['Porcelain', 'fragile', (c) => {
      // a porcelain puppet: fine cracks in the glaze; on the ledge below, the chips of one that fell
      c.line(42, 0, 42, 22, COL.thread, 1.6); c.pup(42, 22);
      c.line(39, 36, 41.4, 38.6, COL.light, 0.8); c.line(41.4, 38.6, 40.6, 40.6, COL.light, 0.8); c.line(40.6, 40.6, 43.4, 43, COL.light, 0.8);
      c.line(40.2, 23.6, 41.4, 26, COL.light, 0.8); c.line(41.4, 26, 42.4, 27.4, COL.light, 0.8);
      c.line(10, 76, 74, 76, COL.thing, 6);
      for (const [x, y, r] of [[20, 71.5, 0.4], [27, 72, 2.2], [56, 71.6, 1.2], [63, 72, 2.8], [33, 72.2, 4.1]]) {
        const a = 2.4, k = Math.cos(r), n = Math.sin(r);
        c.poly([[x + a * k, y + a * n], [x - a * 0.5 * k - a * 0.6 * n, y - a * 0.5 * n + a * 0.6 * k], [x - a * 0.7 * k + a * 0.6 * n, y - a * 0.7 * n - a * 0.6 * k]], r > 2 ? COL.limb : COL.ink);
      }
    }],
    ['Trapeze', 'loop grabs', (c) => { c.line(28, 0, 28, 40, COL.thread, 1.4); c.line(56, 0, 56, 40, COL.thread, 1.4); c.line(24, 40, 60, 40, COL.thing, 6); c.line(42, 43, 42, 50, COL.thread, 1.4); c.ring(42, 54, 4.5, COL.thread, 1.5); }],
    ['Balance', 'tips over', (c) => { c.line(42, 0, 30, 28, COL.thread, 1.3); c.line(42, 0, 54, 28, COL.thread, 1.3); c.line(10, 28, 74, 28, COL.thing, 5); c.line(12, 28, 12, 50, COL.thread, 1.3); c.dot(12, 58, 8, COL.thing); c.line(72, 28, 72, 40, COL.thread, 1.3); c.pup(72, 40); }],
    ['Wind', 'blows ahead', (c) => {
      // a fan on its rod, and streaks of wind coming from it
      c.line(18, 0, 18, 33, COL.bar, 3);
      c.fan(18, 38, 1, 0);
      for (const [x, y] of [[42, 30], [56, 40], [46, 46], [64, 32], [70, 48]]) c.line(x, y, x + 10, y, 'rgba(242,238,236,0.45)', 1.1);
    }],
    ['Water &amp; tap', 'they float', (c) => {
      // a tank: a puppet afloat in it, the pipe of the valve over its wall and the stream from it
      c.line(56, 45, 56, 58, COL.ink, 9); c.dot(56, 39, 4, COL.ink);
      c.poly([[22, 46], [78, 46], [78, 72], [22, 72]], 'rgba(26,31,38,0.72)');
      c.line(28, 50.5, 72, 50.5, 'rgba(222,233,242,0.13)', 1);
      c.line(22, 46, 78, 46, 'rgba(222,233,242,0.92)', 1.2);
      for (const y of [58, 66]) { c.line(23, y, 27, y, COL.thing, 1.2); c.line(73, y, 77, y, COL.thing, 1.2); }
      c.line(11, 0, 11, 28, COL.bar, 4); c.line(11, 28, 32, 28, COL.bar, 4); c.line(32, 28, 32, 33, COL.bar, 4);
      c.line(32, 35, 32, 46, 'rgba(222,233,242,0.75)', 1.2);
      c.ring(11, 15, 7.5, COL.thing, 3.2); c.line(3.5, 15, 18.5, 15, COL.thing, 2.2); c.line(11, 7.5, 11, 22.5, COL.thing, 2.2); c.dot(11, 15, 2.4, COL.light);
      c.dot(16.3, 20.3, 3.6, COL.void); c.ring(16.3, 20.3, 3.6, COL.ink, 1.4);
      c.line(19, 34, 19, 75, COL.thing, 4); c.line(81, 34, 81, 75, COL.thing, 4); c.line(19, 75, 81, 75, COL.thing, 4);
    }],
    ['Hoop', 'fly through it', (c) => {
      c.use(() => hoopRing(48, 42, 24, 0, 1, false, 0, 0, 0));
      c.line(8, 47, 74, 38, 'rgba(242,238,236,0.45)', 1.1); c.line(74, 38, 67.6, 35.6, 'rgba(242,238,236,0.45)', 1.1); c.line(74, 38, 68.6, 42.2, 'rgba(242,238,236,0.45)', 1.1);
      c.use(() => hoopRing(48, 42, 24, 0, 1, true, 0, 0, 0));
    }],
    ['Wings', 'off one side, on the other', (c) => {
      c.use(() => { wingCloth(16, -1, 2, 82, -2, (y) => 16 + 0.8 * Math.sin(y * 0.1)); wingCloth(68, 1, 2, 82, 86, (y) => 68 - 0.8 * Math.sin(y * 0.1 + 1)); });
      c.line(42, 32, 6, 32, 'rgba(242,238,236,0.45)', 1.1); c.line(6, 32, 11.5, 28.5, 'rgba(242,238,236,0.45)', 1.1); c.line(6, 32, 11.5, 35.5, 'rgba(242,238,236,0.45)', 1.1);
      c.line(80, 52, 44, 52, 'rgba(242,238,236,0.45)', 1.1); c.line(44, 52, 49.5, 48.5, 'rgba(242,238,236,0.45)', 1.1); c.line(44, 52, 49.5, 55.5, 'rgba(242,238,236,0.45)', 1.1);
    }],
    ['Open hand', 'catches her', (c) => {
      c.line(30, 0, 30, 34, COL.thread, 1.4);
      c.use(() => palmMark(30, 40, 30, 32, 1.2));
      c.dot(30, 40, 3, COL.ink);
      c.dash(72, 70, 38, 44, 'rgba(242,238,236,0.45)', 1.1); c.dot(74, 72, 3, COL.ink);
    }],
    ['Sandbag', 'gets lighter', (c) => {
      c.line(34, 0, 34, 22, COL.cable, 2);
      c.use(() => { sandbag(34, 34, 12, 0); sandInside(34, 34, 12, 0, 0.45, true, 0); });
      for (let y = 48; y < 69; y += 4) c.dot(34, y, 0.7, COL.light);
      c.line(10, 72, 74, 72, COL.thing, 6);
    }],
    ['Screen', 'ring folds it', (c) => {
      c.use(() => travellerCloth([24, 33, 41, 47, 52, 56], [0, 0, 0, 0, 0, 0], 14, 70, 6, 56, 0));
      c.line(72, 0, 72, 14, COL.bar, 3); c.line(60, 14, 72, 14, COL.cable, 2); c.dot(72, 14, 4.5, COL.light); c.dot(72, 14, 1.5, COL.faint);
      c.line(72, 19, 72, 38, COL.cable, 2); c.dot(72, 45, 6.5, COL.void); c.ring(72, 45, 6.5, COL.ink, 1.8);
      c.line(18, 40, 8, 40, 'rgba(242,238,236,0.45)', 1.1); c.line(18, 40, 13, 36.5, 'rgba(242,238,236,0.45)', 1.1); c.line(18, 40, 13, 43.5, 'rgba(242,238,236,0.45)', 1.1);
    }],
    ['Skittle', 'knock it over', (c) => {
      c.line(8, 72, 76, 72, COL.thing, 7);
      c.use(() => { pinShape(26, 63.5, 26, 37.5, 5, 0); pinShape(52, 63.5, 73, 51.5, 5, 0); });
    }],
    ['Door', 'the way out', (c) => { c.door(42, 66, 1); c.line(16, 68, 68, 68, COL.thing, 7); }],
  ];
  // the legend's puppet hangs by both hands from one point, at four tenths of her size
  const LEG_POSE = [[0, 5.2], [-2.4, 14], [2.4, 14], [-2, 21.2], [2, 21.2], [-5, 7], [-6, 0], [5, 7], [6, 0], [-2.6, 29.6], [-3, 38], [2.6, 29.6], [3, 38]];
  const LX = new Float64Array(13), LY = new Float64Array(13);
  function drawLegendTile(cv, draw) {
    const d = Math.min(2, window.devicePixelRatio || 1), S = 84;
    cv.width = S * d; cv.height = S * d;
    const g = cv.getContext('2d');
    g.setTransform(d, 0, 0, d, 0, 0); g.fillStyle = COL.void; g.fillRect(0, 0, S, S); g.lineCap = 'round'; g.lineJoin = 'round';
    const api = {
      line(x1, y1, x2, y2, col, w) { g.strokeStyle = col; g.lineWidth = w; g.beginPath(); g.moveTo(x1, y1); g.lineTo(x2, y2); g.stroke(); },
      spring(x1, y1, x2, y2, w) {
        const q = springPts([[x1, y1], [x2, y2]], Math.hypot(x2 - x1, y2 - y1) * 0.8, 1.25);
        g.strokeStyle = COL.thread; g.lineWidth = w; g.lineCap = 'round'; g.lineJoin = 'round';
        g.beginPath(); g.moveTo(q[0][0], q[0][1]); for (const r of q) g.lineTo(r[0], r[1]); g.stroke();
      },
      dash(x1, y1, x2, y2, col, w) { g.save(); g.setLineDash([4, 4]); api.line(x1, y1, x2, y2, col, w); g.restore(); },
      curve(x1, y1, cx, cy, x2, y2, col, w) { g.strokeStyle = col; g.lineWidth = w; g.beginPath(); g.moveTo(x1, y1); g.quadraticCurveTo(cx, cy, x2, y2); g.stroke(); },
      dot(x, y, r, col) { g.fillStyle = col; g.beginPath(); g.arc(x, y, r, 0, PI2); g.fill(); },
      poly(pts, col) { g.fillStyle = col; g.beginPath(); pts.forEach((q, k) => (k ? g.lineTo(q[0], q[1]) : g.moveTo(q[0], q[1]))); g.closePath(); g.fill(); },
      ring(x, y, r, col, w) { g.strokeStyle = col; g.lineWidth = w; g.beginPath(); g.arc(x, y, r, 0, PI2); g.stroke(); },
      fan(x, y, ux, uy) { fanShape(g, x, y, ux, uy, true, 0.5); },
      // draw with the stage's own painters on this tile (in plain light: the spots of the stage do not fall on it)
      use(fn) {
        const keep = ctx, sp = spots.splice(0);
        ctx = g;
        try { fn(); } finally { ctx = keep; spots.push(...sp); }
      },
      // a small puppet hanging by both hands from (x, y)
      pup(x, y) {
        LEG_POSE.forEach((q, i) => { LX[i] = x + q[0]; LY[i] = y + q[1]; });
        const keep = ctx;
        ctx = g;
        try { drawBody(LX, LY, 0.4, 1, false, false); } finally { ctx = keep; }
      },
      door(x, y, a) {
        const w = 22, h = 34, x0 = x - w / 2, top = y - h, r = w / 2;
        g.save(); g.globalAlpha = a;
        const p = () => { g.beginPath(); g.moveTo(x0, y); g.lineTo(x0, top + r); g.arc(x, top + r, r, Math.PI, 0); g.lineTo(x0 + w, y); g.closePath(); };
        const lg = g.createLinearGradient(0, top, 0, y); lg.addColorStop(0, 'rgba(255,255,255,0)'); lg.addColorStop(1, 'rgba(255,255,255,0.3)');
        g.fillStyle = lg; p(); g.fill(); g.strokeStyle = COL.ink; g.lineWidth = 1.4; p(); g.stroke(); g.restore();
      },
    };
    draw(api);
  }
  function buildLegend() {
    const box = $('legend-grid');
    if (!box || box.childElementCount) return;
    for (const [name, what, draw] of LEGEND) {
      const f = document.createElement('figure'), cv = document.createElement('canvas'), cap = document.createElement('figcaption');
      cv.setAttribute('aria-hidden', 'true');
      cap.innerHTML = name + '<br><span style="color:var(--dim)">' + what + '</span>';
      f.appendChild(cv); f.appendChild(cap); box.appendChild(f);
      drawLegendTile(cv, draw);
    }
  }
  function buildMenu() {
    buildLegend();
    const box = $('chapters');
    box.innerHTML = '';
    CHAPTERS.forEach((chp, ci) => {
      const sec = document.createElement('section');
      sec.className = 'chapter';
      const mine = LEVELS.filter((lv) => lv.ch === ci + 1), made = mine.length, done = mine.filter((lv) => best[lv.id] != null).length;
      // an act opens the way the curtain names it: its number in words, its name, a line from the diary, how far you are
      const head = document.createElement('header');
      head.className = 'act-head';
      const sm = document.createElement('small'), h = document.createElement('h3'), cnt = document.createElement('span');
      sm.textContent = 'Act ' + ACT_WORDS[ci];
      h.textContent = chp.name;
      cnt.className = 'count';
      cnt.textContent = made ? (done ? done + ' of ' + made + ' done' : made + ' ' + plural(made, 'level', 'levels')) : 'to come';
      head.appendChild(sm); head.appendChild(h);
      if (chp.diary) {
        const pg = document.createElement('p');
        pg.className = 'chapter-diary';
        pg.textContent = chp.diary;
        head.appendChild(pg);
      }
      head.appendChild(cnt);
      sec.appendChild(head);
      const about = document.createElement('div');
      about.className = 'chapter-about';
      about.innerHTML = '<span><b>New:</b> ' + chp.nu + '</span><span><b>Highlights:</b> ' + chp.feat + '</span>';
      sec.appendChild(about);
      LEVELS.forEach((lv, li) => {
        if (lv.ch !== ci + 1) return;
        const b = document.createElement('button');
        b.type = 'button';
        b.className = 'lvl' + (li === idx ? ' current' : '');
        const got = best[lv.id];
        b.innerHTML =
          '<span class="n">' + String(li + 1).padStart(2, '0') + '</span>' +
          '<span class="t">' + lv.name + '</span>' +
          '<span class="stars" aria-label="' + (got == null ? 'not yet played' : 'sparks ' + got + ' of ' + lv.sparks.length) + '">' + starsHTML(got || 0, lv.sparks.length) + '</span>' +
          '<span class="note">' + lv.note + '</span>' +
          '<span class="win">Window: ' + lv.win + ' · melody: ' + phraseOf(lv) + '</span>';
        b.addEventListener('click', () => { closeMenu(); load(li); });
        sec.appendChild(b);
      });
      box.appendChild(sec);
    });
    $('btn-sound').textContent = muted ? 'Sound: off' : 'Sound: on';
    $('btn-ghost').textContent = ghostOn ? 'Last-try ghost: on' : 'Last-try ghost: off';
    applyNotes();
  }
  // the director's notes: what each act brings, and for each scene its idea, its window and its tune
  let notesOn = store.get('notes', false);
  function applyNotes() {
    $('menu').classList.toggle('notes', notesOn);
    const b = $('btn-notes');
    b.textContent = notesOn ? 'Hide notes' : 'Show notes';
    b.setAttribute('aria-pressed', String(notesOn));
  }
  $('btn-notes').addEventListener('click', () => { notesOn = !notesOn; store.set('notes', notesOn); applyNotes(); });

  // ---------- the world of the freed: a field at dawn outside the theatre ----------
  // the red of the strings is the sun now, and it rises with every puppet freed. They live in rows going back to the
  // horizon, the far ones smaller and greyer; in a row each keeps its own room, so nobody stands in anybody. The field
  // grows with the freed: wider than the view, it drifts slowly past (or follows a finger), the far rows slower
  const fcv = $('freed'), fctx = fcv.getContext('2d');
  const P0 = C.poses;
  const SIT = P0.STAND.map((q) => [q[0], q[1]]);
  SIT[I.LK] = [-17, 15]; SIT[I.LF] = [-6, 21]; SIT[I.RK] = [17, 15]; SIT[I.RF] = [6, 21];
  SIT[I.LE] = [-14, 4]; SIT[I.LH] = [-17, 14]; SIT[I.RE] = [14, 4]; SIT[I.RH] = [17, 14];
  let seen = store.get('seen', {});
  let citizens = [], byRow = [], rowB = [], rowFit = [], fw = 0, fh = 0, fRaf = 0, fLast = 0, fClock = 0, sunUp = 0;
  // the panorama: how wide the field is, where the view stands on it, and its slow drift
  let fieldW = 0, pan = 0, panDir = 1, panHold = 0, panDrag = null;
  const RND = () => Math.random();
  // the rows, far to near: the size of a puppet, how far below the horizon it stands, how bright it is, how fast it passes
  const ROWS = [
    { k: 0.3, y: 15, b: 0.42, f: 0.4 }, { k: 0.38, y: 35, b: 0.6, f: 0.6 },
    { k: 0.48, y: 62, b: 0.8, f: 0.8 }, { k: 0.6, y: 97, b: 1, f: 1 },
  ];
  const NEAR = ROWS.length - 1, DOOR_X = 26, HORIZON_Y = 66, PITCH = 52, SPREAD = 12.6;
  const halfW = (c) => (c.state === 'sit' ? 21 : c.state === 'dance' ? 18 : 15) * ROWS[c.row].k;
  const panMax = () => Math.max(0, fieldW - fw);
  function freedList() {
    const out = [];
    LEVELS.forEach((lv, li) => {
      if (best[lv.id] == null) return;
      lv.puppets.forEach((d, pi) => out.push({ li, pi, fresh: !seen[lv.id], fragile: !!d.fragile }));
    });
    return out;
  }
  function totalPuppets() { return LEVELS.reduce((n, lv) => n + lv.puppets.length, 0); }
  function pickState(c) {
    const r = RND();
    c.state = r < 0.38 ? 'walk' : r < 0.6 ? 'idle' : r < 0.78 ? 'sit' : r < 0.9 ? 'wave' : 'dance';
    c.timer = 2.5 + RND() * 4.5;
    if (c.state === 'walk') c.dir = RND() < 0.5 ? -1 : 1;
  }
  function buildWorld() {
    const rc = fcv.getBoundingClientRect();
    fw = Math.max(200, rc.width); fh = rc.height || 196;
    const d = Math.min(2, window.devicePixelRatio || 1);
    fcv.width = Math.round(fw * d); fcv.height = Math.round(fh * d);
    const list = freedList(), total = totalPuppets();
    sunUp = total ? list.length / total : 0;
    // the more are free, the wider their field, so that it never gets crowded
    fieldW = Math.max(fw, list.length * SPREAD);
    rowB = ROWS.map((q, r) => { const L = fw + (fieldW - fw) * q.f; return [r === NEAR ? DOOR_X + 20 + 16 * q.k : 8 + 16 * q.k, L - 8 - 16 * q.k]; });
    // how many fit in each row with room between them; the nearer rows fill first, to under half, then the emptiest one
    const cap = ROWS.map((q, r) => Math.max(1, Math.floor((rowB[r][1] - rowB[r][0]) / (PITCH * q.k))));
    const n = ROWS.map(() => 0);
    const seat = () => {
      for (let r = NEAR; r >= 0; r--) if (n[r] < Math.ceil(cap[r] * 0.45)) return r;
      let best = NEAR;
      for (let r = NEAR - 1; r >= 0; r--) if ((n[r] + 1) / cap[r] < (n[best] + 1) / cap[best]) best = r;
      return best;
    };
    const fresh = list.filter((c) => c.fresh), old = list.filter((c) => !c.fresh);
    citizens = [];
    // the newcomers come out of the door into the nearest row, one after another, and stay near it
    fresh.forEach((c, j) => { n[NEAR]++; citizens.push(Object.assign({}, c, { row: NEAR, x: DOOR_X, tx: 0, wait: 0.5 + j * 1.1, state: 'arrive', dir: 1, ph: 0, timer: 0 })); });
    for (const c of old) { const r = seat(); n[r]++; citizens.push(Object.assign({}, c, { row: r, ph: RND() * PI2, dir: RND() < 0.5 ? -1 : 1, state: 'idle', timer: RND() * 3, wait: 0 })); }
    byRow = ROWS.map(() => []);
    for (const c of citizens) byRow[c.row].push(c);
    rowFit = ROWS.map((q, r) => Math.min(1, (rowB[r][1] - rowB[r][0]) / Math.max(1, n[r] * PITCH * 0.75 * q.k)));
    // the others are spread over their row, a little unevenly
    // the newcomers get the room just past the door, the others spread over the rest of their row, a little unevenly
    const ROOM = 46, room = fresh.length * ROOM;
    byRow.forEach((row, r) => {
      const stay = row.filter((c) => c.state !== 'arrive'), b1 = rowB[r][1], b0 = Math.min(b1 - 20, rowB[r][0] + (r === NEAR ? room : 0)), step = (b1 - b0) / Math.max(1, stay.length);
      const slots = stay.map((c, i) => b0 + (i + 0.5) * step + (RND() - 0.5) * step * 0.45);
      for (let i = slots.length - 1; i > 0; i--) { const j = Math.floor(RND() * (i + 1)); const s = slots[i]; slots[i] = slots[j]; slots[j] = s; }
      stay.forEach((c, i) => { c.x = slots[i]; pickState(c); });
    });
    byRow[NEAR].filter((c) => c.state === 'arrive').forEach((c, j) => { c.tx = rowB[NEAR][0] + ROOM * (fresh.length - 1 - j) + ROOM / 2 - 12; });
    // with newcomers the view starts at the door and waits for them; otherwise anywhere on the field
    pan = fresh.length ? 0 : RND() * panMax(); panDir = 1; panHold = fresh.length ? 2.5 + fresh.length * 1.1 : 1.5; panDrag = null;
    $('freed-count').textContent = list.length + ' of ' + total;
    $('freed-note').textContent = !list.length
      ? 'No one here yet. Every puppet you set free will come out here, into the dawn.'
      : fresh.length ? (fresh.length === 1 ? 'A newcomer steps out of the door.' : 'Newcomers step out of the door: ' + fresh.length + '.') : 'Everyone you have set free lives here.';
  }
  function stepWorld(dt) {
    // the slow drift along the field, with a rest at each end; a finger on it takes over for a while
    if (!panDrag && panMax() > 0) {
      if (panHold > 0) panHold -= dt;
      else {
        pan += panDir * (reduced ? 0 : 7) * dt;
        if (pan >= panMax()) { pan = panMax(); panDir = -1; panHold = 3; }
        if (pan <= 0) { pan = 0; panDir = 1; panHold = 3; }
      }
    }
    for (const c of citizens) {
      if (c.wait > 0) { c.wait -= dt; continue; }
      const k = ROWS[c.row].k, sp = 27 * k;
      c.timer -= dt;
      if (c.state === 'arrive') {
        c.x += sp * 1.15 * dt; c.ph += ((sp * 1.15 * dt) / (21 * k)) * Math.PI;
        if (c.x >= c.tx) { c.state = 'wave'; c.timer = 2.2; }
      } else if (c.state === 'walk') {
        c.x += c.dir * sp * dt; c.ph += ((sp * dt) / (21 * k)) * Math.PI;
      }
      if (c.timer <= 0 && c.state !== 'arrive') pickState(c);
    }
    // in each row nobody walks into anybody: neighbours that come too close turn away from each other and ease apart
    byRow.forEach((row, r) => {
      const [b0, b1] = rowB[r], k = ROWS[r].k;
      row.sort((a, b) => a.x - b.x);
      let prev = null;
      for (const c of row) {
        if (c.wait > 0) continue;
        if (c.state !== 'arrive') {
          if (c.x < b0) { c.x = b0; if (c.state === 'walk') c.dir = 1; }
          if (c.x > b1) { c.x = b1; if (c.state === 'walk') c.dir = -1; }
        }
        if (prev) {
          const need = (halfW(prev) + halfW(c) + 9 * k) * rowFit[r], gap = c.x - prev.x;
          if (gap < need) {
            if (prev.state === 'walk' && prev.dir > 0) prev.dir = -1;
            if (c.state === 'walk' && c.dir < 0) c.dir = 1;
            const push = Math.min(need - gap, 30 * dt) / 2;
            if (prev.state !== 'arrive') prev.x -= push;
            if (c.state !== 'arrive') c.x += push;
          }
        }
        prev = c;
      }
    });
  }
  // a finger (or the mouse) moves the view along the field; up and down still scrolls the programme
  fcv.addEventListener('pointerdown', (e) => { if (panMax() > 0) panDrag = { id: e.pointerId, x: e.clientX, y: e.clientY, p: pan, on: false }; });
  fcv.addEventListener('pointermove', (e) => {
    const g = panDrag;
    if (!g || g.id !== e.pointerId) return;
    const dx = e.clientX - g.x, dy = e.clientY - g.y;
    if (!g.on && Math.abs(dx) > 6 && Math.abs(dx) > Math.abs(dy)) { g.on = true; try { fcv.setPointerCapture(e.pointerId); } catch (err) { /* ignore */ } }
    if (g.on) pan = clamp(g.p - dx, 0, panMax());
  });
  const panUp = (e) => { if (panDrag && panDrag.id === e.pointerId) { panDrag = null; panHold = 4; panDir = pan > panMax() / 2 ? -1 : 1; } };
  fcv.addEventListener('pointerup', panUp);
  fcv.addEventListener('pointercancel', panUp);
  const WX = new Float64Array(13), WY = new Float64Array(13);
  function drawCitizen(c, x, foot, k, t) {
    let pose = P0.STAND, cy = foot - 55 * k;
    if (c.state === 'walk' || c.state === 'arrive') {
      pose = C.walkPose(Math.sin(c.ph), c.dir, Math.cos(c.ph)); cy -= 1.2 * k * Math.abs(Math.cos(c.ph));
    } else if (c.state === 'sit') {
      pose = SIT; cy = foot - 26 * k;
    } else if (c.state === 'wave') {
      pose = P0.STAND.map((q) => [q[0], q[1]]);
      const w = reduced ? 0 : Math.sin(t * 7 + c.ph) * 5;
      pose[I.RE] = [15, -24]; pose[I.RH] = [17 + w, -41];
    } else if (c.state === 'dance') {
      const bb = reduced ? 0 : Math.abs(Math.sin(t * 5 + c.ph));
      pose = C.mixPose(P0.STAND, P0.JOY, bb); cy -= 7 * k * bb;
    } else if (!reduced) {
      cy += Math.sin(t * 1.6 + c.ph) * 0.5;
    }
    for (let i = 0; i < 13; i++) { WX[i] = x + pose[i][0] * k; WY[i] = cy + pose[i][1] * k; }
    drawBody(WX, WY, k, 1, false, c.fragile);
  }
  // the door of the theatre they all came out of, standing with the nearest row at the start of the field
  function drawTheatreDoor(x, foot) {
    const k = ROWS[NEAR].k / 0.62, dh = 46 * k, dwid = 24 * k, x0 = x - dwid / 2, r = dwid / 2;
    if (x0 + dwid < -4) return;
    const path = () => { ctx.beginPath(); ctx.moveTo(x0, foot); ctx.lineTo(x0, foot - dh + r); ctx.arc(x, foot - dh + r, r, Math.PI, 0); ctx.lineTo(x0 + dwid, foot); ctx.closePath(); };
    ctx.fillStyle = COL.void; path(); ctx.fill();
    const lg = ctx.createLinearGradient(0, foot - dh, 0, foot);
    lg.addColorStop(0, 'rgba(255,255,255,0)'); lg.addColorStop(1, 'rgba(255,255,255,0.26)');
    ctx.fillStyle = lg; path(); ctx.fill();
    ctx.strokeStyle = COL.ink; ctx.lineWidth = 1.3; path(); ctx.stroke();
  }
  function drawWorldScene(t) {
    const d = Math.min(2, window.devicePixelRatio || 1), hz = HORIZON_Y;
    const INK = COL.ink, LIMB = COL.limb, JOINT = COL.joint;
    ctx = fctx;
    try {
      ctx.setTransform(d, 0, 0, d, 0, 0);
      ctx.fillStyle = COL.void; ctx.fillRect(0, 0, fw, fh);
      // dawn: a few flat bands of dark warm light over the horizon, no haze
      for (const [h, col] of [[30, '#090302'], [18, '#110504'], [8, '#1b0706']]) { ctx.fillStyle = col; ctx.fillRect(0, hz - h, fw, h); }
      // the sun is the red of the strings, and it stands as high as the freed are many
      const R = 23, sx = fw * 0.7, sy = hz + R * 0.8 - sunUp * R * 1.7;
      ctx.save(); ctx.beginPath(); ctx.rect(0, 0, fw, hz); ctx.clip();
      ctx.fillStyle = COL.thread; ctx.beginPath(); ctx.arc(sx, sy, R, 0, PI2); ctx.fill();
      ctx.restore();
      ctx.strokeStyle = COL.bar; ctx.lineWidth = 1; line(0, hz + 0.5, fw, hz + 0.5);
      ctx.lineCap = 'round';
      ROWS.forEach((q, r) => {
        const off = pan * q.f;
        if (r === NEAR) drawTheatreDoor(DOOR_X - off, hz + q.y);
        // a far row is the same white and grey, only darker: a farther puppet in front of the sun is still solid
        const g = (v) => { const m = Math.round(v * q.b); return 'rgb(' + m + ',' + m + ',' + m + ')'; };
        COL.ink = g(255); COL.limb = g(130); COL.joint = g(189); pupK = q.b; pupLite = true;
        for (const c of byRow[r]) {
          const x = c.x - off;
          if (c.wait > 0 || x < -30 || x > fw + 30) continue;
          drawCitizen(c, x, hz + q.y, q.k, t);
        }
        COL.ink = INK; COL.limb = LIMB; COL.joint = JOINT; pupK = 1; pupLite = false;
      });
    } finally {
      COL.ink = INK; COL.limb = LIMB; COL.joint = JOINT; pupK = 1; pupLite = false;
      ctx = stageCtx;
    }
  }
  function worldFrame(now) {
    if ($('menu').hidden) { fRaf = 0; return; }
    const dt = Math.min(0.05, (now - (fLast || now)) / 1000); fLast = now; fClock += dt;
    stepWorld(dt);
    drawWorldScene(fClock);
    fRaf = requestAnimationFrame(worldFrame);
  }
  function openWorld() {
    buildWorld();
    fLast = 0;
    if (!fRaf) fRaf = requestAnimationFrame(worldFrame);
  }
  function closeWorld() {
    // once seen, newcomers stop glowing
    LEVELS.forEach((lv) => { if (best[lv.id] != null) seen[lv.id] = true; });
    store.set('seen', seen);
  }

  // a long name keeps to one line: its letters close up step by step, as a typesetter would, and only past that does
  // it get a little smaller
  function fitNames() {
    for (const e of document.querySelectorAll('.lvl .t')) {
      e.style.letterSpacing = ''; e.style.fontSize = '';
      if (e.scrollWidth <= e.clientWidth + 1) continue;
      let ls = 0.2;
      while (e.scrollWidth > e.clientWidth + 1 && ls > 0.05) { ls -= 0.025; e.style.letterSpacing = ls.toFixed(3) + 'em'; }
      for (let f = 13; e.scrollWidth > e.clientWidth + 1 && f >= 11; f--) e.style.fontSize = f + 'px';
    }
  }
  addEventListener('resize', () => { if (!$('menu').hidden) fitNames(); });
  function openMenu() {
    buildMenu();
    $('menu').hidden = false;
    fitNames();
    openWorld();
    $('btn-close').focus({ preventScroll: true });
  }
  function closeMenu() {
    $('menu').hidden = true;
    closeWorld();
    $('btn-menu').focus({ preventScroll: true });
  }
  $('btn-menu').addEventListener('click', () => { Sound.init(); openMenu(); });
  $('btn-close').addEventListener('click', closeMenu);
  function restart() {
    if (state === 'rewind') return;
    if (world.cuts > 0) {
      if (state === 'play') fail();
      startRewind();
    } else load(idx, { again: true });
  }
  $('btn-restart').addEventListener('click', () => { Sound.init(); restart(); });
  $('btn-again').addEventListener('click', () => { Sound.init(); startRewind(); });
  $('btn-hint').addEventListener('click', () => {
    Sound.init();
    const g = solutionGhost();
    $('btn-hint').hidden = true;
    if (!g) return;
    ghost = g;
    load(idx, { again: true });
  });
  $('btn-next').addEventListener('click', next);
  $('btn-sound').addEventListener('click', () => {
    muted = !muted; store.set('muted', muted); Sound.init(); Sound.setMuted(muted);
    $('btn-sound').textContent = muted ? 'Sound: off' : 'Sound: on';
  });
  $('btn-ghost').addEventListener('click', () => {
    ghostOn = !ghostOn; store.set('ghost', ghostOn);
    $('btn-ghost').textContent = ghostOn ? 'Last-try ghost: on' : 'Last-try ghost: off';
  });
  let resetArmed = 0;
  $('btn-reset').addEventListener('click', () => {
    const b = $('btn-reset');
    if (Date.now() - resetArmed < 3000) {
      best = {}; store.set('best', best); seen = {}; store.set('seen', seen); pages = {}; store.set('pages', pages); lessons = {}; store.set('lessons', lessons); resetArmed = 0;
      buildWorld();
      b.textContent = 'Progress reset';
      buildMenu(); fitNames();
      setTimeout(() => { b.textContent = 'Reset progress'; }, 1600);
    } else {
      resetArmed = Date.now();
      b.textContent = 'Tap again to reset';
      setTimeout(() => { if (resetArmed && Date.now() - resetArmed >= 3000) b.textContent = 'Reset progress'; }, 3100);
    }
  });

  // ---------- loop ----------
  let last = 0, houseCreak = 18;
  const menuEl = $('menu');
  function frame(now) {
    const dtReal = Math.min(0.05, Math.max(0, (now - last) / 1000));
    last = now;
    if (slowT > 0) {
      slowT -= dtReal;
      timeScale = slowT > 0.25 ? 0.4 : 0.4 + 0.6 * (1 - Math.max(0, slowT) / 0.25);
      if (slowT <= 0) timeScale = 1;
    }
    clock += dtReal;
    watchPace(dtReal);
    if (act && !document.hidden) stepAct(dtReal);
    if (state === 'act') {
      // the stage holds still behind the curtain
    } else if (state === 'rewind') {
      if (!document.hidden) stepRewind(dtReal);
    } else if (state === 'intro') {
      // the stage holds still while the camera shows the way
    } else if (state === 'cameo') {
      // and while the puppeteer looks in
      if (!document.hidden) stepCameo(dtReal);
    } else if (!document.hidden) {
      world.acc = (world.acc || 0) + dtReal * timeScale;
      let n = 0;
      while (world.acc >= C.DT && n < 10) {
        world.step(); world.acc -= C.DT; n++;
        handleEvents();
        if (rec && world.n % REC_EVERY === 0 && rec.frames.length < REC_MAX && state !== 'won') rec.frames.push(snap(world));
        if (state === 'rewind') break;
      }
    }
    if (state === 'lost') { lostTimer -= dtReal; if (lostTimer <= 0) startRewind(); }
    if (state === 'won' && wonTimer > 0) { wonTimer -= dtReal; if (wonTimer <= 0) showResult(); }
    if (diaryT > 0) { diaryT -= dtReal; if (diaryT <= 0) hideDiary(false); }
    // the old house: now and then a board or a rope of the rig creaks somewhere in the dark
    if (state === 'play' && !document.hidden) { houseCreak -= dtReal; if (houseCreak <= 0) { houseCreak = 26 + Math.random() * 34; Sound.creak(Math.random() * W, 0.026, 0.6); } }
    if (greyNudge > 0) { greyNudge -= dtReal; if (greyNudge <= 0 && state === 'play') $('btn-restart').classList.add('nudge'); }
    // the finale: the falling hand is caught by a thread from above
    const mst = world.master;
    if (mst && !mst.alive && !mst.caught && state !== 'rewind' && world.t - mst.t >= CATCH_T) { mst.caught = true; Sound.caught(C.rigPos(level.rigs[mst.rig], world.rigT(mst.rig, world.t))[0]); }
    for (const p of world.puppets) {
      if (p.heavy && p.strain > 0 && !p.creaked) { p.creaked = true; Sound.creak(p.x[I.HEAD]); }
      if (p.heavy && p.strain === 0) p.creaked = false;
    }
    updateFx(dtReal);
    stepWater(dtReal);
    Sound.pour(state === 'play' && world.handles.some((h) => h.kind === 'valve' && h.moving), world.handles.some((h) => h.kind === 'valve' && h.moving && h.target < h.pull));
    Sound.trickle(state === 'play' && world.weights.some((w) => w.leak && !w.gone && w.m > w.empty));
    for (const c of world.curtains) {
      const mv = c.uiG != null && Math.abs(c.g - c.uiG) > 1e-4;
      if (mv && !c.uiMv && state === 'play') Sound.swish((c.x1 + c.x2) / 2);
      c.uiMv = mv; c.uiG = c.g;
    }
    stepCam(dtReal);
    if (lift !== liftTo) { lift = reduced ? liftTo : lift + (liftTo - lift) * (1 - Math.exp(-dtReal * 4.2)); if (Math.abs(liftTo - lift) < 0.25) lift = liftTo; }
    // the programme is opaque and covers the whole stage: while it is open the stage is not drawn (the rewind still is,
    // for it sets the machines to where they were)
    if (menuEl.hidden || state === 'rewind') render(clock);
    requestAnimationFrame(frame);
  }

  function start(data) {
    resize();
    const small = $('title').querySelector('small');
    if (small) small.textContent = 'a marionette theatre';
    document.documentElement.lang = 'en';
    const saved = data && Number.isInteger(data.idx) ? data.idx : store.get('last', 0);
    load(Number.isInteger(saved) ? saved : 0);
    requestAnimationFrame((t) => { last = t; frame(t); });
  }
  const hot = window.claude && window.claude.hot;
  if (hot && hot.snapshot) { try { hot.snapshot(() => ({ idx })); } catch (e) { /* not in a viewer */ } }
  if (hot && hot.ready) hot.ready(start);
  else start((hot && hot.data) || {});

  // test hook: lets automated checks play a level
  window.__niti = {
    get world() { return world; }, load: (i) => load(i), get state() { return state; },
    get ghost() { return ghost; }, get fails() { return fails; }, restart: () => restart(),
    get cam() { return cam; }, skipIntro: () => endIntro(),
    get cameo() { return cameo; }, skipCameo: () => endCameo(), forgetPages: () => { pages = {}; store.set('pages', pages); },
    get act() { return act; }, next: () => next(), skipAct: () => skipAct(),
    toScreen: (x, y) => ({ x: x * sc + ox, y: y * sc + oy }), get lift() { return lift; },
    get atmo() { return { clock, upT, upDur, drapeT, winK, houseK, gl: !!bg, backQ, soft: !!(bg && bg.soft), drapeGL: !!dg, drapeOn: drape.on }; },
  };
})();
