import XCTest
import FoldCore

final class WindowPlannerTests: XCTestCase {
  private let style = FoldLayoutStyle()
  private let screen = CGSize(width: 1600, height: 1000)

  private func make(sentences: Int = 80, wordsPerSentence: Int = 14, bounds: CGSize? = nil) -> (WindowPlanner, FoldLayoutEngine, Fold) {
    let document = SampleText.document(sentences: sentences, wordsPerSentence: wordsPerSentence)
    let engine = FoldLayoutEngine()
    engine.setDocument(document.sentences)
    let fold = Fold(count: document.sentences.count, ranking: Ranker.rank(document, embedder: LexicalEmbedder()))
    return (WindowPlanner(engine: engine, fold: fold, style: style, bounds: bounds ?? screen), engine, fold)
  }

  private func fit(_ engine: FoldLayoutEngine, _ fold: Fold, _ size: CGSize) -> Int {
    engine.layout(fold: fold, size: size, style: style, allowDisplay: false).k
  }

  func testOneSentenceFitsExactlyOne() {
    for words in [8, 14, 30] {
      let (planner, engine, fold) = make(sentences: 40, wordsPerSentence: words)
      let size = planner.oneSentence()
      XCTAssertEqual(fit(engine, fold, size), 1, "\(words) words per sentence at \(size)")
    }
  }

  func testGrowingReachesTheTargetWithoutExceedingTheScreen() {
    let (planner, engine, fold) = make()
    var size = CGSize(width: 340, height: 210)
    for target in [3, 8, 15, 24] {
      size = planner.growing(to: target, from: size)
      XCTAssertGreaterThanOrEqual(fit(engine, fold, size), target, "target \(target) at \(size)")
      XCTAssertLessThanOrEqual(size.height, screen.height, "target \(target)")
      XCTAssertLessThanOrEqual(size.width, screen.width, "target \(target)")
    }
  }

  func testGrowingBeyondWhatTheScreenHoldsStaysInsideTheScreen() {
    let small = CGSize(width: 700, height: 420)
    let (planner, _, fold) = make(bounds: small)
    let size = planner.growing(to: fold.count, from: CGSize(width: 340, height: 210))
    XCTAssertLessThanOrEqual(size.height, small.height)
    XCTAssertLessThanOrEqual(size.width, small.width)
  }

  func testGrowingNeverShrinksBelowTheStartingSize() {
    let (planner, _, _) = make()
    let start = CGSize(width: 700, height: 520)
    let size = planner.growing(to: 1, from: start)
    XCTAssertGreaterThanOrEqual(size.width, start.width)
    XCTAssertGreaterThanOrEqual(size.height, start.height)
  }

  func testGrowingPrefersAWiderShapeOverATower() {
    let (planner, engine, fold) = make()
    let start = CGSize(width: 340, height: 210)
    let goal = 24
    XCTAssertLessThan(fit(engine, fold, CGSize(width: start.width, height: start.width * 0.9)), goal,
                      "precondition: the narrow column cannot reach the goal in a landscape shape")
    let size = planner.growing(to: goal, from: start)
    XCTAssertGreaterThan(size.width, start.width)
    XCTAssertLessThanOrEqual(size.height, size.width * 0.9 + 0.5)
    XCTAssertGreaterThanOrEqual(fit(engine, fold, size), goal)
  }

  func testExactlyReachesTheTargetAtItsSmallestHeight() {
    let (planner, engine, fold) = make()
    for target in [2, 6, 12, 20] {
      let size = planner.exactly(target, startingAt: 520)
      XCTAssertGreaterThanOrEqual(fit(engine, fold, size), target, "target \(target) at \(size)")
      XCTAssertLessThanOrEqual(size.height, screen.height)
      if size.height - 5 >= FoldLayoutMetrics.minWindow.height {
        XCTAssertLessThan(fit(engine, fold, CGSize(width: size.width, height: size.height - 5)), target, "target \(target) is not minimal at \(size)")
      }
    }
  }

  func testExactlyClampsTheTargetToTheDocument() {
    let (planner, engine, fold) = make(sentences: 6)
    let size = planner.exactly(500, startingAt: 520)
    XCTAssertEqual(fit(engine, fold, size), fold.count)
  }

  func testShrinkingStaysNearTheTarget() {
    let (planner, engine, fold) = make()
    let size = planner.shrinking(to: 5, from: CGSize(width: 900, height: 700))
    let reached = fit(engine, fold, size)
    XCTAssertGreaterThanOrEqual(reached, 5)
    XCTAssertLessThanOrEqual(reached, 9)
  }

  func testWindowGeometryKeepsTheTopLeftAndStaysOnScreen() {
    let visible = NSRect(x: 0, y: 0, width: 1000, height: 800)
    let current = NSRect(x: 800, y: 400, width: 300, height: 200)
    let frame = WindowGeometry.frame(contentSize: CGSize(width: 600, height: 500), anchoredTopLeftOf: current, within: visible)
    XCTAssertLessThanOrEqual(frame.maxX, visible.maxX)
    XCTAssertLessThanOrEqual(frame.maxY, visible.maxY)
    XCTAssertEqual(frame.width, 600)
    XCTAssertEqual(frame.height, 500)
  }

  func testEverythingThatFitsTheBoundsIsShownWhole() {
    let (planner, engine, fold) = make(sentences: 12)
    guard case .fits(let size) = planner.everything(startingAt: 520, atLeast: FoldLayoutMetrics.minWindow.height) else {
      return XCTFail("12 sentences fit a 1600 x 1000 screen")
    }
    XCTAssertEqual(fit(engine, fold, size), fold.count)
    XCTAssertLessThanOrEqual(size.width, screen.width)
    XCTAssertLessThanOrEqual(size.height, screen.height)
  }

  func testEverythingThatDoesNotFitTheBoundsTurnsPagesInTheLargestWindow() {
    let (planner, engine, fold) = make(sentences: 400)
    XCTAssertLessThan(fit(engine, fold, screen), fold.count, "precondition: the text overflows the screen")
    guard case .pages(let size) = planner.everything(startingAt: 520, atLeast: FoldLayoutMetrics.minWindow.height) else {
      return XCTFail("400 sentences cannot fit a 1600 x 1000 screen")
    }
    XCTAssertEqual(size.height, screen.height)
    XCTAssertLessThanOrEqual(size.width, screen.width)
    XCTAssertGreaterThanOrEqual(size.width, 520)
    XCTAssertGreaterThan(engine.paginate(size: size, style: style).pageCount, 1)
  }

  func testEverythingNeverShrinksBelowTheWidthItStartsFrom() {
    let (planner, _, _) = make(sentences: 400, bounds: CGSize(width: 900, height: 600))
    guard case .pages(let size) = planner.everything(startingAt: 880, atLeast: 150) else { return XCTFail("expected pages") }
    XCTAssertGreaterThanOrEqual(size.width, 880)
  }

  func testAFullScreenWindowRemembersTheFrameItLeft() {
    let windowed = NSRect(x: 100, y: 200, width: 900, height: 600)
    let screen = NSRect(x: 0, y: 0, width: 3440, height: 1440)
    XCTAssertEqual(WindowGeometry.frameToRemember(current: screen, isFullScreen: true, beforeFullScreen: windowed), windowed)
    XCTAssertEqual(WindowGeometry.frameToRemember(current: windowed, isFullScreen: false, beforeFullScreen: nil), windowed)
    XCTAssertEqual(WindowGeometry.frameToRemember(current: windowed, isFullScreen: false, beforeFullScreen: screen), windowed)
  }
}
