import CoreGraphics
import XCTest
@testable import FoldCore

final class TextSelectionTests: XCTestCase {
  private func folded() throws -> (FoldLayoutResult, Document) {
    let doc = TextImporter.document(fromPasted: try Fixtures.text("sample.txt"))
    let engine = FoldLayoutEngine()
    engine.setDocument(doc.sentences)
    let fold = Fold(count: doc.sentences.count, ranking: Ranker.leadRanking(doc))
    let layout = engine.layout(fold: fold, size: CGSize(width: 620, height: 420), style: FoldLayoutStyle())
    return (layout, doc)
  }

  func testThePageTextHoldsEveryVisibleSentenceAndTheMarks() throws {
    let (layout, doc) = try folded()
    XCTAssertFalse(layout.marks.isEmpty, "the fixture must fold for this test to mean anything")
    for index in layout.visible { XCTAssertTrue(layout.text.contains(doc.sentences[index].text)) }
    XCTAssertEqual(layout.markRanges.count, layout.marks.count)
    for range in layout.markRanges { XCTAssertTrue((layout.text as NSString).substring(with: range).contains("\u{00B7}")) }
  }

  func testSelectingEverythingCopiesTheWordsWithoutTheFoldMarks() throws {
    let (layout, doc) = try folded()
    let copied = layout.selectedText(layout.wholeTextRange)
    XCTAssertFalse(copied.contains("\u{00B7}"))
    for index in layout.visible { XCTAssertTrue(copied.contains(doc.sentences[index].text)) }
  }

  func testAPointOnALineMapsToThatLinesText() throws {
    let (layout, _) = try folded()
    let line = try XCTUnwrap(layout.lines.dropFirst().first)
    let start = try XCTUnwrap(layout.characterIndex(at: CGPoint(x: line.rect.minX + 0.5, y: line.rect.midY)))
    let end = try XCTUnwrap(layout.characterIndex(at: CGPoint(x: line.rect.maxX + 40, y: line.rect.midY)))
    XCTAssertGreaterThan(end, start)
    let rects = layout.selectionRects(for: NSRange(location: start, length: end - start))
    XCTAssertEqual(rects.count, 1)
    XCTAssertEqual(rects[0].minX, line.rect.minX, accuracy: 1)
    XCTAssertEqual(rects[0].width, line.width, accuracy: 8)
    XCTAssertEqual(rects[0].minY, line.rect.minY, accuracy: 0.5)
  }

  func testEveryCoveredLineGetsAHighlight() throws {
    let (layout, _) = try folded()
    let rects = layout.selectionRects(for: layout.wholeTextRange)
    XCTAssertEqual(rects.count, layout.lines.count)
    XCTAssertTrue(layout.selectionRects(for: NSRange(location: 3, length: 0)).isEmpty)
  }

  func testADoubleClickPicksAWordButNotAFoldMark() throws {
    let (layout, _) = try folded()
    let source = layout.text as NSString
    let word = try XCTUnwrap(layout.wordRange(at: 1))
    XCTAssertEqual(source.substring(with: word), source.components(separatedBy: " ")[0].trimmingCharacters(in: .punctuationCharacters))
    let dot = source.range(of: "\u{00B7}").location
    XCTAssertNil(layout.wordRange(at: dot))
  }

  func testATripleClickPicksTheParagraph() throws {
    let (layout, _) = try folded()
    let paragraph = try XCTUnwrap(layout.paragraphRange(at: 1))
    let picked = (layout.text as NSString).substring(with: paragraph)
    XCTAssertFalse(picked.contains("\n"))
    XCTAssertTrue(layout.text.hasPrefix(picked))
  }
}
