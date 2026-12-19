// App.swift — The Last Thread for iOS: one black screen, the stage on it and the page over the stage. The stage is
// NitiStage (the play of niti/src/ui.js, in Swift); the page is Overlay.swift and Programme.swift. Everything is laid
// out on the whole screen, as the web page is (viewport-fit=cover); the safe area comes from the window (game.safe).

import SwiftUI

@main
struct NitiApp: App {
  @StateObject private var game = Game()
  var body: some Scene {
    WindowGroup {
      Theatre(game: game)
    }
  }
}

struct Theatre: View {
  @ObservedObject var game: Game
  @Environment(\.scenePhase) private var phase
  var body: some View {
    GeometryReader { geo in
      let w = geo.size.width, h = geo.size.height
      // a phone narrower than 381 points takes the smaller type of the page (its @media (max-width: 380px))
      let narrow = w <= 380
      ZStack {
        Ink.void
        StageView(game: game)
        Hud(game: game, narrow: narrow)
        Foot(game: game, narrow: narrow, width: w)
        ActWords(game: game, height: h)
        if let r = game.result {
          ResultCard(game: game, words: r, width: w).id(game.resultSerial)
        }
        if game.menuOpen {
          Programme(game: game, width: w).modifier(Rise(duration: 0.35))
        }
      }
      .frame(width: w, height: h)
      .ignoresSafeArea()
    }
    .ignoresSafeArea()
    .background(Ink.void)
    .preferredColorScheme(.dark)
    .statusBarHidden(true)
    .persistentSystemOverlays(.hidden)
    .defersSystemGestures(on: .all)
    .onChange(of: phase) { p in game.setHidden(p != .active) }
  }
}
