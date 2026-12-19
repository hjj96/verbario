// Programme.swift — the programme of the play (niti/src/template.html #menu and its CSS, ui.js: buildDoors, buildAct,
// buildLegend, showPage): a cover and the acts as ten doors, lit as far as each act is played, a red thread before a
// door until its act is done; a door opens its act as a page of its own (its diary, its levels, the director's notes
// at a tap, the acts on either side, a swipe turns to them); the cast and the props are a page too; the settings at
// the foot, and under them the acknowledgements (a page of the app's alone: Notices.swift). The pictures are drawn by
// the stage (ProgrammeModel), the type is the page's.

import NitiCore
import NitiStage
import SwiftUI

/// a small button of the programme (the page's .link-btn)
struct LinkButton: View {
  let title: String
  let action: () -> Void
  var body: some View {
    Button(action: action) {
      Text(title.uppercased()).bill(11, 500, spacing: 0.24, lineHeight: 1, color: Ink.ink2, pad: true)
        .padding(.horizontal, 16)
        .frame(minHeight: 36)
        .overlay(Capsule().strokeBorder(Ink.line, lineWidth: 1))
        .contentShape(Capsule())
    }
    .buttonStyle(.plain)
  }
}

/// a heading between two rules (the page's .prog)
struct ProgHeading: View {
  let title: String
  var body: some View {
    HStack(spacing: 14) {
      Rectangle().fill(Ink.line).frame(height: 1)
      Text(title.uppercased()).bill(11, 500, spacing: 0.38, lineHeight: 1.3, pad: true).lineLimit(1).fixedSize()
      Rectangle().fill(Ink.line).frame(height: 1)
    }
  }
}

/// buttons in a row that wraps (the page's flex-wrap), each its own width
struct Flow: Layout {
  var spacing: CGFloat = 10
  func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) -> CGSize {
    let width = proposal.width.flatMap { $0.isFinite ? $0 : nil }
    let rows = arrange(width ?? .infinity, subviews)
    return CGSize(width: width ?? rows.map { $0.w }.max() ?? 0, height: rows.last.map { $0.y + $0.h } ?? 0)
  }
  func placeSubviews(in bounds: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) {
    for r in arrange(bounds.width, subviews) {
      var x = bounds.minX
      for i in r.items {
        let s = subviews[i].sizeThatFits(.unspecified)
        subviews[i].place(at: CGPoint(x: x, y: bounds.minY + r.y + (r.h - s.height) / 2), proposal: .unspecified)
        x += s.width + spacing
      }
    }
  }
  private func arrange(_ width: CGFloat, _ subviews: Subviews) -> [(items: [Int], y: CGFloat, w: CGFloat, h: CGFloat)] {
    var rows: [(items: [Int], y: CGFloat, w: CGFloat, h: CGFloat)] = []
    var cur: [Int] = [], w: CGFloat = 0, h: CGFloat = 0, y: CGFloat = 0
    for i in subviews.indices {
      let s = subviews[i].sizeThatFits(.unspecified)
      if !cur.isEmpty && w + spacing + s.width > width {
        rows.append((cur, y, w, h)); y += h + spacing
        cur = []; w = 0; h = 0
      }
      w += (cur.isEmpty ? 0 : spacing) + s.width; h = max(h, s.height); cur.append(i)
    }
    if !cur.isEmpty { rows.append((cur, y, w, h)) }
    return rows
  }
}

