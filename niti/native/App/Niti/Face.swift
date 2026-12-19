// Face.swift — the type and the colours of the bill (niti/src/template.html, :root): Bodoni Moda, a variable Didone,
// at the weight the page asks for and at the optical size of its size in points (font-optical-sizing: auto); IBM Plex
// Mono; and the palette. CSS letter-spacing in em is `tracking` in points (em × size); where the page pads the left of
// spaced capitals by as much, `pad` does too.

import CoreText
import SwiftUI
import UIKit

enum Ink {
  static let void = Color.black
  static let ink = Color.white
  static let ink2 = Color(hex: 0xb0b0b0)
  static let dim = Color(hex: 0x8a8a8a)
  static let line = Color(hex: 0x262626)
  static let thread = Color(hex: 0xec2f26)
  static let warm = Color(hex: 0xb3aca3)
  static let diary = Color(hex: 0xd8483d)
  static let starOff = Color(hex: 0x333333)
}

extension Color {
  init(hex: UInt32, alpha: Double = 1) {
    self.init(.sRGB, red: Double((hex >> 16) & 255) / 255, green: Double((hex >> 8) & 255) / 255,
              blue: Double(hex & 255) / 255, opacity: alpha)
  }
}

enum Face {
  private static var cache: [String: UIFont] = [:]

  /// Bodoni Moda at a size (points) and a weight (400–900), upright or italic; its optical size is its size
  static func ui(_ size: CGFloat, _ weight: CGFloat = 400, italic: Bool = false) -> UIFont {
    let key = "\(size)/\(weight)/\(italic)"
    if let f = cache[key] { return f }
    let name = italic ? "BodoniModa-Italic" : "BodoniModa-Regular"
    let axes: [NSNumber: NSNumber] = [
      NSNumber(value: 0x7767_6874): NSNumber(value: Double(weight)),                // wght
      NSNumber(value: 0x6F70_737A): NSNumber(value: Double(min(96, max(6, size)))),  // opsz
    ]
    let variation = UIFontDescriptor.AttributeName(rawValue: kCTFontVariationAttribute as String)
    let d = UIFontDescriptor(fontAttributes: [.name: name, variation: axes])
    var f = UIFont(descriptor: d, size: size)
    // the phone's own Bodoni stands in if the face is missing (as the page's font list has it)
    if !f.fontName.hasPrefix("BodoniModa") {
      f = UIFont(name: italic ? "BodoniSvtyTwoITCTT-BookIta" : "BodoniSvtyTwoITCTT-Book", size: size) ?? .systemFont(ofSize: size)
    }
    cache[key] = f
    return f
  }
  static func bodoni(_ size: CGFloat, _ weight: CGFloat = 400, italic: Bool = false) -> Font {
    Font(ui(size, weight, italic: italic) as CTFont)
  }
  static func mono(_ size: CGFloat, medium: Bool = false) -> Font {
    .custom(medium ? "IBMPlexMono-Medium" : "IBMPlexMono-Regular", fixedSize: size)
  }
  /// IBM Plex Mono as UIKit has it (for its line height)
  static func monoUI(_ size: CGFloat, medium: Bool = false) -> UIFont {
    UIFont(name: medium ? "IBMPlexMono-Medium" : "IBMPlexMono-Regular", size: size)
      ?? .monospacedSystemFont(ofSize: size, weight: medium ? .medium : .regular)
  }
  /// the CSS `ch` of a face: the width of its "0"
  static func ch(_ f: UIFont) -> CGFloat {
    ("0" as NSString).size(withAttributes: [.font: f]).width
  }
  /// the space between lines for a CSS line-height (a multiple of the size)
  static func leading(_ f: UIFont, _ lineHeight: CGFloat) -> CGFloat {
    max(0, f.pointSize * lineHeight - f.lineHeight)
  }
}

/// a line of the bill set in Bodoni: size, weight, style, letter-spacing (em), line-height, colour and case, as CSS
struct Bill: ViewModifier {
  let size: CGFloat
  var weight: CGFloat = 400
  var italic = false
  var spacing: CGFloat = 0
  var lineHeight: CGFloat = 1.2
  var color: Color = Ink.ink
  /// the page pads the left of spaced capitals by their spacing, so that they stay centred
  var pad = false
  func body(content: Content) -> some View {
    let f = Face.ui(size, weight, italic: italic)
    return content
      .font(Font(f as CTFont))
      .tracking(spacing * size)
      .lineSpacing(Face.leading(f, lineHeight))
      .foregroundColor(color)
      .padding(.leading, pad ? spacing * size : 0)
      .multilineTextAlignment(.center)
  }
}

extension View {
  func bill(_ size: CGFloat, _ weight: CGFloat = 400, italic: Bool = false, spacing: CGFloat = 0, lineHeight: CGFloat = 1.2,
            color: Color = Ink.ink, pad: Bool = false) -> some View {
    modifier(Bill(size: size, weight: weight, italic: italic, spacing: spacing, lineHeight: lineHeight, color: color, pad: pad))
  }
}
