// Overlay.swift — the page over the stage, as template.html lays it out: the bar at the top (the programme, the level's
// number, name and sparks, the restart), the foot (the hint button, the title, a page of the diary, the stage
// direction), the act's words on the curtain, and the result of a won scene. What is not a button lets the fingers
// through to the stage.

import NitiStage
import SwiftUI
import UIKit

extension Animation {
  /// CSS `ease`, the curve of a transition that names none
  static func css(_ d: Double) -> Animation { .timingCurve(0.25, 0.1, 0.25, 1, duration: d) }
}

/// an element that rises into place as it appears (CSS animation: rise: from 14 points lower, from nothing)
struct Rise: ViewModifier {
  var duration: Double
  var delay: Double = 0
  var from: CGFloat = 14
  @State private var up = false
  func body(content: Content) -> some View {
    content
      .opacity(up ? 1 : 0)
      .offset(y: up ? 0 : from)
      .onAppear {
        if UIAccessibility.isReduceMotionEnabled { up = true; return }
        withAnimation(.easeOut(duration: duration).delay(delay)) { up = true }
      }
  }
}

/// CSS text-wrap: balance — the narrowest width at which a text takes no more lines than at its widest
enum Balance {
  private static var cache: [String: CGFloat] = [:]
  static func width(_ s: String, _ f: UIFont, tracking: CGFloat, lineHeight: CGFloat, max m: CGFloat) -> CGFloat {
    let key = "\(s)|\(f.fontName)|\(f.pointSize)|\(tracking)|\(lineHeight)|\(m)"
    if let w = cache[key] { return w }
    let para = NSMutableParagraphStyle()
    para.lineSpacing = Face.leading(f, lineHeight)
    let a = NSAttributedString(string: s, attributes: [.font: f, .kern: tracking, .paragraphStyle: para])
    func size(_ w: CGFloat) -> CGSize {
      a.boundingRect(with: CGSize(width: w, height: .greatestFiniteMagnitude), options: [.usesLineFragmentOrigin, .usesFontLeading],
                     context: nil).size
    }
    var w = m
    let one = size(.greatestFiniteMagnitude)
    if one.width + 1 < m {
      w = m  // one line: nothing to balance
    } else {
      let h = size(m).height
      var lo: CGFloat = 0, hi = m
      while hi - lo > 0.5 {
        let mid = (lo + hi) / 2
        if size(mid).height <= h + 0.5 { hi = mid } else { lo = mid }
      }
      w = min(m, ceil(hi) + 2)
    }
    cache[key] = w
    return w
  }
}

/// a line of prose of the play, balanced as the page balances it, at most `max` wide
struct Prose: View {
  let text: String
  let size: CGFloat
  var weight: CGFloat = 400
  var italic = true
  var spacing: CGFloat = 0
  var lineHeight: CGFloat = 1.3
  var color: Color
  let max: CGFloat
  var body: some View {
    let f = Face.ui(size, weight, italic: italic)
    let w = Balance.width(text, f, tracking: spacing * size, lineHeight: lineHeight, max: max)
    Text(text)
      .bill(size, weight, italic: italic, spacing: spacing, lineHeight: lineHeight, color: color)
      .fixedSize(horizontal: false, vertical: true)
      .frame(width: w)
  }
}

// ---------- the bar at the top ----------

/// a round button of 44 points with an icon of 22
struct IconButton<Icon: View>: View {
  let label: String
  let action: () -> Void
  @ViewBuilder let icon: () -> Icon
  var body: some View {
    Button(action: action) {
      icon().frame(width: 44, height: 44).contentShape(Circle())
    }
    .buttonStyle(.plain)
    .accessibilityLabel(label)
  }
}

/// the level's name keeps to one line: its letters close up a little, then the type steps down a size (ui.js fitName)
struct NameLine: View {
  let name: String
  let narrow: Bool
  /// letter-spacing (em) and size: the page's own first (smaller on a narrow phone), then fitName's steps
  private var steps: [(CGFloat, CGFloat)] {
    let first: (CGFloat, CGFloat) = narrow ? (0.28, 13) : (0.36, 15)
    return [first, (0.3, 15), (0.24, 15), (0.24, 14), (0.2, 13.5), (0.16, 13), (0.14, 12)]
  }
  var body: some View {
    let steps = self.steps
    ViewThatFits(in: .horizontal) {
      ForEach(0..<steps.count, id: \.self) { i in
        Text(name).bill(steps[i].1, 500, spacing: steps[i].0, lineHeight: 1.1, pad: true).lineLimit(1)
      }
      Text(name).bill(12, 500, spacing: 0.14, lineHeight: 1.1, pad: true).fixedSize(horizontal: false, vertical: true)
    }
  }
}

