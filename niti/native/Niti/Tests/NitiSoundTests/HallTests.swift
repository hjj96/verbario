import XCTest
@testable import NitiSound

final class HallTests: XCTestCase {
  func testSilenceWithNothingConnected() {
    let hall = Hall(sampleRate: 48000)
    let (l, r) = hall.render(seconds: 0.01)
    XCTAssertEqual(l.count, 480)
    XCTAssertTrue(l.allSatisfy { $0 == 0 } && r.allSatisfy { $0 == 0 })
  }
}
