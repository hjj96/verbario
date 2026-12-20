// Stage.swift — the stage of ui.js: the state of the play, the screen and its camera, a level loaded, a frame of the
// loop and the order everything is drawn in. The pieces are in the other files of this module, each named as in
// ui.js; this one is the loop that holds them.

import Foundation
import NitiCore
import NitiDraw

public enum StageState: String { case play, won, lost, rewind, intro, cameo, act }

/// what the stage asks of the page around it (ui.js does these to its HTML): the host shows them as it likes
public enum StageUI {
  case level(Int)                 // a level took the stage (its number from 0)
  case sparks(Int, Int)           // sparks taken, of how many
  case hint(String)               // the stage direction at the foot of the screen
  case hintFade(Bool)             // the direction steps aside (true) or comes back
  case toast(String)              // a word about what went wrong, in the direction's place
  case title(hidden: Bool, fade: Bool)
  case hintButton(hidden: Bool)
  case nudge(Bool)                // the restart button asks to be pressed
  case diary(page: String, text: String)
  case hideDiary(now: Bool)
  case result                     // the scene is won: show its result
  case hideResult
  case act(num: String, name: String, on: Bool)  // the curtain between the acts: its words, shown or hidden
  case actHide
  case actPlay                    // the play goes on behind the opening curtain: what the act's words hid comes back
  case menu                       // the programme opens (after the last level)
  case buzz([Int])                // a short vibration
  case learned(String)            // a gesture was made for the first time: its lesson is done (keep it)
  case page(Int)                  // an act's page of the diary was shown with the puppeteer's hand (keep it)
}

public final class Stage {
  // ---------- what the host sets ----------
  /// the page's Math.random: the dice of the effects, in the order ui.js draws them
  public var random: () -> Double = { Double.random(in: 0..<1) }
  /// prefers-reduced-motion
  public var reduced = false
  /// no intro, no curtain call, no lessons (as __nitiNoIntro)
  public var noIntro = false
  /// the page is not shown (document.hidden): nothing steps
  public var hidden = false
  /// the programme covers the stage: it is not drawn (but a rewind still is)
  public var menuOpen = false
  /// the back of the stage and the house curtain are drawn on the GPU (ui.js bg): each frame leaves `back` and
  /// `curtain` for the host to draw under and over the stage's canvas (without, the curtain is drawn on the canvas and
  /// there is no back); the dust then shows in the spot's beam and before a lit door
  public var bg = false
  /// pixels of the back per CSS px, fixed (as __nitiBackQ): nil lets the stage choose, and step down if frames are slow
  public var fixedBackQ: Double? = nil
  /// the window's safe area (CSS px): the stage is laid out inside it, so the name of the scene still hangs above the
  /// batten under a phone's camera and the stage stays clear of the bar at its foot (0 and 0: as in a web page)
  public var insetTop = 0.0, insetBottom = 0.0
  /// for comparisons: of the drawing functions render() calls, only these draw (nil: all)
  public var only: Set<String>? = nil
  public var onSound: (Cue) -> Void = { _ in }
  public var onUI: (StageUI) -> Void = { _ in }
  /// the acts whose diary page has been shown (the cameo plays once for each)
  public var pages: Set<Int> = []
  /// the lessons learned (a level's lesson shows until its gesture is made once)
  public var lessons: Set<String> = []
  /// the last-try ghost is wanted
  public var ghostOn = true
  /// for the app's demos (the pictures for the store): actions to make at set times of the world's clock, as a level's
  /// solution writes them, each made just before the step at or after its time (as the checks play a solution)
  public var script: [(t: Double, ids: [J])] = []
  /// for the app's demos: the world stops at this time of its clock (the play holds still; the light goes on)
  public var holdAt: Double? = nil

  // ---------- the levels and the play ----------
  public let levels: [J]
  public private(set) var idx = 0
  public private(set) var level: J = .null
  public private(set) var world: World
  public internal(set) var state: StageState = .play
  var firstCut = false, lostTimer = 0.0, wonTimer = 0.0, greyNudge = 0.0
  public private(set) var clock = 0.0
  var timeScale = 1.0, slowT = 0.0, doorBoost = 0.0
  var fx: [Fx] = []
  var trails: [(id: Int, tr: Trail)] = []
  var grabs: [(id: Int, g: Grab)] = []        // the fingers that hold something, in the order they took hold
  var usedRigs: Set<Int> = [], usedHandles: Set<Int> = []  // the carriages and handles a hand has held on this try
  /// the result of a won scene is on the screen
  public internal(set) var resultShown = false
  public internal(set) var fails = 0
  var acc = 0.0           // world.acc: the time the world is behind the clock
  var lastClink = -9.0    // world.lastClink
  var masterCaught = false
  var creaked: Set<Int> = []
  var last = 0.0, started = false, houseCreak = 18.0

