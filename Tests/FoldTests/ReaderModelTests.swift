import AppKit
import XCTest
import FoldCore

final class ReaderModelTests: XCTestCase {
  private let first = SampleText.document(sentences: 12)
  private let second = SampleText.document(sentences: 20)

  private func reversed(_ document: Document) -> Ranking {
    Ranking(order: Array((0..<document.sentences.count).reversed()))
  }

  /// A job that blocks for `slow` documents until `gate` is signalled and answers at once for any other.
  private func model(slow: Document, gate: DispatchSemaphore) -> ReaderModel {
    let slowCount = slow.sentences.count
    return ReaderModel { [self] document, _ in
      if document.sentences.count == slowCount { gate.wait() }
      return reversed(document)
    }
  }

  private func waitUntilSettled(_ model: ReaderModel) {
    if model.isSettled { return }
    let settled = expectation(description: "settled")
    model.onSettled = { settled.fulfill() }
    wait(for: [settled], timeout: 10)
    model.onSettled = nil
  }

  func testRankingReplacesTheLeadRanking() {
    let model = ReaderModel { [self] document, _ in reversed(document) }
    model.show(first, title: nil, source: .text)
    XCTAssertFalse(model.rankingReady)
    XCTAssertEqual(model.fold?.ranking, Ranker.leadRanking(first))
    waitUntilSettled(model)
    XCTAssertTrue(model.rankingReady)
    XCTAssertEqual(model.fold?.ranking, reversed(first))
    XCTAssertEqual(model.rankingRevision, 1)
  }

  func testStaleRankingForAnOlderDocumentIsDropped() {
    let gate = DispatchSemaphore(value: 0)
    let model = model(slow: first, gate: gate)
    model.show(first, title: nil, source: .text)
    model.show(second, title: nil, source: .text)
    waitUntilSettled(model)
    XCTAssertEqual(model.rankingRevision, 1)
    gate.signal()
    spinMainLoop(for: 0.4)
    XCTAssertEqual(model.document?.sentences.count, second.sentences.count)
    XCTAssertEqual(model.fold?.ranking, reversed(second))
    XCTAssertEqual(model.rankingRevision, 1, "the late ranking of the first document must not be applied")
  }

  func testRankingArrivingAfterClearIsDropped() {
    let gate = DispatchSemaphore(value: 0)
    let model = model(slow: first, gate: gate)
    model.show(first, title: nil, source: .text)
    model.clear()
    gate.signal()
    spinMainLoop(for: 0.4)
    XCTAssertTrue(model.isEmpty)
    XCTAssertNil(model.document)
    XCTAssertEqual(model.rankingRevision, 0)
  }

  func testRankingArrivingAfterAFailureIsDropped() {
    let gate = DispatchSemaphore(value: 0)
    let model = model(slow: first, gate: gate)
    model.show(first, title: nil, source: .text)
    model.fail(message: "Nope.", suggestion: "Try again.")
    gate.signal()
    spinMainLoop(for: 0.4)
    guard case .failed(let message, _) = model.state else { return XCTFail("state is \(model.state)") }
    XCTAssertEqual(message, "Nope.")
    XCTAssertEqual(model.rankingRevision, 0)
  }

  func testRankingArrivingAfterFetchingStartsIsDropped() {
    let gate = DispatchSemaphore(value: 0)
    let model = model(slow: first, gate: gate)
    model.show(first, title: nil, source: .text)
    model.fetching(host: "example.com", source: .web(URL(string: "https://example.com")!))
    gate.signal()
    spinMainLoop(for: 0.4)
    guard case .fetching = model.state else { return XCTFail("state is \(model.state)") }
    XCTAssertEqual(model.rankingRevision, 0)
  }

  func testPinsSurviveTheRankingLanding() {
    let gate = DispatchSemaphore(value: 0)
    let model = model(slow: first, gate: gate)
    model.show(first, title: nil, source: .text)
    model.pinned = [3, 4]
    gate.signal()
    waitUntilSettled(model)
    XCTAssertEqual(model.fold?.pinned, [3, 4])
    XCTAssertEqual(model.fold?.ranking, reversed(first))
  }

  func testRestoringUnrankedContentRanksItAgain() {
    let gate = DispatchSemaphore(value: 0)
    let model = model(slow: first, gate: gate)
    model.show(first, title: nil, source: .text)
    let unranked = model.content
    model.clear()
    model.restore(unranked)
    gate.signal()
    gate.signal()
    waitUntilSettled(model)
    XCTAssertEqual(model.fold?.ranking, reversed(first))
    XCTAssertEqual(model.rankingRevision, 1, "only the restored ranking may land")
  }

  func testProgressIsPublishedPerWholePercentAndStopsAtReady() {
    let proceed = DispatchSemaphore(value: 0)
    let model = ReaderModel { [self] document, progress in
      progress(0.004)
      progress(0.42)
      progress(0.425)
      proceed.wait()
      return reversed(document)
    }
    var published: [Double] = []
    model.onProgress = { published.append(model.rankingProgress) }
    model.show(first, title: nil, source: .text)
    let expectation = expectation(description: "progress")
    DispatchQueue.main.asyncAfter(deadline: .now() + 0.3) { expectation.fulfill() }
    wait(for: [expectation], timeout: 5)
    XCTAssertEqual(published, [0.42])
    XCTAssertFalse(model.rankingReady)
    proceed.signal()
    waitUntilSettled(model)
    XCTAssertEqual(model.rankingProgress, 1)
    XCTAssertEqual(published, [0.42])
  }

  func testProgressFromAStaleRankingIsIgnored() {
    let gate = DispatchSemaphore(value: 0)
    let slowCount = first.sentences.count
    let model = ReaderModel { [self] document, progress in
      if document.sentences.count == slowCount {
        gate.wait()
        progress(0.8)
      }
      return reversed(document)
    }
    model.show(first, title: nil, source: .text)
    model.show(second, title: nil, source: .text)
    waitUntilSettled(model)
    var published = 0
    model.onProgress = { published += 1 }
    gate.signal()
    spinMainLoop(for: 0.4)
    XCTAssertEqual(published, 0)
  }
}