/// a level on its act's page: its number, its name, its sparks; with the notes, its idea, its window and its tune (the
/// page's .lvl)
struct LevelRow: View {
  let n: Int
  let lv: J
  let best: Int?
  let current: Bool
  let notes: Bool
  let action: () -> Void
  var body: some View {
    let of = lv["sparks"].items.count
    Button(action: action) {
      HStack(alignment: .firstTextBaseline, spacing: 14) {
        Text((n < 10 ? "0" : "") + String(n))
          .font(Face.mono(11, medium: true)).tracking(1.1)
          .foregroundColor(current ? Ink.thread : Ink.dim)
          .frame(width: 34, alignment: .leading)
        VStack(alignment: .leading, spacing: 4) {
          HStack(alignment: .firstTextBaseline, spacing: 14) {
            FitName(name: lv["name"].str ?? "")
            Sparks(got: best ?? 0, of: of, size: 10, gap: 5)
              .accessibilityLabel(best == nil ? "not yet played" : "sparks \(best ?? 0) of \(of)")
          }
          if notes {
            Text(lv["note"].str ?? "").font(Face.bodoni(13)).lineSpacing(Face.leading(Face.ui(13), 1.55))
              .foregroundColor(Ink.ink2).multilineTextAlignment(.leading).frame(maxWidth: .infinity, alignment: .leading)
            Text(("Window: " + (lv["win"].str ?? "") + " · melody: " + phraseOf(lv)).uppercased())
              .font(Face.mono(10, medium: true)).tracking(1.2).lineSpacing(4).foregroundColor(Ink.dim)
              .frame(maxWidth: .infinity, alignment: .leading)
          }
        }
      }
      .padding(.vertical, 11)
      .padding(.horizontal, 4)
      .contentShape(Rectangle())
    }
    .buttonStyle(Pressed())
    .overlay(alignment: .bottom) { Rectangle().fill(Color(hex: 0x141414)).frame(height: 1) }
  }
}

/// a long name keeps to one line: its letters close up step by step, as a typesetter would, and only past that does it
/// get a little smaller (ui.js fitNames)
struct FitName: View {
  let name: String
  private static let steps: [(CGFloat, CGFloat)] =
    [(0.2, 14), (0.175, 14), (0.15, 14), (0.125, 14), (0.1, 14), (0.075, 14), (0.05, 13), (0.05, 12), (0.05, 11)]
  var body: some View {
    ViewThatFits(in: .horizontal) {
      ForEach(0..<Self.steps.count, id: \.self) { i in
        let step = Self.steps[i]
        Text(name.uppercased()).font(Face.bodoni(step.1)).tracking(step.0 * step.1).lineLimit(1).fixedSize()
          .foregroundColor(Ink.ink)
      }
      Text(name.uppercased()).font(Face.bodoni(11)).tracking(0.55).lineLimit(1).truncationMode(.tail)
        .foregroundColor(Ink.ink)
    }
    .frame(maxWidth: .infinity, alignment: .leading)
  }
}

/// a button that darkens a little under the finger (the page's :hover)
struct Pressed: ButtonStyle {
  func makeBody(configuration: Configuration) -> some View {
    configuration.label.background(configuration.isPressed ? Color(hex: 0x0b0b0b) : Color.clear)
  }
}

/// where the doors are on the screen, for the showing of the news as each comes into view
struct DoorFrames: PreferenceKey {
  static let defaultValue: [Int: CGRect] = [:]
  static func reduce(value: inout [Int: CGRect], nextValue: () -> [Int: CGRect]) { value.merge(nextValue()) { $1 } }
}

/// a door's place on the page, to scroll to (its own type: the page's serial is an Int too)
struct DoorID: Hashable { let ci: Int }