  // ---------- the record of a try, its rewind and its ghost ----------
  var rec: Rec? = nil
  var ghost: Ghost? = nil
  var rewind: Rewind? = nil

  // ---------- what ui.js keeps on the world's things (a new world starts them afresh) ----------
  var pupMo: [ObjectIdentifier: PupMo] = [:]  // pupMo: how each puppet moves, for her turn
  var poolFxs: [Int: PoolFx] = [:]            // pool.fx: the ripples
  var seenHit: [Int: Double] = [:], uiHit: [Int: Double] = [:]  // platform.seenHit, platform.uiHit
  var tautMem: [Int: TautMem] = [:]
  var squash: [Int: (t: Double, k: Double)] = [:]  // a sandbag squashed where it landed (kept across levels, as in ui.js)
  var wingRip: [(side: String, y: Double, t: Double)] = []

  // ---------- the house: its lights, its spots, the dust in the air, the curtains ----------
  var spots: [Spot] = []  // one follow-spot per puppet, easing after her
  var motes: [Mote] = []
  var atmoLast = 0.0, upT = 0.0, upDur = 0.0, firstOpenDone = false
  // the house lights go down when she falls and come back with the rewind; when she is free the door floods the stage
  var houseK = 1.0, winK = 0.0
  var drapeT = -1.0, drapeClose = false
  /// what the red drape is asked to do this frame (ui.js drape.want, drape.lit): how open it is, how lit
  var drapeWant: Double? = nil, drapeLit = 1.0
  var drape = DrapeState()
  /// the back of the stage for this frame, for the host to draw under the canvas (when bg)
  public internal(set) var back: Back? = nil
  /// the house curtain for this frame, for the host to draw over the canvas (when bg; nil when it is not on the stage)
  public internal(set) var curtain: Curtain? = nil
  /// how many frames the stage has drawn (none while the programme covers it): the host shows a new one when this changes
  public internal(set) var drawn = 0
  var shCv: Canvas? = nil                      // the shadows on the back, in a small picture (ui.js shCv)
  var backQ = 0.0                              // pixels of the back per css pixel (0: as many as the screen has, up to two)
  var paceAcc = 0.0, paceN = 0, paceSlow = 0, paceTry: (q: Double, avg: Double)? = nil, paceDone = false
  var linkT = -9.0, linkHold = 1.4

  // ---------- what the drawing keeps from frame to frame ----------
  var doorGlow: [Double] = []                  // how lit each door is (eases; kept across levels, as in ui.js)
  var slideChains: [[P2]] = []                 // the slopes of the world, as whole chains
  weak var slideFor: World? = nil
  var inChain: Set<Int> = []                   // platform.inChain: a plain ledge drawn as part of a slope
  var haloCv: Canvas? = nil                    // the soft light round a spark
  var pupCv: Canvas? = nil                     // a fading puppet is drawn whole on it, then laid down faint
  var layerCv: Canvas? = nil  // the layer the pulling hand is drawn on while time runs back (ui.js layerCv)
  var darkCv: Canvas? = nil, wonAt = -1.0     // the dark of a dark stage, with holes where the lights are; when she won
  var wakeT: [Int: Wake] = [:]                 // under the light rule: each hook, awake or asleep, and when it woke
  weak var wakeW: World? = nil                 // the world wakeT is of

  // ---------- the screen and the camera ----------
  public private(set) var dpr = 1.0, cw = 0.0, ch = 0.0, sc = 1.0, ox = 0.0, oy = 0.0
  var baseOx = 0.0, baseOy = 0.0
  public internal(set) var cam = (x: 0.0, y: 0.0)
  var lift = 0.0, liftTo = 0.0
  var intro: Intro? = nil

  // ---------- the canvases ----------
  let makeCanvas: (Int, Int) -> Canvas
  /// the stage's own canvas (the host shows it): the play on a clear ground; the back of the stage is drawn under it
  public private(set) var canvas: Canvas
  /// the canvas drawn into now: the stage's, or a layer of its own for a while
  var ctx: Canvas

