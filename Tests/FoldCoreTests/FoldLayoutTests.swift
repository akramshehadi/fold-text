import CoreGraphics
import XCTest
@testable import FoldCore

final class FoldLayoutTests: XCTestCase {
  private func prepare(_ text: String) -> (FoldLayoutEngine, Document, Fold) {
    let doc = TextImporter.document(fromPasted: text)
    let engine = FoldLayoutEngine()
    engine.setDocument(doc.sentences)
    return (engine, doc, Fold(count: doc.sentences.count, ranking: Ranker.leadRanking(doc)))
  }

  private func sample() throws -> (FoldLayoutEngine, Document, Fold) {
    prepare(try Fixtures.text("sample.txt"))
  }

  private let style = FoldLayoutStyle()

  func testKIsMonotoneInHeight() throws {
    let (engine, _, fold) = try sample()
    for width in [300, 420, 620, 800, 1100] {
      var previous = 0
      for height in stride(from: 150, through: 1400, by: 25) {
        let k = engine.layout(fold: fold, size: CGSize(width: CGFloat(width), height: CGFloat(height)), style: style).k
        XCTAssertGreaterThanOrEqual(k, previous, "width \(width) height \(height)")
        previous = k
      }
    }
  }

  func testKIsMonotoneInWidth() throws {
    let (engine, _, fold) = try sample()
    for height in [200, 400, 600, 900] {
      var previous = 0
      for width in stride(from: 260, through: 2000, by: 20) {
        let k = engine.layout(fold: fold, size: CGSize(width: CGFloat(width), height: CGFloat(height)), style: style).k
        XCTAssertGreaterThanOrEqual(k, previous, "height \(height) width \(width)")
        previous = k
      }
    }
  }

  func testEverythingFitsInAHugeWindowAndMinimumWindowShowsAtLeastOne() throws {
    let (engine, doc, fold) = try sample()
    XCTAssertEqual(engine.layout(fold: fold, size: CGSize(width: 6000, height: 4000), style: style).k, doc.sentences.count)
    XCTAssertGreaterThanOrEqual(engine.layout(fold: fold, size: FoldLayoutMetrics.minWindow, style: style).k, 1)
  }

  func testDegenerateSizesDoNotCrash() throws {
    let (engine, _, fold) = try sample()
    let sizes = [CGSize.zero, CGSize(width: -50, height: -50), CGSize(width: 10, height: 10), CGSize(width: 500, height: 0),
                 CGSize(width: 0, height: 500), CGSize(width: CGFloat.infinity, height: 400), CGSize(width: CGFloat.nan, height: CGFloat.nan)]
    for size in sizes {
      let k = engine.layout(fold: fold, size: size, style: style).k
      XCTAssertTrue(k == 0 || k == 1, "\(size)")
    }
  }

  func testEmptyDocumentLaysOutToNothing() {
    let engine = FoldLayoutEngine()
    engine.setDocument([])
    let result = engine.layout(fold: Fold(count: 0, ranking: Ranking(order: [])), size: CGSize(width: 800, height: 600), style: style)
    XCTAssertEqual(result.k, 0)
    XCTAssertTrue(result.lines.isEmpty)
  }

  func testEverythingStaysInsideTheTextArea() throws {
    let (engine, _, fold) = try sample()
    let tolerance: CGFloat = 0.5
    for size in [CGSize(width: 260, height: 150), CGSize(width: 340, height: 210), CGSize(width: 620, height: 560),
                 CGSize(width: 1140, height: 830), CGSize(width: 2400, height: 1300), CGSize(width: 800, height: 500)] {
      let result = engine.layout(fold: fold, size: size, style: style)
      let area = result.textArea.insetBy(dx: -tolerance, dy: -tolerance)
      XCTAssertFalse(result.lines.isEmpty, "\(size)")
      for line in result.lines {
        XCTAssertTrue(area.contains(line.rect), "\(size) line \(line.rect) outside \(result.textArea)")
        let column = result.columnRects[line.column].insetBy(dx: -tolerance, dy: -tolerance)
        XCTAssertLessThanOrEqual(line.rect.maxX, column.maxX, "\(size)")
      }
      for entry in result.sentences { XCTAssertTrue(area.contains(entry.rect), "\(size) sentence \(entry.index)") }
      for mark in result.marks { XCTAssertTrue(area.contains(mark.rect), "\(size) mark") }
    }
  }

  func testMarkCountMatchesHiddenRuns() throws {
    let (engine, _, fold) = try sample()
    for size in [CGSize(width: 340, height: 210), CGSize(width: 620, height: 560), CGSize(width: 900, height: 400), CGSize(width: 1140, height: 830)] {
      let result = engine.layout(fold: fold, size: size, style: style)
      XCTAssertEqual(result.marks.count, fold.hiddenRuns(result.k).count, "\(size)")
      XCTAssertEqual(result.hiddenRuns, fold.hiddenRuns(result.k), "\(size)")
      XCTAssertEqual(result.visible, fold.visible(result.k), "\(size)")
    }
  }