/// an act's door: its number, its picture, its name, how far it is played (the page's .door)
struct DoorCell: View {
  let bill: ProgrammeModel
  @ObservedObject var clock: DoorClock
  let ci: Int
  let scale: CGFloat
  let action: () -> Void
  var body: some View {
    let a = bill.doors[ci]
    Button(action: action) {
      VStack(spacing: 7) {
        Text(("Act " + ACT_WORDS[ci]).uppercased()).bill(9, 500, spacing: 0.42, lineHeight: 1, color: a.cur ? Ink.thread : Ink.dim, pad: true)
        GeometryReader { g in
          if let img = bill.picture(ci, g.size.width, scale) {
            Image(decorative: img, scale: scale).frame(width: g.size.width, height: CGFloat(DOOR_H))
          }
        }
        .frame(height: CGFloat(DOOR_H))
        Text(CHAPTERS[ci].name).bill(19, italic: true, lineHeight: 1.15).frame(maxWidth: 19 * 9)
        Spacer(minLength: 0)
        Text(a.countText).font(Face.mono(10, medium: true)).tracking(1.2).foregroundColor(a.done ? Ink.ink2 : Ink.dim)
      }
      .padding(.top, 10)
      .padding(.bottom, 12)
      .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
      .contentShape(Rectangle())
    }
    .buttonStyle(Pressed())
    .clipShape(RoundedRectangle(cornerRadius: 4))
    .accessibilityLabel(a.label)
    .background(GeometryReader { g in Color.clear.preference(key: DoorFrames.self, value: [ci: g.frame(in: .named("programme"))]) })
    .id(DoorID(ci: ci))
  }
}

struct Programme: View {
  @ObservedObject var game: Game
  @ObservedObject var bill: ProgrammeModel
  let width: CGFloat
  @Environment(\.displayScale) private var scale
  @State private var resetArmed: Date? = nil
  @State private var resetWord = "Reset progress"
  @State private var aboutOpen = false
  @State private var centred = false

  init(game: Game, width: CGFloat) {
    self.game = game
    self.bill = game.bill
    self.width = width
  }

  var body: some View {
    GeometryReader { geo in
      ZStack(alignment: .top) {
        Ink.void
        ScrollViewReader { proxy in
          ScrollView {
            VStack(spacing: 0) {
              Color.clear.frame(height: 0).id("top")
              page
                .onAppear { bill.comeIn() }
                .id(bill.serial)
                .opacity(bill.shown ? 1 : 0)
                .offset(x: bill.shown ? 0 : enter.x, y: bill.shown ? 0 : enter.y)
            }
            .frame(maxWidth: 560)
            // the head takes no room of its own (margin-bottom: -44px), but the gap after it stays
            .padding(.top, game.safe.top + 10 + 44)
            .padding(.bottom, game.safe.bottom + 32)
            .padding(.leading, max(16, game.safe.leading))
            .padding(.trailing, max(16, game.safe.trailing))
            .frame(maxWidth: .infinity)
          }
          .coordinateSpace(name: "programme")
          .onPreferenceChange(DoorFrames.self) { f in watch(f, geo.size.height, proxy) }
          .onChange(of: bill.serial) { _ in
            DispatchQueue.main.async {
              if bill.page == .doors, let ci = bill.cameFrom { proxy.scrollTo(DoorID(ci: ci), anchor: .center) } else { proxy.scrollTo("top", anchor: .top) }
            }
          }
        }
        head
      }
    }
  }

  // ---------- the band at the top ----------
  /// the band reaches over the top of the programme and fades out a little below its buttons: what scrolls under it
  /// can be neither seen nor tapped
  private var head: some View {
    let band = game.safe.top + 10 + 44 + 18
    return ZStack(alignment: .top) {
      LinearGradient(stops: [.init(color: Ink.void, location: 0), .init(color: Ink.void, location: (band - 18) / band),
                             .init(color: Ink.void.opacity(0), location: 1)], startPoint: .top, endPoint: .bottom)
        .frame(height: band)
        .frame(maxWidth: .infinity)
        .contentShape(Rectangle())
      HStack {
        if bill.page != .doors {
          IconButton(label: "Back to the acts", action: { bill.show(.doors) }) { BackIcon().foregroundColor(Ink.ink2) }
        }
        Spacer()
        IconButton(label: "Close the programme", action: game.closeMenu) { CloseIcon().foregroundColor(Ink.ink2) }
      }
      .padding(.top, game.safe.top + 10)
      .padding(.leading, max(16, game.safe.leading))
      .padding(.trailing, max(16, game.safe.trailing))
      .frame(maxWidth: 560 + 2 * max(16, max(game.safe.leading, game.safe.trailing)))
    }
  }

