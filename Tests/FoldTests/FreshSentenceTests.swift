import AppKit
import XCTest
import FoldCore

final class FreshSentenceTests: XCTestCase {
  private let document = SampleText.document(sentences: 40)
  private let size = CGSize(width: 420, height: 260)

  private func makeView(model: ReaderModel) -> FoldView {
    let view = FoldView(model: model, frame: NSRect(origin: .zero, size: size))
    view.usesInjectedClock = true
    view.clock = { 5 }
    return view
  }

  private func waitUntilSettled(_ model: ReaderModel) {
    let settled = expectation(description: "settled")
    model.onSettled = { settled.fulfill() }
    wait(for: [settled], timeout: 10)
  }

  func testSentencesThatReplaceTheLeadRankingFadeInAsFresh() throws {
    try XCTSkipIf(NSWorkspace.shared.accessibilityDisplayShouldReduceMotion, "Reduce Motion is on")
    let gate = DispatchSemaphore(value: 0)
    let reversed = Ranking(order: Array((0..<document.sentences.count).reversed()))
    let model = ReaderModel { _, _ in
      gate.wait()
      return reversed
    }
    let view = makeView(model: model)
    model.show(document, title: nil, source: .text)
    let provisional = try XCTUnwrap(view.currentLayout())
    XCTAssertTrue(view.fresh.isEmpty, "the first layout of a document is not an arrival")
    XCTAssertLessThan(provisional.k, document.sentences.count)

    gate.signal()
    waitUntilSettled(model)
    let final = try XCTUnwrap(view.currentLayout())
    let arrived = Set(final.visible).subtracting(provisional.visible)
    XCTAssertFalse(arrived.isEmpty, "the two rankings must differ for this test to mean anything")
    XCTAssertEqual(Set(view.fresh.keys), arrived)
    XCTAssertTrue(view.fresh.values.allSatisfy { $0 == 5 })
  }

  func testSentencesThatStayAreNotMarkedFresh() throws {
    try XCTSkipIf(NSWorkspace.shared.accessibilityDisplayShouldReduceMotion, "Reduce Motion is on")
    let model = ReaderModel { doc, _ in Ranker.leadRanking(doc) }
    let view = makeView(model: model)
    model.show(document, title: nil, source: .text)
    _ = view.currentLayout()
    waitUntilSettled(model)
    _ = view.currentLayout()
    XCTAssertTrue(view.fresh.isEmpty)
  }

  func testOpeningAnotherDocumentDoesNotMarkItFresh() throws {
    try XCTSkipIf(NSWorkspace.shared.accessibilityDisplayShouldReduceMotion, "Reduce Motion is on")
    let model = ReaderModel { document, _ in Ranker.leadRanking(document) }
    let view = makeView(model: model)
    model.show(document, title: nil, source: .text)
    _ = view.currentLayout()
    waitUntilSettled(model)
    model.show(SampleText.document(sentences: 25), title: nil, source: .text)
    _ = view.currentLayout()
    XCTAssertTrue(view.fresh.isEmpty)
  }

  func testFooterReadsProgressWhileRankingAndSettlesWhenDone() throws {
    let gate = DispatchSemaphore(value: 0)
    let model = ReaderModel { document, progress in
      progress(0.42)
      gate.wait()
      return Ranker.leadRanking(document)
    }
    let view = makeView(model: model)
    model.show(document, title: nil, source: .text)
    spinMainLoop(for: 0.3)
    let layout = try XCTUnwrap(view.currentLayout())
    XCTAssertTrue(view.footerText(for: layout).hasSuffix("reading 42%"), view.footerText(for: layout))
    gate.signal()
    waitUntilSettled(model)
    XCTAssertFalse(view.footerText(for: layout).contains("reading"))
  }
}