  func testMarkCountMatchesWithPinsAndShuffledRanking() {
    let (engine, doc, _) = prepare(Synthetic.text(sentences: 52))
    var order = Array(0..<doc.sentences.count)
    var rng = SeededGenerator(seed: 3)
    for i in stride(from: order.count - 1, to: 0, by: -1) { order.swapAt(i, rng.below(i + 1)) }
    var fold = Fold(count: order.count, ranking: Ranking(order: order))
    fold.pinned = [7, 8, 30]
    let result = engine.layout(fold: fold, size: CGSize(width: 700, height: 500), style: style)
    XCTAssertEqual(result.marks.count, fold.hiddenRuns(result.k).count)
    XCTAssertTrue(Set([7, 8, 30]).isSubset(of: Set(result.visible)))
  }

  func testDisplayScalingIsBoundedAndOnlyWhenSparseOrComplete() throws {
    let (engine, doc, fold) = try sample()
    var sawDisplay = false
    for width in stride(from: 260, through: 3000, by: 140) {
      for height in stride(from: 150, through: 1800, by: 130) {
        let result = engine.layout(fold: fold, size: CGSize(width: CGFloat(width), height: CGFloat(height)), style: style)
        XCTAssertLessThanOrEqual(result.fontSize, FoldLayoutMetrics.maxDisplaySize, "\(width)x\(height)")
        if result.isDisplay {
          sawDisplay = true
          XCTAssertTrue(result.k <= 3 || result.k == doc.sentences.count, "\(width)x\(height) k=\(result.k)")
          XCTAssertGreaterThan(result.fontSize, style.bodySize)
        } else {
          XCTAssertLessThanOrEqual(result.fontSize, style.bodySize)
        }
      }
    }
    XCTAssertTrue(sawDisplay)
  }

  func testSingleSentenceDocumentScalesToDisplaySize() {
    let (engine, _, fold) = prepare("Everything worth saying fits in one line.")
    let result = engine.layout(fold: fold, size: CGSize(width: 1200, height: 700), style: style)
    XCTAssertEqual(result.k, 1)
    XCTAssertTrue(result.isDisplay)
    XCTAssertGreaterThan(result.fontSize, 30)
    XCTAssertLessThanOrEqual(result.fontSize, 64)
  }

  func testOverlongSentenceShrinksThenTruncates() {
    let long = Array(repeating: "supercalifragilistic", count: 400).joined(separator: " ") + "."
    let (engine, _, fold) = prepare(long)
    let small = engine.layout(fold: fold, size: CGSize(width: 260, height: 150), style: style)
    XCTAssertEqual(small.k, 1)
    XCTAssertTrue(small.truncated)
    XCTAssertEqual(small.fontSize, FoldLayoutMetrics.minTextSize)
    let area = small.textArea.insetBy(dx: -0.5, dy: -0.5)
    for line in small.lines { XCTAssertTrue(area.contains(line.rect)) }

    let (engine2, _, fold2) = prepare(Array(repeating: "word", count: 60).joined(separator: " ") + ".")
    let medium = engine2.layout(fold: fold2, size: CGSize(width: 420, height: 170), style: style)
    XCTAssertEqual(medium.k, 1)
    XCTAssertFalse(medium.truncated)
    XCTAssertLessThan(medium.fontSize, style.bodySize)
  }

  func testBiggerBodySizeShowsFewerSentences() throws {
    let (engine, _, fold) = try sample()
    let size = CGSize(width: 620, height: 560)
    let small = engine.layout(fold: fold, size: size, style: FoldLayoutStyle(bodySize: 13)).k
    let large = engine.layout(fold: fold, size: size, style: FoldLayoutStyle(bodySize: 28)).k
    XCTAssertGreaterThan(small, large)
  }

  func testHintDoesNotChangeTheAnswer() throws {
    let (engine, _, fold) = try sample()
    let size = CGSize(width: 700, height: 480)
    let plain = engine.layout(fold: fold, size: size, style: style).k
    for hint in [1, 3, plain, plain + 7, 500] {
      XCTAssertEqual(engine.layout(fold: fold, size: size, style: style, hint: hint).k, plain, "hint \(hint)")
    }
  }

  func testLargeDocumentLaysOutQuickly() {
    let (engine, doc, _) = prepare(Synthetic.text(sentences: 3000))
    XCTAssertEqual(doc.sentences.count, 3000)
    let fold = Fold(count: 3000, ranking: Ranker.leadRanking(doc))
    let size = CGSize(width: 1200, height: 800)
    let first = engine.layout(fold: fold, size: size, style: style)
    XCTAssertGreaterThan(first.k, 10)
    XCTAssertLessThan(first.k, 3000)
    let start = Date()
    let again = engine.layout(fold: fold, size: CGSize(width: 1210, height: 805), style: style, hint: first.k)
    let elapsed = Date().timeIntervalSince(start) * 1000
    XCTAssertGreaterThan(again.k, 10)
    XCTAssertLessThan(elapsed, 150, "took \(elapsed) ms")
  }

  func testPlainTextJoinsSentencesAndParagraphs() {
    let doc = TextImporter.document(fromPasted: "First sentence here. Second sentence here.\n\nThird sentence here.")
    XCTAssertEqual(FoldText.plain(doc.sentences, indices: [0, 1, 2]), "First sentence here. Second sentence here.\n\nThird sentence here.")
    XCTAssertEqual(FoldText.plain(doc.sentences, indices: [0, 2]), "First sentence here.\n\nThird sentence here.")
    XCTAssertEqual(FoldText.plain(doc.sentences, indices: []), "")
    XCTAssertEqual(FoldText.plain(doc.sentences, indices: [9, -1]), "")
  }
}
