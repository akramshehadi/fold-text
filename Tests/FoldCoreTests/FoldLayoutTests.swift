import CoreGraphics
import CoreText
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
    let medium = engine2.layout(fold: fold2, size: CGSize(width: 420, height: 176), style: style)
    XCTAssertEqual(medium.k, 1)
    XCTAssertFalse(medium.truncated)
    XCTAssertLessThan(medium.fontSize, style.bodySize)
  }

  /// The text kept on the cut last line, rebuilt from the glyph count (the sentence has no ligatures or marks).
  private func keptCharacters(_ result: FoldLayoutResult) -> Int {
    let earlier = result.lines.dropLast().reduce(0) { $0 + CTLineGetStringRange($1.line).length }
    return earlier + CTLineGetGlyphCount(result.lines[result.lines.count - 1].line) - 1
  }

  private func assertCutAtWordBoundary(_ result: FoldLayoutResult, text: String, _ label: String) {
    XCTAssertTrue(result.truncated, label)
    let kept = keptCharacters(result)
    XCTAssertGreaterThan(kept, 0, label)
    XCTAssertLessThan(kept, text.count, label)
    let characters = Array(text)
    XCTAssertEqual(characters[kept], " ", "\(label): cut inside a word after \(String(characters[0..<kept]).suffix(12))")
    XCTAssertNotEqual(characters[kept - 1], " ", label)
    let area = result.textArea.insetBy(dx: -0.5, dy: -0.5)
    for line in result.lines { XCTAssertTrue(area.contains(line.rect), label) }
  }

  func testTruncationEndsOnAWholeWord() {
    let text = "In 1967 Ted Nelson described a kind of writing he called stretchtext and for half a century almost nobody built it anywhere at all."
    let (engine, _, fold) = prepare(text)
    var checked = 0
    for size in [CGSize(width: 200, height: 120), CGSize(width: 260, height: 150), CGSize(width: 230, height: 110), CGSize(width: 215, height: 100)] {
      let result = engine.layout(fold: fold, size: size, style: style)
      guard result.truncated else { continue }
      checked += 1
      assertCutAtWordBoundary(result, text: text, "\(size)")
    }
    XCTAssertGreaterThan(checked, 0)
  }

  func testTruncationCutsInsideAWordOnlyWhenOneWordIsWiderThanTheColumn() {
    let (engine, _, fold) = prepare(Array(repeating: "Pneumonoultramicroscopicsilicovolcanoconiosis", count: 8).joined(separator: " ") + ".")
    let result = engine.layout(fold: fold, size: CGSize(width: 150, height: 130), style: style)
    XCTAssertTrue(result.truncated)
    XCTAssertEqual(result.k, 1)
    let area = result.textArea.insetBy(dx: -0.5, dy: -0.5)
    for line in result.lines { XCTAssertTrue(area.contains(line.rect)) }
  }

  func testInsetsAreBodySizedAtBodySizeAndGrowWithDisplayScale() {
    let base = FoldLayoutMetrics.insets(scale: 1)
    XCTAssertEqual(base.margin, FoldLayoutMetrics.margin)
    XCTAssertEqual(base.top, FoldLayoutMetrics.top)
    XCTAssertEqual(base.footer, FoldLayoutMetrics.footer)
    XCTAssertEqual(base.gutter, FoldLayoutMetrics.gutter)
    XCTAssertEqual(base.chrome, 1)
    let mid = FoldLayoutMetrics.insets(scale: 2)
    XCTAssertEqual(mid.margin, 72)
    XCTAssertEqual(mid.footer, 2 * FoldLayoutMetrics.footer)
    XCTAssertGreaterThan(mid.chrome, 1)
    XCTAssertLessThan(mid.chrome, mid.band)
    let huge = FoldLayoutMetrics.insets(scale: 64.0 / 17)
    XCTAssertEqual(huge.margin, 3 * FoldLayoutMetrics.margin)
    XCTAssertEqual(huge.top, 3 * FoldLayoutMetrics.top)
    XCTAssertEqual(huge.chrome, FoldLayoutMetrics.maxChromeScale)
    XCTAssertEqual(FoldLayoutMetrics.insets(scale: 0.4), base)
    XCTAssertEqual(FoldLayoutMetrics.insets(scale: .nan), base)
  }

  func testDisplayTypeGetsProportionalMarginsAndBodyTypeKeepsTheOriginalOnes() throws {
    let (engine, _, fold) = try sample()
    let wide = engine.layout(fold: fold, size: CGSize(width: 3440, height: 1440), style: style)
    XCTAssertTrue(wide.isDisplay)
    XCTAssertGreaterThan(wide.fontSize, 30)
    XCTAssertEqual(wide.insets, FoldLayoutMetrics.insets(scale: wide.fontSize / style.bodySize))
    XCTAssertGreaterThan(wide.insets.margin, 2 * FoldLayoutMetrics.margin)
    XCTAssertEqual(wide.textArea.minX, wide.insets.margin)
    XCTAssertEqual(wide.textArea.minY, wide.insets.top)
    XCTAssertEqual(wide.textArea.maxY, 1440 - wide.insets.footer, accuracy: 0.001)

    let body = engine.layout(fold: fold, size: CGSize(width: 1200, height: 800), style: style)
    XCTAssertFalse(body.isDisplay)
    XCTAssertEqual(body.insets, FoldLayoutMetrics.insets(scale: 1))
    XCTAssertEqual(body.textArea, CGRect(x: 36, y: 40, width: 1200 - 72, height: 800 - 40 - FoldLayoutMetrics.footer))
  }

  func testAHeadingIsNeverLeftAtTheFootOfAColumn() throws {
    let data = try Data(contentsOf: Fixtures.url("wikipedia-ted-nelson.html"))
    let doc = try XCTUnwrap(TextImporter.document(fromHTML: data, baseURL: nil))
    let engine = FoldLayoutEngine()
    engine.setDocument(doc.sentences)
    let fold = Fold(count: doc.sentences.count, ranking: Ranker.leadRanking(doc))
    var multiColumnLayouts = 0
    for width in stride(from: 800, through: 2400, by: 100) {
      for height in stride(from: 500, through: 1300, by: 80) {
        let result = engine.layout(fold: fold, size: CGSize(width: CGFloat(width), height: CGFloat(height)), style: style)
        guard result.columnCount > 1 else { continue }
        multiColumnLayouts += 1
        let used = Set(result.lines.map(\.column))
        for column in used where used.contains(column + 1) {
          let frame = result.columnRects[column]
          let inColumn = result.sentences.filter { frame.contains(CGPoint(x: $0.rect.midX, y: $0.rect.maxY - 1)) }
          guard let last = inColumn.max(by: { $0.rect.maxY < $1.rect.maxY }), inColumn.count > 1 else { continue }
          XCTAssertFalse(doc.sentences[last.index].isHeading,
                         "\(width)x\(height) column \(column) ends on \"\(doc.sentences[last.index].text)\"")
        }
      }
    }
    XCTAssertGreaterThan(multiColumnLayouts, 50)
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