  public init(levels: [J] = Levels.all, makeCanvas: @escaping (Int, Int) -> Canvas) {
    self.levels = levels
    self.makeCanvas = makeCanvas
    canvas = makeCanvas(1, 1)
    ctx = canvas
    world = World(levels[0])
  }

  // ---------- the screen ----------
  /// the window in CSS points, and its pixels per point (the stage takes at most 2)
  public func resize(width: Double, height: Double, devicePixelRatio: Double) {
    dpr = M.min(2, devicePixelRatio)
    cw = width; ch = height
    let w = Int(M.round(cw * dpr)), h = Int(M.round(ch * dpr))
    if canvas.width != w || canvas.height != h { canvas = makeCanvas(w, h); ctx = canvas }
    // the bottom strip belongs to the hint text: the scene never reaches under it
    let below = 64.0 + insetBottom, top = insetTop
    sc = M.min(cw / W, (ch - top - below) / H)
    baseOx = (cw - W * sc) / 2; baseOy = top + M.max(0, (ch - top - below - H * sc) / 2)
    applyCam()
  }
  /// a point of the world on the screen (CSS points)
  public func toScreen(_ x: Double, _ y: Double) -> (x: Double, y: Double) { (x * sc + ox, y * sc + oy) }
  /// a point of the screen in the world
  public func toWorld(_ x: Double, _ y: Double) -> (x: Double, y: Double) { ((x - ox) / sc, (y - oy) / sc) }

  // ---------- camera: big levels are larger than the screen; the view (one screen of the world) follows the puppet ----------
  struct Intro { var t: Double; let from: (x: Double, y: Double), to: (x: Double, y: Double); let hold: Double, dur: Double }
  var isBig: Bool { level["size"].truthy && (level["size"]["w"].d > W || level["size"]["h"].d > H) }
  func LW() -> Double { level["size"].truthy ? level["size"]["w"].d : W }
  func LH() -> Double { level["size"].truthy ? level["size"]["h"].d : H }
  func camFor(_ x: Double, _ y: Double) -> (x: Double, y: Double) {
    (clamp(x - W / 2, 0, M.max(0, LW() - W)), clamp(y - H * 0.46, 0, M.max(0, LH() - H)))
  }
  func applyCam() { ox = baseOx - cam.x * sc; oy = baseOy - cam.y * sc - lift }
  func heroPoint() -> (Double, Double) {
    // where the camera looks: the puppets still in play (their middle), else the first one
    var n = 0.0, x = 0.0, y = 0.0
    for p in world.puppets where p.mode == .phys {
      x += (p.x[LS] + p.x[RS] + p.x[LP] + p.x[RP]) / 4; y += (p.y[LS] + p.y[RS] + p.y[LP] + p.y[RP]) / 4; n += 1
    }
    if n == 0 { let p = world.puppets[0]; return ((p.x[LS] + p.x[RS]) / 2, (p.y[LS] + p.y[RP]) / 2) }
    return (x / n, y / n)
  }
  func startIntro() {
    // the whole way at a glance: from the door back to the puppet, while the stage holds still
    let d = world.doors[0], h = heroPoint()
    let from = camFor(d.x, d.y - 40), to = camFor(h.0, h.1)
    intro = Intro(t: 0, from: from, to: to, hold: 0.7, dur: M.min(3.2, 1.2 + M.hypot(to.x - from.x, to.y - from.y) / 420))
    cam.x = from.x; cam.y = from.y
    state = .intro
  }
  func stepCam(_ dt: Double) {
    if !isBig { cam.x = 0; cam.y = 0; return }
    if state == .intro, intro != nil {
      intro!.t += dt
      let it = intro!
      let u = clamp((it.t - it.hold) / it.dur, 0, 1), e = u * u * (3 - 2 * u)
      cam.x = it.from.x + (it.to.x - it.from.x) * e; cam.y = it.from.y + (it.to.y - it.from.y) * e
      if u >= 1 { endIntro() }
      return
    }
    var tx: Double, ty: Double
    if state == .rewind, let rw = rewind {
      let q = torsoOf(rw.frames[rw.k].pos, 0)
      tx = q.0; ty = q.1
    } else { let h = heroPoint(); tx = h.0; ty = h.1 }
    let want = camFor(tx, ty), k = 1 - M.exp(-dt * 3.2)
    cam.x += (want.x - cam.x) * k; cam.y += (want.y - cam.y) * k
  }
  /// the intro ends (a tap hurries it)
  public func endIntro() {
    guard let it = intro else { return }
    cam.x = it.to.x; cam.y = it.to.y; intro = nil
    if state == .intro { state = .play }
    if cameoNext { cameoNext = false; startCameo() }
  }