  // ---------- a page turned ----------
  /// where a page comes in from: the next act from the right, the one before from the left, the doors fade back in
  private var enter: CGPoint {
    switch bill.turn {
    case .inward: return CGPoint(x: 0, y: 8)
    case .next: return CGPoint(x: 22, y: 0)
    case .prev: return CGPoint(x: -22, y: 0)
    case .back, .none: return .zero
    }
  }

  @ViewBuilder private var page: some View {
    switch bill.page {
    case .doors: doorsPage
    case .act(let ci): actPage(ci)
    case .props: propsPage
    case .notices: noticesPage
    }
  }

  // ---------- the doors ----------
  private var doorsPage: some View {
    let fc = game.stage.freeCount(game.progress)
    return VStack(spacing: 44) {
      VStack(spacing: 12) {
        Text("PROGRAMME").bill(10, 500, spacing: 0.5, lineHeight: 1, color: Ink.dim, pad: true)
        Text("THE LAST THREAD").bill(24, 400, spacing: 0.42, lineHeight: 1.4, pad: true)
        Text("a marionette theatre").bill(18, italic: true, lineHeight: 1.2, color: Ink.warm)
        ZStack(alignment: .top) {
          Rectangle().fill(Color(hex: 0x333333)).frame(width: 150, height: 1)
          Rectangle().fill(Ink.thread).frame(width: 1.5, height: 17)
        }
        .frame(height: 17, alignment: .top)
        .padding(.top, 12)
      }
      .padding(.top, 34)
      Text("\(fc.free) of \(fc.total) set free").font(Face.mono(10, medium: true)).tracking(1.4)
        .foregroundColor(Ink.ink2).padding(.top, -14)
      VStack(spacing: 22) {
        ForEach(0..<(bill.doors.count + 1) / 2, id: \.self) { r in
          HStack(alignment: .top, spacing: 12) {
            ForEach([2 * r, 2 * r + 1].filter { $0 < bill.doors.count }, id: \.self) { ci in
              DoorCell(bill: bill, clock: bill.clock, ci: ci, scale: scale) { bill.show(.act(ci)) }
            }
          }
          .fixedSize(horizontal: false, vertical: true)
        }
      }
      LinkButton(title: "Dramatis Personae & Props") { bill.show(.props) }
      about
      Flow(spacing: 10) {
        LinkButton(title: game.progress.muted ? "Sound: off" : "Sound: on") { game.setMuted(!game.progress.muted); game.objectWillChange.send() }
        LinkButton(title: game.progress.ghost ? "Last-try ghost: on" : "Last-try ghost: off") { game.setGhost(!game.progress.ghost); game.objectWillChange.send() }
        LinkButton(title: resetWord) { reset() }
      }
      .frame(maxWidth: .infinity, alignment: .leading)
      // the small print at the foot: what the play has from others, as their licences ask
      Button { bill.show(.notices) } label: {
        Text("ACKNOWLEDGEMENTS").bill(10, 500, spacing: 0.38, lineHeight: 1.3, color: Ink.dim, pad: true)
          .frame(maxWidth: .infinity, minHeight: 36)
          .contentShape(Rectangle())
      }
      .buttonStyle(.plain)
      .padding(.top, -20)
    }
  }

  /// about the play, folded (the page's details.about)
  private var about: some View {
    VStack(spacing: 0) {
      Button { aboutOpen.toggle() } label: {
        (Text("ABOUT THE PLAY") + Text(aboutOpen ? " −" : " +").foregroundColor(Ink.dim))
          .bill(11, 500, spacing: 0.38, lineHeight: 1.3, color: Ink.ink2, pad: true)
          .padding(.bottom, 14)
          .frame(maxWidth: .infinity)
          .contentShape(Rectangle())
      }
      .buttonStyle(.plain)
      if aboutOpen {
        Text(ABOUT).font(Face.bodoni(14)).lineSpacing(Face.leading(Face.ui(14), 1.6)).foregroundColor(Ink.ink2)
          .multilineTextAlignment(.leading)
          .frame(maxWidth: 60 * Face.ch(Face.ui(14)), alignment: .leading)
          .frame(maxWidth: .infinity, alignment: .leading)
      }
    }
  }

