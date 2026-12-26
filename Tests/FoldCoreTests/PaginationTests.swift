import CoreGraphics
import CoreText
import XCTest
@testable import FoldCore

final class PaginationTests: XCTestCase {
  private let style = FoldLayoutStyle()
  private let window = CGSize(width: 620, height: 420)

  private func engine(for text: String) -> (FoldLayoutEngine, Document) {
    let doc = TextImporter.document(fromPasted: text)
    let engine = FoldLayoutEngine()
    engine.setDocument(doc.sentences)
    return (engine, doc)
  }

  private func headed(sections: Int, bodies: Int) -> [Sentence] {
    var made: [Sentence] = []
    for section in 0..<sections {
      made.append(Sentence(index: made.count, text: "Section number \(section + 1)", paragraph: made.count, indexInParagraph: 0, isHeading: true))
      let paragraph = made.count
      for body in 0..<bodies {
        let text = "Sentence \(body + 1) of section \(section + 1) says something ordinary and fairly long about the topic at hand."
        made.append(Sentence(index: made.count, text: text, paragraph: paragraph, indexInParagraph: body, isHeading: false))
      }
    }
    return made
  }

  func testPagesCoverEverySentenceOnceInOrderAndNeverEmpty() {
    let (engine, doc) = engine(for: Synthetic.text(sentences: 140))
    let pagination = engine.paginate(size: window, style: style)
    XCTAssertGreaterThan(pagination.pageCount, 1)
    var next = 0
    for page in 0..<pagination.pageCount {
      let range = pagination.range(ofPage: page)
      XCTAssertFalse(range.isEmpty, "page \(page)")
      XCTAssertEqual(range.lowerBound, next, "page \(page)")
      next = range.upperBound
    }
    XCTAssertEqual(next, doc.sentences.count)
  }

  func testPageLayoutMatchesItsRangeAndShowsNoFoldMarks() {
    let (engine, _) = engine(for: Synthetic.text(sentences: 140))
    let pagination = engine.paginate(size: window, style: style)
    for page in 0..<pagination.pageCount {
      let range = pagination.range(ofPage: page)
      let layout = engine.page(range, size: window, style: style)
      XCTAssertEqual(layout.visible, Array(range), "page \(page)")
      XCTAssertTrue(layout.marks.isEmpty)
      XCTAssertTrue(layout.hiddenRuns.isEmpty)
      XCTAssertFalse(layout.truncated)
      XCTAssertEqual(layout.sentences.count, range.count, "every sentence of the page is placed")
    }
  }

  func testAPageHoldsAtLeastWhatTheRankedLayoutHoldsInTheSameWindow() {
    let (engine, doc) = engine(for: Synthetic.text(sentences: 140))
    let first = engine.paginate(size: window, style: style).range(ofPage: 0)
    let layout = engine.page(first, size: window, style: style)
    let ranked = engine.layout(fold: Fold(count: doc.sentences.count, ranking: Ranker.leadRanking(doc)), size: window, style: style, allowDisplay: false)
    XCTAssertGreaterThanOrEqual(layout.k, ranked.k, "fold marks take room that a page does not spend")
  }

  func testATextThatFitsIsOnePage() {
    let (engine, doc) = engine(for: Synthetic.text(sentences: 4))
    let pagination = engine.paginate(size: CGSize(width: 1400, height: 900), style: style)
    XCTAssertEqual(pagination.starts, [0])
    XCTAssertEqual(pagination.range(ofPage: 0), 0..<doc.sentences.count)
  }

  func testAHeadingIsNeverTheLastBlockOfAPage() {
    let sentences = headed(sections: 12, bodies: 5)
    let engine = FoldLayoutEngine()
    engine.setDocument(sentences)
    for height in stride(from: 230, through: 520, by: 7) {
      let size = CGSize(width: 560, height: CGFloat(height))
      let pagination = engine.paginate(size: size, style: style)
      for page in 0..<pagination.pageCount {
        let range = pagination.range(ofPage: page)
        XCTAssertFalse(range.isEmpty)
        if range.count > 1, range.upperBound < sentences.count {
          XCTAssertFalse(sentences[range.upperBound - 1].isHeading, "height \(height) page \(page) ends on a heading")
        }
      }
    }
  }