  // ---------- the puppeteer: at the start of a chapter his hand reaches into the stage, and a page of his diary shows ----------
  final class Cameo {
    var t = 0.0
    let ch: Int, hand: Int?, dur: Double, top: Double
    var creaked = false
    let tx: Double, ty: Double
    var lift = 0.0, lift0 = 0.0, fear = 0.0
    init(ch: Int, hand: Int?, dur: Double, top: Double, tx: Double, ty: Double) {
      self.ch = ch; self.hand = hand; self.dur = dur; self.top = top; self.tx = tx; self.ty = ty
    }
  }
  var cameo: Cameo? = nil, cameoNext = false, diaryT = 0.0
  /// a page of the diary is up at the foot of the stage (ui.js: the diary element not hidden)
  var diaryOn = false
  func chapterStart(_ i: Int) -> Bool { i == 0 || levels[i - 1]["ch"].d != levels[i]["ch"].d }
  func wantsCameo(_ i: Int) -> Bool {
    let ch = levels[i]["ch"].int ?? 1
    return ch >= 2 && chapterStart(i) && !pages.contains(ch) && !noIntro
  }
  func startCameo() {
    let ci = (level["ch"].int ?? 1) - 1
    guard ci >= 0 && ci < CHAPTERS.count else { return }
    pages.insert(ci + 1); onUI(.page(ci + 1))
    // in the last chapter the hand is on the stage itself: it comes down to take its bar
    let hr = level["rigs"].items.firstIndex { $0["hand"].truthy } ?? -1
    let top = -oy / sc
    // it reaches for the first puppet: down to just above her highest point (she may hang head down)
    let tgt = world.puppets[0]
    var py = Double.infinity
    for i in 0..<13 { py = M.min(py, tgt.y[i]) }
    let c = Cameo(ch: ci + 1, hand: hr >= 0 ? hr : nil, dur: hr >= 0 ? 2.5 : 2.9, top: top,
                  tx: (tgt.x[LS] + tgt.x[RS] + tgt.x[LP] + tgt.x[RP]) / 4, ty: M.max(BAR_Y + 30, py - 46))
    if c.hand != nil { let p = rigPos(world.rigs[hr], 0); c.lift0 = M.max(0, p.1 - top + 70); c.lift = c.lift0 }
    cameo = c
    state = .cameo
    showDiary(CHAPTERS[ci].diary, ROMAN[ci])
    onSound(Cue("motif", [c.tx]))
  }
  func stepCameo(_ dt: Double) {
    guard let c = cameo else { return }
    c.t += dt
    if c.hand != nil {
      let u = clamp(c.t / 1.1, 0, 1), e = 1 - pow(1 - u, 3)
      c.lift = c.lift0 * (1 - e); c.fear = e
    } else {
      let q = cameoPose(c)
      c.fear = q.fear
      if !c.creaked && c.t > 1.25 { c.creaked = true; onSound(Cue("creak", [c.tx])) }
    }
    if c.t >= c.dur { endCameo() }
  }
  // the reaching hand: down from beyond the top of the screen, a slow grasp above the puppet, and back up
  func cameoPose(_ c: Cameo) -> (x: Double, y: Double, curl: Double, fear: Double) {
    let t = c.t, y0 = c.top - 60
    var y: Double, curl: Double, fear: Double
    if t < 0.8 { let u = t / 0.8, e = 1 - pow(1 - u, 3); y = y0 + (c.ty - y0) * e; curl = 0; fear = 0.4 * e }
    else if t < 2.0 { let u = (t - 0.8) / 1.2; y = c.ty + M.sin(u * PI) * 5; curl = u * u * (3 - 2 * u); fear = 0.4 + 0.6 * M.min(1, u * 1.6) }
    else { let u = clamp((t - 2.0) / 0.9, 0, 1); y = c.ty + (y0 - c.ty) * u * u * u; curl = 1 - 0.5 * u; fear = 1 - u }
    return (c.tx + M.sin(t * 1.7) * 3, y, curl, fear)
  }
  /// the cameo ends (a tap hurries it)
  public func endCameo() {
    guard cameo != nil else { return }
    cameo = nil
    if state == .cameo { state = .play }
    diaryT = 1.8
  }
  func showDiary(_ text: String, _ roman: String) {
    onUI(.diary(page: "From the puppeteer’s diary · " + roman, text: text))
    onUI(.hintFade(true))
    diaryT = 0
    diaryOn = true
  }
  func hideDiary(_ now: Bool) {
    diaryT = 0
    if !diaryOn { return }
    diaryOn = false
    onUI(.hideDiary(now: now))
    if !now && !(idx < 2 && firstCut) { onUI(.hintFade(false)) }
  }

