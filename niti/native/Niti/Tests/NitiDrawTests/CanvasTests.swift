// NitiDrawTests: the canvas draws what a browser's canvas draws. The test card (Resources/card-basic.json) is drawn by
// Chromium (Resources/card-basic-web.png: `node native/tools/cardshot.js card-basic.json card-basic-web.png`) and here,
// by Core Graphics on Apple and by Cairo on Linux; the two must differ only along antialiased edges.

import Foundation
import NitiCore
import NitiDraw
import XCTest
#if os(Linux)
import NitiCairo
#endif

final class CanvasTests: XCTestCase {
  func testCardMatchesTheBrowser() throws {
    let opsURL = try XCTUnwrap(Bundle.module.url(forResource: "card-basic", withExtension: "json"))
    let refURL = try XCTUnwrap(Bundle.module.url(forResource: "card-basic-web", withExtension: "png"))
    let ops = try J.parse(String(contentsOf: opsURL, encoding: .utf8))
    #if os(Linux)
    let c = CairoCanvas(width: 800, height: 600)
    let ref = try XCTUnwrap(CairoCanvas(png: refURL.path))
    #else
    let c = CGCanvas(width: 800, height: 600)
    let ref = try XCTUnwrap(CGCanvas(png: refURL.path))
    #endif
    CanvasScript.run(c, ops.items)
    let d = FrameDiff(ref.rgba(), c.rgba(), width: 800, height: 600, picture: false)
    print("card: " + d.summary)
    XCTAssertLessThan(d.mean, 1.5, d.summary)
    XCTAssertLessThan(d.blurredOver24, 0.001, d.summary)
  }

  /// the canvas rules for where an arc goes, against what Chromium draws (see the card): the start into [0, 2π),
  /// a whole turn at most, the end on the side the direction asks for
  func testArcAngles() {
    let tau = 2 * Double.pi
    func near(_ a: (Double, Double), _ b: (Double, Double)) -> Bool { abs(a.0 - b.0) < 1e-12 && abs(a.1 - b.1) < 1e-12 }
    XCTAssertTrue(near(Canvas.arcAngles(0, tau, false), (0, tau)))
    XCTAssertTrue(near(Canvas.arcAngles(0, 3 * tau, false), (0, tau)))
    XCTAssertTrue(near(Canvas.arcAngles(7.5, 1.2, false), (7.5 - tau, 1.2 + tau)))
    XCTAssertTrue(near(Canvas.arcAngles(2.5, -1.0, true), (2.5, -1.0)))
    XCTAssertTrue(near(Canvas.arcAngles(-1.0, 2.5, false), (-1.0 + tau, 2.5 + tau)))
  }

  func testCSSColours() {
    XCTAssertEqual(RGBA(css: "#ec2f26"), RGBA(236.0 / 255, 47.0 / 255, 38.0 / 255))
    XCTAssertEqual(RGBA(css: "rgba(227,176,75,0.5)"), RGBA(227.0 / 255, 176.0 / 255, 75.0 / 255, 0.5))
    XCTAssertEqual(RGBA(css: "rgb(255, 255, 255)"), RGBA(1, 1, 1))
    XCTAssertNil(RGBA(css: "rgba(1,2,3,nan)"))
    XCTAssertNil(RGBA(css: "nonsense"))
    let c = Canvas(width: 1, height: 1)
    c.fillStyle = "#ffffff"
    c.fillStyle = "rgba(1,2,3,nan)"
    if case .color(let k) = c.fillStyle { XCTAssertEqual(k, RGBA(1, 1, 1)) } else { XCTFail("a colour that is none changed the style") }
  }
}