  /// news in view: a door with news begins to show it once most of it is below the band of the head; the act on the
  /// stage is brought into view as the programme opens, if it is below the fold (ui.js openMenu, watchDoors)
  private func watch(_ frames: [Int: CGRect], _ h: CGFloat, _ proxy: ScrollViewProxy) {
    guard bill.page == .doors else { return }
    if !centred, let cur = bill.doors.firstIndex(where: { $0.cur }), let f = frames[cur] {
      centred = true
      if f.maxY > h - 8 { DispatchQueue.main.async { proxy.scrollTo(DoorID(ci: cur), anchor: .center) }; return }
    }
    let top = game.safe.top + 56
    let seen = bill.waiting.filter { ci in
      guard let f = frames[ci], f.height > 0 else { return false }
      return (min(f.maxY, h) - max(f.minY, top)) / f.height >= 0.6
    }
    if !seen.isEmpty { bill.inView(seen) }
  }

  // ---------- an act ----------
  private func actPage(_ ci: Int) -> some View {
    let chp = CHAPTERS[ci], p = game.progress, info = game.stage.actInfo(ci, p), levels = game.stage.levels
    return VStack(spacing: 2) {
      VStack(spacing: 8) {
        Text(("Act " + ACT_WORDS[ci]).uppercased()).bill(10, 500, spacing: 0.44, lineHeight: 1, color: Ink.dim, pad: true)
        Text(chp.name).bill(31, italic: true, lineHeight: 1.1)
        if !chp.diary.isEmpty {
          Text(chp.diary).bill(16, italic: true, lineHeight: 1.4, color: Ink.diary)
            .frame(maxWidth: 32 * Face.ch(Face.ui(16, italic: true))).padding(.horizontal, 4).padding(.top, 2)
        }
        Text(info.done > 0 ? "\(info.done) of \(info.n) done" : doneText(0, info.n))
          .font(Face.mono(10, medium: true)).tracking(1.4).foregroundColor(Ink.dim)
      }
      .padding(.bottom, 14)
      LinkButton(title: bill.notes ? "Hide notes" : "Show notes") { bill.toggleNotes(p) }
        .accessibilityAddTraits(bill.notes ? .isSelected : [])
        .padding(.bottom, 14)
      if bill.notes {
        VStack(alignment: .leading, spacing: 2) {
          (Text("New: ").font(Face.bodoni(13, 500)).foregroundColor(Ink.ink) + Text(chp.nu))
          (Text("Highlights: ").font(Face.bodoni(13, 500)).foregroundColor(Ink.ink) + Text(chp.feat))
        }
        .font(Face.bodoni(13)).lineSpacing(Face.leading(Face.ui(13), 1.55)).foregroundColor(Ink.ink2)
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(.horizontal, 4).padding(.bottom, 12)
      }
      VStack(spacing: 0) {
        Rectangle().fill(Color(hex: 0x141414)).frame(height: 1)
        ForEach(info.mine, id: \.self) { li in
          LevelRow(n: li + 1, lv: levels[li], best: p.best[levels[li]["id"].str ?? ""], current: li == game.stage.idx,
                   notes: bill.notes) {
            // a level opens from its row as it stands on the page (not from one a swipe has just turned away)
            if Date().timeIntervalSince(bill.swipedAt) < 0.35 { return }
            game.play(li)
          }
        }
      }
      HStack(spacing: 10) {
        if ci > 0 {
          LinkButton(title: "‹ Act " + ACT_WORDS[ci - 1]) { bill.show(.act(ci - 1)) }
            .accessibilityLabel("Act " + ACT_WORDS[ci - 1] + ", " + CHAPTERS[ci - 1].name)
        }
        Spacer(minLength: 0)
        if ci < CHAPTERS.count - 1 {
          LinkButton(title: "Act " + ACT_WORDS[ci + 1] + " ›") { bill.show(.act(ci + 1)) }
            .accessibilityLabel("Act " + ACT_WORDS[ci + 1] + ", " + CHAPTERS[ci + 1].name)
        }
      }
      .padding(.top, 24)
    }
    .padding(.top, 34)
    .contentShape(Rectangle())
    // a swipe across an act turns to the next act or the one before, as a page is turned
    .simultaneousGesture(
      DragGesture(minimumDistance: 10)
        .onChanged { v in
          if abs(v.translation.width) > 10 && abs(v.translation.width) > abs(v.translation.height) { bill.swipedAt = Date() }
        }
        .onEnded { v in
          let dx = v.translation.width, dy = v.translation.height
          if abs(dx) < 60 || abs(dx) < abs(dy) * 1.6 { return }
          let k = ci + (dx < 0 ? 1 : -1)
          guard k >= 0 && k < CHAPTERS.count else { return }
          bill.swipedAt = Date()
          bill.show(.act(k))
        })
  }