  // ---------- a level takes the stage ----------
  /// open level i; again: the same level once more (a retry, the end of a rewind); act: behind the curtain of an act
  public func load(_ i: Int, again: Bool = false, act inAct: Bool = false) {
    // a level picked while the curtain is down takes the stage at once
    if act != nil && !inAct { endAct() }
    let n = levels.count, ni = ((i % n) + n) % n
    if !again { ghost = nil; if ni != idx { fails = 0 } }
    idx = ni
    level = levels[idx]
    world = World(level)
    acc = 0; lastClink = -9; masterCaught = false; creaked = []
    pupMo.removeAll(); poolFxs.removeAll(); seenHit.removeAll(); uiHit.removeAll()
    usedRigs.removeAll(); usedHandles.removeAll()
    onSound(Cue("drone", notes: keyOf(level).drone))
    rec = Rec(frames: [snap(world)])
    rewind = nil
    state = .play; firstCut = false; lostTimer = 0; wonTimer = 0; slowT = 0; timeScale = 1; doorBoost = 0; greyNudge = 0
    fx.removeAll()
    spots.removeAll()
    wingRip.removeAll()
    tautMem.removeAll()
    winK = 0
    if firstOpenDone { drapeT = -1; drapeClose = false }
    if !again { lightsUp(!firstOpenDone ? 2.1 : 0.6) }
    if !firstOpenDone && !reduced && !noIntro { drapeT = clock }
    firstOpenDone = true
    intro = nil; cam.x = 0; cam.y = 0; lift = 0; liftTo = 0
    cameo = nil; cameoNext = false
    hideDiary(true)
    let meet = !again && wantsCameo(idx)
    if isBig {
      if !again && !noIntro { startIntro(); cameoNext = meet }
      else { let h = heroPoint(), c = camFor(h.0, h.1); cam.x = c.x; cam.y = c.y }
    }
    // behind the curtain the new stage waits, still, until it opens
    if inAct, let a = act { a.resume = state; a.meet = meet && !isBig; state = .act }
    onUI(.hintButton(hidden: !(fails >= 3 && !(ghost?.kind == "hint"))))
    onUI(.level(idx))
    onUI(.sparks(0, level["sparks"].items.count))
    onUI(.hint(ghost?.kind == "hint" ? "Cut along with the shadow" : level["hint"].str ?? ""))
    onUI(.title(hidden: idx != 0 || again, fade: false))
    resultShown = false; onUI(.hideResult)
    onUI(.nudge(false))
    // the links of the buttons show for a moment as the level opens (shorter on a retry)
    linkT = clock; linkHold = again ? 0.5 : 1.4
    if meet && !isBig && !inAct { applyCam(); startCameo() }
    // the diary will take the place of the stage direction as the curtain opens: keep the direction out of sight till then
    if meet && inAct { onUI(.hintFade(true)) }
  }

