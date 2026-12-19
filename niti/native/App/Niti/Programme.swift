// Programme.swift — the programme of the play, for now as a plain list: the cover, the puppets set free, each act with
// its levels (a tap plays one), and the settings (sound, the last-try ghost, reset). The programme of the web build,
// with its doors and the act pages, the cast and the props, comes next (it is drawn by ui.js's own canvas functions).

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

/// a level in the programme: its number, its name and its best sparks (the page's .lvl)
struct LevelRow: View {
  let n: Int
  let name: String
  let best: Int?
  let of: Int
  let current: Bool
  let action: () -> Void
  var body: some View {
    Button(action: action) {
      HStack(alignment: .firstTextBaseline, spacing: 14) {
        Text((n < 10 ? "0" : "") + String(n))
          .font(Face.mono(11, medium: true)).tracking(1.1)
          .foregroundColor(current ? Ink.thread : Ink.dim)
          .frame(width: 34, alignment: .leading)
        Text(name.uppercased()).font(Face.bodoni(14)).tracking(2.8).lineLimit(1).truncationMode(.tail)
          .foregroundColor(Ink.ink)
          .frame(maxWidth: .infinity, alignment: .leading)
        if best != nil { Sparks(got: best ?? 0, of: of, size: 10, gap: 5) }
      }
      .padding(.vertical, 11)
      .padding(.horizontal, 4)
      .contentShape(Rectangle())
    }
    .buttonStyle(.plain)
    .overlay(alignment: .bottom) { Rectangle().fill(Color(hex: 0x141414)).frame(height: 1) }
  }
}

struct Programme: View {
  @ObservedObject var game: Game
  let width: CGFloat
  @State private var resetArmed: Date? = nil
  @State private var resetWord = "Reset progress"

  var body: some View {
    let levels = game.stage.levels, p = game.progress
    let fc = game.stage.freeCount(p)
    ZStack(alignment: .topTrailing) {
      Ink.void
      ScrollView {
        VStack(spacing: 44) {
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
            Text("\(fc.free) of \(fc.total) set free").font(Face.mono(10, medium: true)).tracking(1.4)
              .foregroundColor(Ink.ink2).padding(.top, 16)
          }
          .padding(.top, 34)
          ForEach(0..<CHAPTERS.count, id: \.self) { ci in
            let info = game.stage.actInfo(ci, p)
            VStack(spacing: 0) {
              VStack(spacing: 8) {
                Text(("Act " + ACT_WORDS[ci]).uppercased()).bill(10, 500, spacing: 0.44, lineHeight: 1, color: Ink.dim, pad: true)
                Text(CHAPTERS[ci].name).bill(31, italic: true, lineHeight: 1.1)
                Text(info.done > 0 ? "\(info.done) of \(info.n)" : "\(info.n) " + (info.n == 1 ? "level" : "levels"))
                  .font(Face.mono(10, medium: true)).tracking(1.4).foregroundColor(Ink.dim)
              }
              .padding(.bottom, 14)
              Rectangle().fill(Color(hex: 0x141414)).frame(height: 1)
              ForEach(info.mine, id: \.self) { li in
                let lv = levels[li]
                LevelRow(n: li + 1, name: lv["name"].str ?? "", best: p.best[lv["id"].str ?? ""],
                         of: lv["sparks"].items.count, current: li == game.stage.idx) { game.play(li) }
              }
            }
          }
          VStack(spacing: 10) {
            LinkButton(title: p.muted ? "Sound: off" : "Sound: on") { game.setMuted(!p.muted); game.objectWillChange.send() }
            LinkButton(title: p.ghost ? "Last-try ghost: on" : "Last-try ghost: off") { game.setGhost(!p.ghost); game.objectWillChange.send() }
            LinkButton(title: resetWord) { reset() }
          }
          .padding(.bottom, 32)
        }
        .frame(maxWidth: 560)
        .padding(.top, game.safe.top + 10 + 44)
        .padding(.bottom, game.safe.bottom + 32)
        .padding(.leading, max(16, game.safe.leading))
        .padding(.trailing, max(16, game.safe.trailing))
        .frame(maxWidth: .infinity)
      }
      // the band at the top, over the close button's row and 18 points below it, fading out there: what scrolls under
      // it can be neither seen nor tapped
      let band = game.safe.top + 10 + 44 + 18
      LinearGradient(stops: [.init(color: Ink.void, location: 0), .init(color: Ink.void, location: (band - 18) / band),
                             .init(color: Ink.void.opacity(0), location: 1)], startPoint: .top, endPoint: .bottom)
        .frame(height: band)
        .frame(maxWidth: .infinity)
        .contentShape(Rectangle())
      IconButton(label: "Close the programme", action: game.closeMenu) { CloseIcon().foregroundColor(Ink.ink2) }
        .padding(.top, game.safe.top + 10)
        .padding(.trailing, max(16, game.safe.trailing))
    }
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
