// Game.swift — the page around the stage (what ui.js does to its HTML, and its buttons): it holds the stage and the
// progress, turns what the stage asks of the page (StageUI) into the state the views show, and keeps the progress in
// the app's defaults under the names the web build uses in localStorage (niti.best, niti.last…).

import Foundation
import NitiCore
import NitiDraw
import NitiStage
import SwiftUI
import UIKit

/// the progress in UserDefaults, as JSON text under "niti." and the web's own names
final class Defaults: KeyValues {
  let d = UserDefaults.standard
  func get(_ key: String) -> String? { d.string(forKey: "niti." + key) }
  func set(_ key: String, _ json: String) { d.set(json, forKey: "niti." + key) }
}

struct DiaryWords: Equatable {
  var page: String
  var text: String
}

final class Game: ObservableObject {
  let stage: Stage
  let progress: Saved
  let demo: Demo
  /// the programme while it is open: its page, its doors and their showing
  let bill = ProgrammeModel()

  // ---------- the bar at the top ----------
  @Published var num = "01"
  @Published var name = ""
  @Published var got = 0
  @Published var of = 0
  @Published var nudge = false
  // ---------- the foot of the stage ----------
  @Published var hintButton = false
  @Published var hint = ""
  /// the direction is a word about what went wrong (ui.js .hint.said)
  @Published var said = false
  @Published var hintFaded = false
  @Published var titleShown = false
  @Published var titleFaded = false
  @Published var diary: DiaryWords? = nil
  @Published var diarySinking = false
  // ---------- the curtain between the acts ----------
  @Published var actShown = false
  @Published var actLit = false
  @Published var actNum = ""
  @Published var actName = ""
  /// body.act-on: the bar and the foot step out while the act is named
  @Published var actOn = false
  // ---------- a won scene, the programme ----------
  @Published var result: ResultWords? = nil
  /// one more for each result shown, so that each rises anew
  @Published var resultSerial = 0
  @Published var menuOpen = false
  /// the window's safe area (the page's env(safe-area-inset-*))
  @Published var safe = EdgeInsets()

  private var started = false
  /// the first level is on the stage (the frames before it are not played)
  private var playing = false
  private var diaryGone: DispatchWorkItem? = nil
  private let haptics = Haptics()
  /// the sounds (NitiSound through AVAudioEngine)
  private let out: SoundOut

  init() {
    demo = Demo()
    if demo.fresh {
      for k in ["best", "pages", "lessons", "seen", "last", "muted", "ghost", "notes"] { UserDefaults.standard.removeObject(forKey: "niti." + k) }
    }
    if demo.seed { Demo.seedProgress(Levels.all) }
    progress = Saved(Defaults())
    if demo.notes { progress.notes = true }
    stage = Stage(makeCanvas: { CGCanvas(width: $0, height: $1) })
    stage.lessons = progress.lessons
    stage.pages = progress.pages
    stage.ghostOn = progress.ghost
    stage.reduced = UIAccessibility.isReduceMotionEnabled
    stage.noIntro = demo.noIntro
    out = SoundOut(muted: progress.muted)
    stage.onUI = { [weak self] ui in self?.handle(ui) }
    stage.onSound = { [weak self] cue in self?.out.play(cue) }
    bill.onSnip = { [weak self] ci, hz in self?.out.snip(ci, hz) }
  }