  // ---------- between the chapters the curtain comes down; the next act is named on it, and it opens on the new stage ----------
  let ACT_CLOSE = 0.95, ACT_OPEN = 1.35
  final class Act {
    let i: Int
    var t = 0.0, closed = false, opening = -1.0, began = false, hold: Double, meet = false
    var resume: StageState? = nil
    init(i: Int, hold: Double) { self.i = i; self.hold = hold }
  }
  var act: Act? = nil
  func startAct(_ i: Int) {
    let lv = levels[i], ci = (lv["ch"].int ?? 1) - 1
    // the first time an act is named it is held a little longer
    act = Act(i: i, hold: pages.contains(ci + 1) ? 0.9 : 1.6)
    state = .act
    resultShown = false; onUI(.hideResult)
    onUI(.hintFade(true))
    onUI(.act(num: "Act " + ACT_WORDS[ci], name: CHAPTERS[ci].name, on: false))
    onSound(Cue("curtain", [0]))
  }
  func stepAct(_ dt: Double) {
    guard let a = act else { return }
    a.t += dt
    if !a.closed && a.t >= ACT_CLOSE {
      a.closed = true
      load(a.i, act: true)
      let ci = (levels[a.i]["ch"].int ?? 1) - 1
      onUI(.act(num: "Act " + ACT_WORDS[ci], name: CHAPTERS[ci].name, on: true))
      onSound(Cue("musicBox", notes: keyOf(levels[a.i]).arp))
    }
    if a.closed && a.opening < 0 && a.t >= ACT_CLOSE + a.hold { actOpen() }
    // the play goes on once the curtain is half open: the puppeteer looks in while it is still drawing aside
    if a.opening >= 0 && !a.began && a.t - a.opening >= ACT_OPEN * 0.55 { actBegin() }
    if a.opening >= 0 && a.t - a.opening >= ACT_OPEN { endAct() }
  }
  func actOpen() {
    guard let a = act else { return }
    a.opening = a.t
    let ci = (levels[a.i]["ch"].int ?? 1) - 1
    onUI(.act(num: "Act " + ACT_WORDS[ci], name: CHAPTERS[ci].name, on: false))
    lightsUp(1.2)
    onSound(Cue("curtain", [1]))
    onSound(Cue("lights"))
  }
  func actBegin() {
    guard let a = act else { return }
    a.began = true
    onUI(.actPlay)
    if state == .act { state = a.resume ?? .play }
    if a.meet { applyCam(); startCameo() }
  }
  func endAct() {
    guard let a = act else { return }
    if !a.began { if a.closed { actBegin() } else { act = nil; onUI(.actPlay) } }
    act = nil
    onUI(.actHide)
  }
  /// a tap hurries the curtain: no waiting on the name, and the play starts as soon as the stage shows
  public func skipAct() {
    guard let a = act else { return }
    if !a.closed { a.hold = 0.12 }
    else if a.opening < 0 { actOpen() }
    else if !a.began { actBegin() }
  }
  func drawAct() {
    guard on("drawAct") else { return }
    guard let a = act else { return }
    // the cloth eases itself, and its top meets a little early: the hem comes after it and must be closed when the
    // stage changes behind it
    var e: Double
    if !a.closed { e = 1 - clamp(a.t / (ACT_CLOSE * 0.78), 0, 1) }
    else if a.opening < 0 { e = 0 }
    else { e = clamp((a.t - a.opening) / ACT_OPEN, 0, 1) }
    wantDrape(e)
  }

  /// a player's action as a solution writes it (a string's id, "h<k>", "m", "r<k>=v" and the rest: World.cutAction),
  /// with what follows a cut made by hand
  @discardableResult public func play(_ id: J) -> Bool {
    guard state == .play, world.cutAction(id) else { return false }
    onFirstCut(); handleEvents()
    return true
  }

  func onFirstCut() {
    if firstCut { return }
    firstCut = true
    hideDiary(false)
    onUI(.title(hidden: false, fade: true))
    if idx < 2 { onUI(.hintFade(true)) }
  }
  /// the next level (or the next act's curtain)
  public func next() {
    if idx == levels.count - 1 { onUI(.menu); return }
    if levels[idx + 1]["ch"].d != level["ch"].d && !reduced && !noIntro { startAct(idx + 1); return }
    load(idx + 1)
  }
  func toast(_ text: String) { onUI(.toast(text)) }
  func fail() {
    fails += 1
    if fails >= 3 && !(ghost?.kind == "hint") { onUI(.hintButton(hidden: false)) }
  }
  /// the restart button: a try with cuts is wound back first
  public func restart() {
    if state == .rewind { return }
    if world.cuts > 0 {
      if state == .play { fail() }
      startRewind()
    } else { load(idx, again: true) }
  }

