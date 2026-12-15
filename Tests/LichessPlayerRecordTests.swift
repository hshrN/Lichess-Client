import Foundation
import XCTest
@testable import Lichess_Board

final class LichessPlayerRecordTests: XCTestCase {
  func testMalformedEmptyAndNonPlayerRecordsAreNotChallengeTargets() {
    for line in ["", "  ", "{", "[]", "{}", #"{"rating":1500}"#, #"{"id":"  ","name":""}"#] {
      let record = Data(line.utf8)
      XCTAssertThrowsError(try LichessPlayerParser.parseBotPlayer(from: record), line)
      XCTAssertThrowsError(try LichessPlayerParser.parseFollowedPlayer(from: record), line)
    }
  }

  func testDisplayOnlyRecordsGetStableIdentifiersAcrossRefreshes() throws {
    let record = Data(#"{"username":"KnightRider"}"#.utf8)
    for _ in 0..<2 {
      let bot = try LichessPlayerParser.parseBotPlayer(from: record)
      let followed = try LichessPlayerParser.parseFollowedPlayer(from: record)
      XCTAssertEqual(bot.id, "knightrider")
      XCTAssertEqual(followed.id, "knightrider")
      XCTAssertEqual(bot.username, "KnightRider")
      XCTAssertEqual(followed.username, "KnightRider")
    }
  }

  func testIdOnlyRecordRemainsUsable() throws {
    let record = Data(#"{"id":"quietknight"}"#.utf8)
    XCTAssertEqual(try LichessPlayerParser.parseBotPlayer(from: record).username, "quietknight")
    XCTAssertEqual(try LichessPlayerParser.parseFollowedPlayer(from: record).id, "quietknight")
  }
}
