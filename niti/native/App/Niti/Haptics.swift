// Haptics.swift — the stage's short vibrations (ui.js buzz: navigator.vibrate(ms) or a pattern [on, off, on]) as taps
// of the Taptic Engine: the longer the buzz, the firmer the tap; a pattern is two taps.

import UIKit

final class Haptics {
  private let light = UIImpactFeedbackGenerator(style: .light)
  private let medium = UIImpactFeedbackGenerator(style: .medium)

  func buzz(_ ms: [Int]) {
    guard let first = ms.first, first > 0 else { return }
    tap(first)
    if ms.count >= 3 {
      let gap = Double(first + ms[1]) / 1000, second = ms[2]
      DispatchQueue.main.asyncAfter(deadline: .now() + gap) { [weak self] in self?.tap(second) }
    }
  }
  private func tap(_ ms: Int) {
    let k = CGFloat(min(1, max(0.3, Double(ms) / 24)))
    if ms >= 14 { medium.impactOccurred(intensity: k) } else { light.impactOccurred(intensity: k) }
  }
}
