import XCTest

final class FooterTextTests: XCTestCase {
  func testPartialView() {
    XCTAssertEqual(FooterText.summary(shown: 12, of: 52, readingProgress: nil), "12 of 52 \u{00B7} 23%")
  }

  func testPercentIsAtLeastOne() {
    XCTAssertEqual(FooterText.summary(shown: 1, of: 5000, readingProgress: nil), "1 of 5000 \u{00B7} 1%")
  }

  func testEverything() {
    XCTAssertEqual(FooterText.summary(shown: 52, of: 52, readingProgress: nil), "everything \u{00B7} 52 sentences")
    XCTAssertEqual(FooterText.summary(shown: 90, of: 52, readingProgress: nil), "everything \u{00B7} 52 sentences")
  }

  func testSingularSentence() {
    XCTAssertEqual(FooterText.summary(shown: 1, of: 1, readingProgress: nil), "everything \u{00B7} 1 sentence")
  }

  func testEmptyDocument() {
    XCTAssertEqual(FooterText.summary(shown: 0, of: 0, readingProgress: nil), "everything \u{00B7} 0 sentences")
  }

  func testLoadingBeforeAnyProgressReadsEllipsis() {
    XCTAssertEqual(FooterText.summary(shown: 3, of: 52, readingProgress: 0), "3 of 52 \u{00B7} 6% \u{00B7} reading\u{2026}")
    XCTAssertEqual(FooterText.summary(shown: 3, of: 52, readingProgress: 0.004), "3 of 52 \u{00B7} 6% \u{00B7} reading\u{2026}")
  }

  func testLoadingShowsPercent() {
    XCTAssertEqual(FooterText.summary(shown: 3, of: 52, readingProgress: 0.42), "3 of 52 \u{00B7} 6% \u{00B7} reading 42%")
    XCTAssertEqual(FooterText.summary(shown: 52, of: 52, readingProgress: 0.999), "everything \u{00B7} 52 sentences \u{00B7} reading 99%")
  }

  func testReadingProgressIsClamped() {
    XCTAssertEqual(FooterText.reading(-1), "reading\u{2026}")
    XCTAssertEqual(FooterText.reading(7), "reading 100%")
  }

  func testFoldedHint() {
    XCTAssertEqual(FooterText.folded(1), "1 sentence folded here \u{00B7} click to unfold")
    XCTAssertEqual(FooterText.folded(4), "4 sentences folded here \u{00B7} click to unfold")
  }

  func testACutSentenceSaysSoInsteadOfClaimingEverything() {
    XCTAssertEqual(FooterText.summary(shown: 1, of: 1, readingProgress: nil, cutShort: true), "cut short \u{00B7} widen the window")
  }
}