  // ---------- the cast and the props ----------
  private var propsPage: some View {
    let tiles = bill.legend(game.stage, scale), names = Stage.legend
    return VStack(spacing: 14) {
      ProgHeading(title: "Dramatis Personae & Props")
      RULE.font(Face.bodoni(13)).lineSpacing(Face.leading(Face.ui(13), 1.55)).foregroundColor(Ink.ink2)
        .frame(maxWidth: .infinity, alignment: .leading)
      LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 8), count: 4), spacing: 10) {
        ForEach(0..<min(tiles.count, names.count), id: \.self) { i in
          VStack(spacing: 4) {
            Image(decorative: tiles[i], scale: scale).resizable().aspectRatio(1, contentMode: .fit)
              .frame(maxWidth: 84)
              .overlay(Rectangle().strokeBorder(Color(hex: 0x161616), lineWidth: 1))
            (Text(names[i].name.uppercased()) + Text("\n" + names[i].what.uppercased()).foregroundColor(Ink.dim))
              .font(Face.mono(9, medium: true)).tracking(0.72).lineSpacing(9 * 0.3)
              .foregroundColor(Ink.ink2).multilineTextAlignment(.center)
          }
          .accessibilityElement(children: .ignore)
          .accessibilityLabel(names[i].name + ": " + names[i].what)
        }
      }
    }
    .padding(.top, 40)
  }

  // ---------- the acknowledgements ----------
  /// what the play has from others, and their notices, each licence folded (Notices.swift)
  private var noticesPage: some View {
    VStack(alignment: .leading, spacing: 14) {
      ProgHeading(title: "Acknowledgements")
      Text(THANKS).font(Face.bodoni(13)).lineSpacing(Face.leading(Face.ui(13), 1.55)).foregroundColor(Ink.ink2)
        .frame(maxWidth: .infinity, alignment: .leading)
      VStack(alignment: .leading, spacing: 30) {
        ForEach(Notice.all.indices, id: \.self) { i in
          NoticeView(notice: Notice.all[i], paras: Notice.paragraphs[i], open: game.demo.unfold)
        }
      }
      .padding(.top, 18)
    }
    .padding(.top, 40)
  }

  /// reset asks twice: a second tap within three seconds forgets what was won
  private func reset() {
    if let t = resetArmed, Date().timeIntervalSince(t) < 3 {
      game.resetProgress()
      resetArmed = nil
      resetWord = "Progress reset"
      DispatchQueue.main.asyncAfter(deadline: .now() + 1.6) { resetWord = "Reset progress" }
    } else {
      let now = Date()
      resetArmed = now
      resetWord = "Tap again to reset"
      DispatchQueue.main.asyncAfter(deadline: .now() + 3.1) {
        if let t = resetArmed, t == now { resetWord = "Reset progress"; resetArmed = nil }
      }
    }
  }
}

