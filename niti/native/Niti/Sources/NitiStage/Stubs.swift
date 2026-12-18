// Stubs.swift — the drawing functions of ui.js's render() not ported yet. Each one leaves this file as it is ported
// (into the file of its part of the stage); when the file is empty, it goes.

import Foundation
import NitiCore
import NitiDraw

extension Stage {
  func drawPullHand(_ u: Double, _ x: Double) { guard on("drawPullHand") else { return } }
  func drawMoverTracks() { guard on("drawMoverTracks") else { return } }
  func drawRigs(_ t: Double) { guard on("drawRigs") else { return } }
  func drawWater(_ t: Double) { guard on("drawWater") else { return } }
  func drawWings() { guard on("drawWings") else { return } }
  func drawFans(_ t: Double, _ snap: Snap?) { guard on("drawFans") else { return } }
  func drawHandsFront(_ t: Double) { guard on("drawHandsFront") else { return } }
  func drawHarps(_ t: Double, _ snap: Snap?) { guard on("drawHarps") else { return } }
  func drawHandles(_ snap: Snap?) { guard on("drawHandles") else { return } }
  func drawCannons(_ t: Double, _ snap: Snap?) { guard on("drawCannons") else { return } }
  func drawHoops(_ t: Double, _ front: Bool, _ snap: Snap?, _ ghost: Bool) { guard on("drawHoops") else { return } }
  func drawPalms(_ snap: Snap?) { guard on("drawPalms") else { return } }
  func drawReach(_ x: Double, _ y: Double, _ curl: Double, _ t: Double) { guard on("drawReach") else { return } }
  func drawLesson(_ t: Double) { guard on("drawLesson") else { return } }
  func drawCurtain(_ t: Double) {
    guard on("drawCurtain") else { return }
    drapeWant = nil
  }
}