  // ---------- the loop ----------
  /// a frame of the loop at `now` (ms, as requestAnimationFrame gives it); the first one only sets the clock going
  public func frame(_ now: Double) {
    if !started { started = true; last = now }
    let dtReal = M.min(0.05, M.max(0, (now - last) / 1000))
    last = now
    if slowT > 0 {
      slowT -= dtReal
      timeScale = slowT > 0.25 ? 0.4 : 0.4 + 0.6 * (1 - M.max(0, slowT) / 0.25)
      if slowT <= 0 { timeScale = 1 }
    }
    clock += dtReal
    watchPace(dtReal)
    if act != nil && !hidden { stepAct(dtReal) }
    switch state {
    case .act: break  // the stage holds still behind the curtain
    case .rewind: if !hidden { stepRewind(dtReal) }
    case .intro: break  // the stage holds still while the camera shows the way
    case .cameo: if !hidden { stepCameo(dtReal) }  // and while the puppeteer looks in
    default:
      if !hidden {
        acc += dtReal * timeScale
        var n = 0
        while acc >= DT && n < 10 {
          if let h = holdAt, world.t >= h { acc = 0; break }
          while let a = script.first, world.t >= a.t { script.removeFirst(); for id in a.ids { play(id) } }
          world.step(); acc -= DT; n += 1
          handleEvents()
          if let r = rec, world.n % REC_EVERY == 0 && r.frames.count < REC_MAX && state != .won { r.frames.append(snap(world)) }
          if state == .rewind { break }
        }
      }
    }
    if state == .lost { lostTimer -= dtReal; if lostTimer <= 0 { startRewind() } }
    if state == .won && wonTimer > 0 { wonTimer -= dtReal; if wonTimer <= 0 { showResult() } }
    if diaryT > 0 { diaryT -= dtReal; if diaryT <= 0 { hideDiary(false) } }
    // the old house: now and then a board or a rope of the rig creaks somewhere in the dark
    if state == .play && !hidden {
      houseCreak -= dtReal
      if houseCreak <= 0 { houseCreak = 26 + random() * 34; onSound(Cue("creak", [random() * W, 0.026, 0.6])) }
    }
    if greyNudge > 0 { greyNudge -= dtReal; if greyNudge <= 0 && state == .play { onUI(.nudge(true)) } }
    // the finale: the falling hand is caught by a thread from above
    if let mst = world.master, !mst.alive && !masterCaught && state != .rewind && world.t - mst.t >= CATCH_T {
      masterCaught = true
      onSound(Cue("caught", [rigPos(world.rigs[mst.rig], world.rigT(mst.rig, world.t)).0]))
    }
    for p in world.puppets {
      if p.heavy && p.strain > 0 && !creaked.contains(p.id) { creaked.insert(p.id); onSound(Cue("creak", [p.x[HEAD]])) }
      if p.heavy && p.strain == 0 { creaked.remove(p.id) }
    }
    updateFx(dtReal)
    stepWater(dtReal)
    onSound(Cue("pour", [state == .play && world.handles.contains { $0.kind == "valve" && $0.moving } ? 1 : 0,
                         world.handles.contains { $0.kind == "valve" && $0.moving && $0.target < $0.pull } ? 1 : 0]))
    onSound(Cue("trickle", [state == .play && world.weights.contains { $0.leak && !$0.gone && $0.m > $0.empty } ? 1 : 0]))
    stepCam(dtReal)
    if lift != liftTo {
      lift = reduced ? liftTo : lift + (liftTo - lift) * (1 - M.exp(-dtReal * 4.2))
      if M.abs(liftTo - lift) < 0.25 { lift = liftTo }
    }
    // the programme is opaque and covers the whole stage: while it is open the stage is not drawn (the rewind still is,
    // for it sets the machines to where they were)
    if !menuOpen || state == .rewind { render(clock) }
  }

  /// of the drawing functions render() calls, is this one drawn (see `only`)
  @inline(__always) func on(_ name: String) -> Bool { only?.contains(name) ?? true }