  func testAPageThatIsOnlyHeadingsStillAdvances() {
    var sentences = headed(sections: 1, bodies: 0)
    for i in 1..<6 {
      sentences.append(Sentence(index: i, text: "Heading \(i)", paragraph: i, indexInParagraph: 0, isHeading: true))
    }
    let engine = FoldLayoutEngine()
    engine.setDocument(sentences)
    let pagination = engine.paginate(size: FoldLayoutMetrics.minWindow, style: style)
    XCTAssertEqual(pagination.range(ofPage: pagination.pageCount - 1).upperBound, sentences.count)
    for page in 0..<pagination.pageCount { XCTAssertFalse(pagination.range(ofPage: page).isEmpty) }
  }

  func testRepaginatingAroundAnAnchorReturnsThePageHoldingIt() {
    let (engine, doc) = engine(for: Synthetic.text(sentences: 200))
    let big = engine.paginate(size: CGSize(width: 900, height: 700), style: style)
    let small = engine.paginate(size: CGSize(width: 520, height: 300), style: style)
    XCTAssertGreaterThan(small.pageCount, big.pageCount)
    for page in 0..<big.pageCount {
      let anchor = big.range(ofPage: page).lowerBound
      let found = small.page(containing: anchor)
      XCTAssertTrue(small.range(ofPage: found).contains(anchor), "anchor \(anchor)")
    }
    XCTAssertEqual(small.page(containing: -5), 0)
    XCTAssertEqual(small.page(containing: doc.sentences.count + 50), small.pageCount - 1)
  }

  func testEmptyDocumentHasNoPages() {
    let engine = FoldLayoutEngine()
    engine.setDocument([])
    XCTAssertEqual(engine.paginate(size: window, style: style).pageCount, 0)
    XCTAssertTrue(engine.page(0..<1, size: window, style: style).visible.isEmpty)
  }

  func testPaginationIsDeterministic() {
    let (engine, _) = engine(for: Synthetic.text(sentences: 90))
    XCTAssertEqual(engine.paginate(size: window, style: style), engine.paginate(size: window, style: style))
  }

  func testBiggerTextMeansMorePages() {
    let (engine, _) = engine(for: Synthetic.text(sentences: 120))
    let small = engine.paginate(size: window, style: FoldLayoutStyle(bodySize: 15))
    let large = engine.paginate(size: window, style: FoldLayoutStyle(bodySize: 24))
    XCTAssertGreaterThan(large.pageCount, small.pageCount)
  }

  func testASentenceTallerThanAPageGetsAPageOfItsOwnAndIsCut() {
    let long = Array(repeating: "word", count: 900).joined(separator: " ") + "."
    let sentences = [
      Sentence(index: 0, text: "Short opening sentence.", paragraph: 0, indexInParagraph: 0, isHeading: false),
      Sentence(index: 1, text: long, paragraph: 1, indexInParagraph: 0, isHeading: false),
      Sentence(index: 2, text: "Short closing sentence.", paragraph: 2, indexInParagraph: 0, isHeading: false),
    ]
    let engine = FoldLayoutEngine()
    engine.setDocument(sentences)
    let size = CGSize(width: 420, height: 300)
    let pagination = engine.paginate(size: size, style: style)
    var covered: [Int] = []
    for page in 0..<pagination.pageCount { covered += Array(pagination.range(ofPage: page)) }
    XCTAssertEqual(covered, [0, 1, 2])
    let page = pagination.page(containing: 1)
    XCTAssertTrue(engine.page(pagination.range(ofPage: page), size: size, style: style).truncated)
  }

  func testACutPageEndsOnAWholeWordToo() {
    let text = Array(repeating: "alpha beta gamma delta epsilon", count: 200).joined(separator: " ") + "."
    let sentences = [Sentence(index: 0, text: text, paragraph: 0, indexInParagraph: 0, isHeading: false)]
    let engine = FoldLayoutEngine()
    engine.setDocument(sentences)
    let result = engine.page(0..<1, size: CGSize(width: 420, height: 300), style: style)
    XCTAssertTrue(result.truncated)
    let earlier = result.lines.dropLast().reduce(0) { $0 + CTLineGetStringRange($1.line).length }
    let kept = earlier + CTLineGetGlyphCount(result.lines[result.lines.count - 1].line) - 1
    let characters = Array(text)
    XCTAssertEqual(characters[kept], " ")
    XCTAssertNotEqual(characters[kept - 1], " ")
  }
}
