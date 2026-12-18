// Stubs.swift — what of ui.js's render() is not ported yet: the curtain between acts (drawCurtain). In the web build
// its cloth is stepped and drawn by WebGL on a canvas of its own over the stage (drawDrape2D where there is no WebGL);
// the app will draw it with Metal, beside the backdrop. Until then the stage asks for no drape. When it is ported,
// this file goes.

import Foundation
import NitiCore
import NitiDraw

extension Stage {
  func drawCurtain(_ t: Double) {
    guard on("drawCurtain") else { return }
    drapeWant = nil
  }
}
