import XCTest
@testable import Lichess_Board

final class ReconnectBackoffTests: XCTestCase {
  func testBackoffDoublesAndCapsAtThirtySeconds() {
    var backoff = ReconnectBackoff()

    XCTAssertEqual((0..<7).map { _ in backoff.nextDelay() }, [1, 2, 4, 8, 16, 30, 30])
  }

  func testResetReturnsToOneSecond() {
    var backoff = ReconnectBackoff()
    _ = backoff.nextDelay()
    _ = backoff.nextDelay()

    backoff.reset()

    XCTAssertEqual(backoff.nextDelay(), 1)
  }
}