  // ---------- the screen ----------
  /// the stage's view has its size (points), its pixels per point and the window's safe area; the first size starts
  /// the play (after the layout: the play tells the page what to show at once). The stage is laid out inside the safe
  /// area, as a web page is below a phone's bars: the name of the scene then hangs above the batten, not across it
  func resize(_ size: CGSize, _ scale: CGFloat, _ safe: UIEdgeInsets) {
    guard size.width > 0 && size.height > 0 else { return }
    stage.insetTop = Double(safe.top)
    stage.insetBottom = Double(safe.bottom)
    stage.resize(width: Double(size.width), height: Double(size.height), devicePixelRatio: Double(scale))
    if !started {
      started = true
      DispatchQueue.main.async { self.start() }
    } else if result != nil {
      stage.resultResized()
    }
  }
  private func start() {
    let i = demo.level ?? progress.last
    stage.load(i >= 0 && i < stage.levels.count ? i : 0)
    playing = true
    if demo.menu {
      openMenu()
      if let pg = demo.menuPage {
        switch pg {
        case "props": bill.show(.props)
        case "notices": bill.show(.notices)
        default: bill.show(.act(max(0, min(CHAPTERS.count - 1, Int(pg) ?? 0))))
        }
      }
    }
  }
  /// the window's safe area, from the stage's view (kept for the next turn of the run loop: it comes during a layout)
  func setSafe(_ i: UIEdgeInsets) {
    let e = EdgeInsets(top: i.top, leading: i.left, bottom: i.bottom, trailing: i.right)
    if e == safe { return }
    DispatchQueue.main.async { if self.safe != e { self.safe = e } }
  }
  /// a frame of the display (its time in ms)
  func frame(_ ms: Double) {
    guard playing else { return }
    demo.tick(ms, self)
    stage.frame(ms)
  }
  /// the result's words are laid out: they stand this high over the bottom of the screen (points)
  func resultLaidOut(_ h: CGFloat) {
    if stage.resultHeight == Double(h) { return }
    stage.resultHeight = Double(h)
    stage.resultResized()
  }
  /// the app goes to the background or comes back
  func setHidden(_ hidden: Bool) { stage.hidden = hidden; out.setAwake(!hidden) }

  // ---------- the buttons ----------
  func restart() { stage.restart() }
  func again() { stage.again() }
  func askHint() { stage.hint() }
  func next() { stage.next() }
  /// the programme opens on its doors, built from the progress as it stands (ui.js openMenu)
  func openMenu() {
    if menuOpen { return }
    bill.open(stage, progress, reduced: stage.reduced)
    menuOpen = true
    stage.menuOpen = true
  }
  /// it closes: what its doors showed is not news any more (ui.js closeMenu)
  func closeMenu() {
    if !menuOpen { return }
    bill.close(stage, progress)
    menuOpen = false
    stage.menuOpen = false
  }
  /// a level picked in the programme
  func play(_ i: Int) {
    closeMenu()
    stage.load(i)
  }
  func setGhost(_ on: Bool) { progress.ghost = on; stage.ghostOn = on }
  func setMuted(_ on: Bool) { progress.muted = on; out.setMuted(on) }
  /// the programme's reset: what was won, seen, shown and learned is forgotten
  func resetProgress() {
    progress.reset()
    stage.pages = []
    stage.lessons = []
    bill.rebuild(stage, progress)
    objectWillChange.send()
  }

  // ---------- what the stage asks of the page ----------
  func handle(_ ui: StageUI) {
    switch ui {
    case let .level(i):
      num = (i + 1 < 10 ? "0" : "") + String(i + 1)
      name = stage.levels[i]["name"].str ?? ""
      progress.last = i
    case let .sparks(g, o):
      got = g; of = o
    case let .hint(text):
      hint = text; said = false; hintFaded = false
    case let .hintFade(on):
      hintFaded = on
    case let .toast(text):
      hint = text; said = true; hintFaded = false
    case let .title(hidden, fade):
      if fade { titleFaded = true } else { titleShown = !hidden; titleFaded = false }
    case let .hintButton(hidden):
      hintButton = !hidden
    case let .nudge(on):
      nudge = on
    case let .diary(page, text):
      diaryGone?.cancel(); diaryGone = nil
      diary = DiaryWords(page: page, text: text)
      diarySinking = false
    case let .hideDiary(now):
      diaryGone?.cancel(); diaryGone = nil
      if now { diary = nil; diarySinking = false; return }
      diarySinking = true
      // it sinks away, then it is gone (unless a new page came meanwhile)
      let w = DispatchWorkItem { [weak self] in
        guard let self = self, self.diarySinking else { return }
        self.diary = nil; self.diarySinking = false
      }
      diaryGone = w
      DispatchQueue.main.asyncAfter(deadline: .now() + 0.6, execute: w)
    case .result:
      result = stage.resultWords(progress)
      resultSerial += 1
    case .hideResult:
      result = nil
    case let .act(n, nm, on):
      if !actShown { actOn = true }
      actShown = true
      actNum = n; actName = nm; actLit = on
    case .actHide:
      actShown = false; actLit = false
    case .actPlay:
      actOn = false
    case .menu:
      openMenu()
    case let .buzz(ms):
      haptics.buzz(ms)
    case let .learned(kind):
      progress.learned(kind)
    case let .page(ch):
      progress.page(ch)
    }
  }
}