struct Hud: View {
  @ObservedObject var game: Game
  let narrow: Bool
  var body: some View {
    HStack(alignment: .top, spacing: 8) {
      IconButton(label: "Programme and levels", action: game.openMenu) { MenuIcon().foregroundColor(Ink.ink2) }
      VStack(spacing: 4) {
        Text(game.num).bill(11, 500, spacing: 0.34, lineHeight: 1, color: Ink.dim, pad: true)
        NameLine(name: game.name.uppercased(), narrow: narrow)
        Sparks(got: game.got, of: game.of).padding(.top, 4)
      }
      .padding(.top, 2)
      .frame(maxWidth: .infinity)
      .allowsHitTesting(false)
      .accessibilityElement(children: .combine)
      IconButton(label: "Restart the level", action: game.restart) { Nudged(on: game.nudge) { RestartIcon() } }
    }
    .padding(.top, game.safe.top + 12)
    .padding(.leading, max(16, game.safe.leading))
    .padding(.trailing, max(16, game.safe.trailing))
    .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
    .opacity(game.actOn ? 0 : 1)
    .animation(.css(0.35), value: game.actOn)
    .allowsHitTesting(!game.actOn)
  }
}

/// the restart asks to be pressed: red, and it swings back and forth (CSS animation nudge)
struct Nudged<Content: View>: View {
  let on: Bool
  @ViewBuilder let content: () -> Content
  var body: some View {
    if on && !UIAccessibility.isReduceMotionEnabled {
      TimelineView(.animation) { tl in
        let t = tl.date.timeIntervalSinceReferenceDate.truncatingRemainder(dividingBy: 1.4) / 1.4
        let u = t < 0.5 ? t * 2 : 2 - t * 2
        let e = u * u * (3 - 2 * u)
        content().foregroundColor(Ink.thread).rotationEffect(.degrees(-24 * e))
      }
    } else {
      content().foregroundColor(on ? Ink.thread : Ink.ink2)
    }
  }
}

// ---------- the foot of the stage ----------

struct Foot: View {
  @ObservedObject var game: Game
  let narrow: Bool
  let width: CGFloat
  var body: some View {
    let room = width - max(16, game.safe.leading) - max(16, game.safe.trailing)
    VStack(spacing: 14) {
      if game.hintButton {
        Button(action: game.askHint) {
          Text("HINT").bill(11, 500, spacing: 0.28, lineHeight: 1)
            .padding(.horizontal, 20)
            .frame(minHeight: 40)
            .background(Capsule().fill(Color.black.opacity(0.7)))
            .overlay(Capsule().strokeBorder(Ink.dim, lineWidth: 1))
            .contentShape(Capsule())
        }
        .buttonStyle(.plain)
        .modifier(Rise(duration: 0.5))
      }
      if game.titleShown {
        TitleWords(narrow: narrow, room: room)
          .opacity(game.titleFaded ? 0 : 1)
          .offset(y: game.titleFaded ? 6 : 0)
          .animation(.css(0.8), value: game.titleFaded)
          .allowsHitTesting(false)
      }
      if let d = game.diary {
        DiaryPage(words: d, room: room)
          .modifier(Rise(duration: 0.6, delay: 0.25))
          .opacity(game.diarySinking ? 0 : 1)
          .offset(y: game.diarySinking ? 6 : 0)
          .animation(.easeIn(duration: 0.6), value: game.diarySinking)
          .id(d.page + "\n" + d.text)
          .allowsHitTesting(false)
      }
      HintLine(game: game, room: room)
        .allowsHitTesting(false)
    }
    .padding(.bottom, game.safe.bottom + 22)
    .padding(.leading, max(16, game.safe.leading))
    .padding(.trailing, max(16, game.safe.trailing))
    .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .bottom)
    .opacity(game.actOn ? 0 : 1)
    .animation(.css(0.35), value: game.actOn)
    .allowsHitTesting(!game.actOn)
  }
}

struct TitleWords: View {
  let narrow: Bool
  let room: CGFloat
  var body: some View {
    let size: CGFloat = narrow ? 18 : 22, ls: CGFloat = narrow ? 0.34 : 0.42
    VStack(spacing: 12) {
      Text("THE LAST THREAD").bill(size, 400, spacing: ls, lineHeight: 1.2)
      Prose(text: "a marionette theatre", size: 16, spacing: 0.06, lineHeight: 1.2, color: Ink.warm, max: room)
    }
    .padding(.leading, ls * size)
  }
}

struct DiaryPage: View {
  let words: DiaryWords
  let room: CGFloat
  var body: some View {
    let w = min(room, 34 * Face.ch(Face.ui(16)))
    VStack(spacing: 7) {
      Text(words.page.uppercased()).bill(9, 500, spacing: 0.36, lineHeight: 1, color: Ink.dim, pad: true)
      Prose(text: words.text, size: 20, lineHeight: 1.3, color: Ink.diary, max: w)
    }
    .frame(maxWidth: w)
  }
}