/// a notice of the acknowledgements: its name, what the play has from it, whose the work is, and at a tap the whole
/// notice (the lines of whose the work is are in it too)
struct NoticeView: View {
  let notice: Notice
  let paras: [NoticePara]
  @State private var open: Bool

  init(notice: Notice, paras: [NoticePara], open: Bool) {
    self.notice = notice
    self.paras = paras
    _open = State(initialValue: open)
  }

  var body: some View {
    VStack(alignment: .leading, spacing: 6) {
      Button { open.toggle() } label: {
        HStack(alignment: .firstTextBaseline, spacing: 12) {
          Text(notice.name.uppercased()).font(Face.mono(10, medium: true)).tracking(1.4).foregroundColor(Ink.ink)
          Spacer(minLength: 0)
          Text(open ? "LICENCE −" : "LICENCE +").font(Face.mono(10, medium: true)).tracking(1.4)
            .foregroundColor(Ink.dim)
        }
        .frame(minHeight: 30)
        .contentShape(Rectangle())
      }
      .buttonStyle(.plain)
      .accessibilityLabel(notice.name + ", its licence")
      .accessibilityValue(open ? "shown" : "folded")
      Text(notice.use).font(Face.bodoni(13, italic: true)).foregroundColor(Ink.warm)
        .frame(maxWidth: .infinity, alignment: .leading)
      VStack(alignment: .leading, spacing: 10) {
        ForEach(Array(shown.enumerated()), id: \.offset) { _, p in para(p) }
      }
      .padding(.top, 6)
    }
  }

  /// folded, the lines of whose the work is; open, all of it
  private var shown: [NoticePara] { open ? paras : paras.filter(\.isCopyright) }

  private static let leading = Face.leading(Face.monoUI(10), 1.6)

  @ViewBuilder private func para(_ p: NoticePara) -> some View {
    switch p {
    case .rule:
      Rectangle().fill(Ink.line).frame(height: 1).padding(.vertical, 6)
    case .head(let s):
      small(s, medium: true).foregroundColor(Ink.ink).padding(.top, 6)
    case .text(let s):
      small(s).foregroundColor(Ink.ink2)
    case .item(let m, let s):
      HStack(alignment: .firstTextBaseline, spacing: 8) {
        Text(m).font(Face.mono(10)).frame(width: 20, alignment: .trailing)
        small(s)
      }
      .foregroundColor(Ink.ink2)
    }
  }

  private func small(_ s: String, medium: Bool = false) -> some View {
    Text(s).font(Face.mono(10, medium: medium)).lineSpacing(NoticeView.leading)
      .fixedSize(horizontal: false, vertical: true)
      .frame(maxWidth: .infinity, alignment: .leading)
  }
}

/// the opening of the acknowledgements
private let THANKS = "The play is set in two typefaces and stands on the work of others: the sums of its stage are "
  + "V8’s, its sounds are Chromium’s. Their notices follow, as their licences ask."

/// the rule of the props page: what the colours and the shapes say
private let RULE: Text = Text("Red").font(Face.bodoni(13, 500)).foregroundColor(Ink.ink) + Text(" — cut it. ")
  + Text("Grey").font(Face.bodoni(13, 500)).foregroundColor(Ink.ink) + Text(" — hands off: only a mechanism can cut it. ")
  + Text("A white ring").font(Face.bodoni(13, 500)).foregroundColor(Ink.ink) + Text(" — take hold and lead: it stays where you leave it. ")
  + Text("Gold").font(Face.bodoni(13, 500)).foregroundColor(Color(hex: 0xe3b04b)) + Text(" — pull back and let go: it throws. The shape tells you how a thing will behave.")

private let ABOUT = "Ten acts of twelve levels. Each act brings something new: first it shows it plainly, then sets it against what came before, and it ends with trials. The “window” is how long you have for a precise cut — measured by a physics simulation on the very engine the game runs on. Every thread has its own note and every act its own key: the right solution sounds like a short phrase, and a whole act adds up to one melody. In red under each act’s name is a page from the puppeteer’s diary — his answer to every escape you make."