  func render(_ t: Double) {
    drawn += 1
    ctx = canvas
    applyCam()
    if state == .rewind, let rw = rewind, let f = rw.frames[rw.k].pls {
      // the world is replaced after the rewind, so its ledges can simply be set back frame by frame
      for (i, q) in world.platforms.enumerated() {
        q.x1 = Double(f[i * 7]); q.y1 = Double(f[i * 7 + 1]); q.x2 = Double(f[i * 7 + 2]); q.y2 = Double(f[i * 7 + 3])
        q.off = f[i * 7 + 4] != 0; q.pressed = f[i * 7 + 5] != 0; q.openT = -9
      }
      world.t = rw.frames[rw.k].t
    }
    if state == .rewind, let rw = rewind, let f = rw.frames[rw.k].cx {
      for (k, r) in world.rigs.enumerated() where r.t == "car" { r.x = Double(f[k]) }
      world.moveRigs(rw.frames[rw.k].t)
    }
    // the water goes back with the valves
    if state == .rewind, let rw = rewind, let f = rw.frames[rw.k].hd, !world.pools.isEmpty {
      for (k, h) in world.handles.enumerated() { if let pi = h.pool, pi >= 0, pi < world.pools.count { world.pools[pi].y = world.pools[pi].y0 - Double(f[k]) } }
    }
    drawBackdrop(t)
    ctx.setTransform(dpr * sc, 0, 0, dpr * sc, dpr * ox, dpr * oy)
    let wl = -ox / sc, wr = (cw - ox) / sc
    for pl in world.platforms where pl.pad && pl.hitT > (seenHit[pl.idx] ?? -9) { seenHit[pl.idx] = pl.hitT; uiHit[pl.idx] = t }
    drawBar(wl, wr, state == .rewind)
    if state == .rewind, let rw = rewind, !reduced { drawPullHand(rw.u, (M.max(0, wl) + M.min(LW(), wr)) / 2) }
    if !world.movers.isEmpty { drawMoverTracks() }
    drawDoor(t)
    drawPlatforms(t)
    drawRigs(state == .rewind && rewind != nil ? rewind!.frames[rewind!.k].t : world.t)
    if state == .rewind {
      drawRewindScene(t)
      if !world.pools.isEmpty { drawWater(t) }
      if world.wings != nil { drawWings() }
    } else {
      drawGhost(t)
      drawSparks(t)
      drawHooks(t)
      drawPlanks()
      if !world.fans.isEmpty { drawFans(t, nil) }
      drawChains()
      drawStrings(t)
      drawSnipsFront(world.t)
      drawHandsFront(world.t)
      if !world.harps.isEmpty { drawHarps(t, nil) }
      if !world.handles.isEmpty { drawHandles(nil) }
      if !world.cannons.isEmpty { drawCannons(t, nil) }
      if !world.hoops.isEmpty { drawHoops(world.t, false, nil, false) }
      drawWeights()
      for p in world.puppets { drawPuppet(p, t) }
      if !world.pools.isEmpty { drawWater(t) }
      if !world.hoops.isEmpty { drawHoops(world.t, true, nil, false) }
      if !world.palms.isEmpty { drawPalms(nil) }
      if world.wings != nil { drawWings() }
      if state == .cameo, let c = cameo, c.hand == nil { let q = cameoPose(c); drawReach(q.x, q.y, q.curl, c.t) }
      drawMotes(t)
      drawTutorial(t)
      drawLesson(t)
    }
    eraseFoot()
    if state != .rewind && level["dark"].truthy { drawDark(t) }
    drawFx()
    drawTrails()
    drawFlies()
    drawLightsUp(t)
    drawDrape(t)
    drawAct()
    drawCurtain(t)
  }

  // ---------- the scene is won: its result ----------
  let RES_TOP = 56.0
  /// the height of the result's words (CSS points), as the host lays them out: the stage steps up out of their way
  public var resultHeight = 0.0
  func showResult() {
    onSound(Cue("arp", notes: keyOf(level).arp))
    if idx == levels.count - 1 && level["id"].str == "hd20" {
      // the very last level: the puppeteer's own thread is cut, and the curtain comes down
      if !reduced { drapeT = clock; drapeClose = true }
    }
    onUI(.hintFade(true))
    resultShown = true
    onUI(.result)
    liftTo = resultLift()
  }
  /// how far the stage must step up so that no door stands under the words of the result: every door on the screen,
  /// with its ledge, goes clear above the title, but none goes up past the batten. 0 when the doors are already clear
  func resultLift() -> Double {
    if resultHeight <= 0 { return 0 }
    let words = ch - resultHeight + RES_TOP - 18, flies = baseOy + (BAR_Y + 18) * sc, y0 = baseOy - cam.y * sc
    var need = 0.0, room = Double.infinity
    for d in world.doors {
      let yt = (d.y - d.h) * sc + y0, yb = (d.y + 2 * PLAT_R + 2) * sc + y0, xl = (d.x - d.w / 2) * sc + ox, xr = (d.x + d.w / 2) * sc + ox
      if xr < 0 || xl > cw || yb < 0 || yt > ch { continue }
      need = M.max(need, yb - words)
      room = M.min(room, yt - flies)
    }
    return M.round(clamp(need, 0, M.max(0, room)))
  }
  /// the host has laid out the result's words (resultHeight is new): the stage steps up out of their way again
  public func resultResized() { if resultShown { liftTo = resultLift() } }
}