/// the stage direction, or a word about what went wrong in its place (ui.js .hint and .hint.said)
struct HintLine: View {
  @ObservedObject var game: Game
  let room: CGFloat
  var body: some View {
    Group {
      if game.hint.isEmpty {
        Color.clear.frame(width: 1, height: 0)
      } else if game.said {
        Text(game.hint.uppercased()).bill(13, 500, spacing: 0.4, lineHeight: 1.35, color: Ink.ink2, pad: true)
          .fixedSize(horizontal: false, vertical: true)
          .modifier(Rise(duration: 0.3, from: 0))
          .id("said\n" + game.hint)
      } else {
        Prose(text: game.hint, size: 17, spacing: 0.015, lineHeight: 1.35, color: Ink.warm,
              max: min(room, 30 * Face.ch(Face.ui(17, italic: true))))
      }
    }
    .offset(y: game.hintFaded ? 6 : 0)
    .animation(nil, value: game.hintFaded)
    .opacity(game.hintFaded ? 0 : 1)
    .animation(.css(0.6), value: game.hintFaded)
  }
}

// ---------- the curtain between the acts: its words ----------

struct ActWords: View {
  @ObservedObject var game: Game
  let height: CGFloat
  var body: some View {
    let cream = Color(.sRGB, red: 1, green: 234 / 255, blue: 220 / 255, opacity: 1)
    VStack(spacing: 13) {
      Text(game.actNum.uppercased()).bill(11, 500, spacing: 0.42, lineHeight: 1, color: cream.opacity(0.66), pad: true)
      Rectangle().fill(cream.opacity(0.42)).frame(width: 28, height: 1)
      Text(game.actName).bill(42, 400, italic: true, lineHeight: 1.1, color: Color(hex: 0xf7ede4))
        .fixedSize(horizontal: false, vertical: true)
    }
    .padding(.horizontal, 24)
    .padding(.bottom, height * 0.09)
    .frame(maxWidth: .infinity, maxHeight: .infinity)
    .opacity(game.actShown && game.actLit ? 1 : 0)
    .animation(.css(0.45), value: game.actLit)
    .allowsHitTesting(false)
  }
}

// ---------- a won scene ----------

struct ResultHeight: PreferenceKey {
  static var defaultValue: CGFloat = 0
  static func reduce(value: inout CGFloat, nextValue: () -> CGFloat) { value = max(value, nextValue()) }
}

/// a button of the result: Again (an outline) or Next (white)
struct ResultButton: View {
  let title: String
  let primary: Bool
  let action: () -> Void
  var body: some View {
    Button(action: action) {
      Text(title.uppercased()).bill(12, 500, spacing: 0.3, lineHeight: 1, color: primary ? Ink.void : Ink.ink)
        .padding(.horizontal, 26)
        .frame(minHeight: 46)
        .background(Capsule().fill(primary ? Ink.ink : Color.clear))
        .overlay(Capsule().strokeBorder(primary ? Ink.ink : Ink.dim, lineWidth: 1))
        .contentShape(Capsule())
    }
    .buttonStyle(.plain)
  }
}

struct ResultCard: View {
  @ObservedObject var game: Game
  let words: ResultWords
  let width: CGFloat
  var body: some View {
    let room = width - max(16, game.safe.leading) - max(16, game.safe.trailing)
    VStack(spacing: 16) {
      Text(words.title.uppercased()).bill(24, 400, spacing: 0.44, lineHeight: 1.1, pad: true)
      Sparks(got: words.got, of: words.of, size: 16)
      Prose(text: words.meta, size: 17, spacing: 0.02, lineHeight: 1.3, color: Ink.warm, max: room)
      Prose(text: words.freed, size: 15, spacing: 0.02, lineHeight: 1.3, color: Ink.dim, max: room)
      if let d = words.diary {
        let w = min(room, 34 * Face.ch(Face.ui(18, italic: true)))
        VStack(spacing: 8) {
          if let p = words.diaryPage {
            Text(p.uppercased()).bill(9, 500, spacing: 0.36, lineHeight: 1, color: Ink.dim, pad: true)
          }
          Prose(text: d, size: 18, lineHeight: 1.3, color: Ink.diary, max: w)
        }
        .frame(maxWidth: w)
      }
      HStack(spacing: 12) {
        ResultButton(title: "Again", primary: false, action: game.again)
        ResultButton(title: words.next, primary: true, action: game.next)
      }
    }
    .padding(.top, 56)
    .padding(.bottom, game.safe.bottom + 28)
    .padding(.leading, max(16, game.safe.leading))
    .padding(.trailing, max(16, game.safe.trailing))
    .frame(maxWidth: .infinity)
    .background(
      GeometryReader { g in
        let h = max(1, g.size.height)
        LinearGradient(stops: [
          .init(color: Color.black.opacity(0.94), location: 0),
          .init(color: Color.black.opacity(0.94), location: 0.52),
          .init(color: Color.black.opacity(0), location: max(0.53, (h - 26) / h)),
        ], startPoint: .bottom, endPoint: .top)
        .preference(key: ResultHeight.self, value: g.size.height)
      }
    )
    .contentShape(Rectangle())
    .onPreferenceChange(ResultHeight.self) { game.resultLaidOut($0) }
    .modifier(Rise(duration: 0.7))
    .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .bottom)
  }
}
