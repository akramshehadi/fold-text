import AppKit
import XCTest
import FoldCore

final class PagedReadingTests: XCTestCase {
  private let size = CGSize(width: 420, height: 260)
  private var preferences: (size: Int, haptics: Bool, typeface: Typeface)!

  override func setUp() {
    super.setUp()
    preferences = (Preferences.shared.bodySize, Preferences.shared.haptics, Preferences.shared.typeface)
    Preferences.shared.bodySize = Preferences.defaultSize
    Preferences.shared.haptics = true
    Preferences.shared.typeface = .newYork
  }

  override func tearDown() {
    Preferences.shared.bodySize = preferences.size
    Preferences.shared.haptics = preferences.haptics
    Preferences.shared.typeface = preferences.typeface
    super.tearDown()
  }

  private func makeView(sentences: Int = 60, haptics: [NSHapticFeedbackManager.FeedbackPattern]? = nil) -> (FoldView, ReaderModel, Document) {
    let document = SampleText.document(sentences: sentences)
    let model = ReaderModel { doc, _ in Ranker.leadRanking(doc) }
    let view = FoldView(model: model, frame: NSRect(origin: .zero, size: size))
    view.usesInjectedClock = true
    view.clock = { 5 }
    model.show(document, title: nil, source: .text)
    return (view, model, document)
  }

  private func key(_ code: UInt16, shift: Bool = false, command: Bool = false) -> NSEvent {
    var flags: NSEvent.ModifierFlags = []
    if shift { flags.insert(.shift) }
    if command { flags.insert(.command) }
    return NSEvent.keyEvent(with: .keyDown, location: .zero, modifierFlags: flags, timestamp: 0, windowNumber: 0, context: nil,
                            characters: "", charactersIgnoringModifiers: "", isARepeat: false, keyCode: code)!
  }

  // MARK: Pure pieces

  func testKeysMapToTurns() {
    XCTAssertEqual(PageTurn(keyCode: 49, shift: false), .next)
    XCTAssertEqual(PageTurn(keyCode: 49, shift: true), .previous)
    XCTAssertEqual(PageTurn(keyCode: 124, shift: false), .next)
    XCTAssertEqual(PageTurn(keyCode: 121, shift: false), .next)
    XCTAssertEqual(PageTurn(keyCode: 123, shift: false), .previous)
    XCTAssertEqual(PageTurn(keyCode: 116, shift: false), .previous)
    XCTAssertEqual(PageTurn(keyCode: 115, shift: false), .first)
    XCTAssertEqual(PageTurn(keyCode: 119, shift: false), .last)
    XCTAssertNil(PageTurn(keyCode: 0, shift: false))
  }

  func testTurnTargetsStayInsideTheText() {
    XCTAssertEqual(PageTurn.next.target(from: 0, pages: 3), 1)
    XCTAssertEqual(PageTurn.next.target(from: 2, pages: 3), 2)
    XCTAssertEqual(PageTurn.previous.target(from: 0, pages: 3), 0)
    XCTAssertEqual(PageTurn.previous.target(from: 2, pages: 3), 1)
    XCTAssertEqual(PageTurn.first.target(from: 2, pages: 3), 0)
    XCTAssertEqual(PageTurn.last.target(from: 0, pages: 3), 2)
  }

  func testFooterNamesThePage() {
    XCTAssertEqual(FooterText.paged(page: 2, of: 3), "page 2 of 3 \u{00B7} everything")
  }

  func testOneSwipeTurnsOnePageAndMomentumIsIgnored() {
    var swipe = SwipeAccumulator()
    var turns: [PageTurn] = []
    func feed(_ dx: CGFloat, dy: CGFloat = 0, _ phase: NSEvent.Phase, momentum: NSEvent.Phase = []) {
      if let turn = swipe.feed(deltaX: dx, deltaY: dy, phase: phase, momentum: momentum) { turns.append(turn) }
    }
    feed(-10, .began)
    feed(-15, .changed)
    XCTAssertTrue(turns.isEmpty, "below the threshold")
    feed(-20, .changed)
    feed(-40, .changed)
    feed(-40, .ended)
    feed(-60, [], momentum: .began)
    feed(-60, [], momentum: .changed)
    XCTAssertEqual(turns, [.next])
    feed(30, .began)
    feed(30, .changed)
    feed(30, .changed)
    XCTAssertEqual(turns, [.next, .previous], "the next gesture turns again, the other way")
  }

  func testScrollingDownTurnsOnePagePerGesture() {
    var swipe = SwipeAccumulator()
    var turns: [PageTurn] = []
    _ = swipe.feed(deltaX: 0, deltaY: 0, phase: .began, momentum: [])
    for _ in 0..<20 {
      if let turn = swipe.feed(deltaX: -4, deltaY: -30, phase: .changed, momentum: []) { turns.append(turn) }
    }
    XCTAssertEqual(turns, [.next])
    _ = swipe.feed(deltaX: 0, deltaY: 0, phase: .ended, momentum: [])
    _ = swipe.feed(deltaX: 0, deltaY: 0, phase: .began, momentum: [])
    XCTAssertEqual(swipe.feed(deltaX: 2, deltaY: 50, phase: .changed, momentum: []), .previous)
  }

  func testADiagonalDragTurnsNothing() {
    var swipe = SwipeAccumulator()
    for _ in 0..<20 {
      XCTAssertNil(swipe.feed(deltaX: -30, deltaY: -30, phase: .changed, momentum: []))
    }
  }

  func testAMouseWheelWithoutPhasesTurnsOncePerThreshold() {
    var swipe = SwipeAccumulator()
    var count = 0
    for _ in 0..<12 where swipe.feed(deltaX: -SwipeAccumulator.threshold, deltaY: 0, phase: [], momentum: []) != nil { count += 1 }
    XCTAssertEqual(count, 12)
  }

  func testTransitionFadesTheOldPageOutThenTheNewOneIn() {
    let layout = FoldLayoutResult.empty()
    let transition = PageTransition(outgoing: layout, start: 10)
    var frame = transition.frame(at: 10)
    XCTAssertTrue(frame.showsOutgoing)
    XCTAssertEqual(frame.alpha, 1, accuracy: 0.001)
    frame = transition.frame(at: 10 + PageTransition.duration / 4)
    XCTAssertTrue(frame.showsOutgoing)
    XCTAssertEqual(frame.alpha, 0.5, accuracy: 0.001)
    frame = transition.frame(at: 10 + PageTransition.duration * 0.75)
    XCTAssertFalse(frame.showsOutgoing)
    XCTAssertEqual(frame.alpha, 0.5, accuracy: 0.001)
    XCTAssertFalse(transition.isFinished(at: 10.1))
    XCTAssertTrue(transition.isFinished(at: 10 + PageTransition.duration + 0.001))
    XCTAssertLessThan(PageTransition.duration, 0.2)
  }

  func testAnInterruptedTransitionJumpsToTheNewPage() {
    let resumed = PageTransition(outgoing: nil, start: 10 - PageTransition.duration / 2)
    let frame = resumed.frame(at: 10)
    XCTAssertFalse(frame.showsOutgoing)
    XCTAssertEqual(frame.alpha, 0, accuracy: 0.001)
    XCTAssertEqual(resumed.frame(at: 10 + PageTransition.duration / 2).alpha, 1, accuracy: 0.001)
  }

  // MARK: The view

  func testEnteringPagingShowsTheFirstPageWithoutFoldMarks() throws {
    let (view, _, document) = makeView()
    XCTAssertNil(view.pageState)
    view.enterPaging()
    let info = try XCTUnwrap(view.pageState)
    XCTAssertEqual(info.number, 1)
    XCTAssertGreaterThan(info.count, 1)
    let layout = try XCTUnwrap(view.currentLayout())
    XCTAssertTrue(layout.marks.isEmpty)
    XCTAssertTrue(layout.hiddenRuns.isEmpty)
    XCTAssertEqual(layout.visible.first, 0)
    XCTAssertEqual(layout.visible, Array(0..<layout.k), "a page is contiguous text")
    XCTAssertLessThan(layout.k, document.sentences.count)
    XCTAssertEqual(view.footerText(for: layout), "page 1 of \(info.count) \u{00B7} everything")
  }

  func testPagesTurnThroughTheWholeTextInOrder() throws {
    let (view, _, document) = makeView()
    view.enterPaging()
    var seen: [Int] = []
    var pages = 0
    while true {
      let layout = try XCTUnwrap(view.currentLayout())
      seen += layout.visible
      pages += 1
      if !view.turnPage(.next) { break }
      XCTAssertLessThan(pages, 200)
    }
    XCTAssertEqual(seen, Array(0..<document.sentences.count))
    XCTAssertEqual(view.pageState?.number, view.pageState?.count)
  }

  func testPreviousFirstAndLastMoveAsNamed() throws {
    let (view, _, _) = makeView()
    view.enterPaging()
    let count = try XCTUnwrap(view.pageState).count
    XCTAssertTrue(view.turnPage(.last))
    XCTAssertEqual(view.pageState?.number, count)
    XCTAssertTrue(view.turnPage(.previous))
    XCTAssertEqual(view.pageState?.number, count - 1)
    XCTAssertTrue(view.turnPage(.first))
    XCTAssertEqual(view.pageState?.number, 1)
  }

  func testPageTurnsAreNotFreshAndShowNoVermilion() throws {
    try XCTSkipIf(Motion.isReduced, "Reduce Motion is on")
    let (view, _, _) = makeView()
    view.enterPaging()
    _ = view.currentLayout()
    view.turnPage(.next)
    _ = view.currentLayout()
    XCTAssertTrue(view.fresh.isEmpty)
  }

  func testGaugeSourceIsThePageSentences() throws {
    let (view, _, _) = makeView()
    view.enterPaging()
    view.turnPage(.next)
    let layout = try XCTUnwrap(view.currentLayout())
    XCTAssertGreaterThan(try XCTUnwrap(layout.visible.first), 0)
    XCTAssertEqual(layout.visible, Array(layout.visible.first!..<(layout.visible.first! + layout.k)))
  }

  func testPressingPastEitherEndDoesNothingButTick() throws {
    let (view, _, _) = makeView()
    var ticks: [NSHapticFeedbackManager.FeedbackPattern] = []
    view.performHaptic = { ticks.append($0) }
    view.enterPaging()
    XCTAssertFalse(view.turnPage(.previous))
    XCTAssertEqual(ticks, [.generic])
    XCTAssertEqual(view.pageState?.number, 1)
    view.turnPage(.last)
    XCTAssertFalse(view.turnPage(.next))
    XCTAssertEqual(ticks, [.generic, .generic])
    XCTAssertEqual(view.pageState?.number, view.pageState?.count)
  }

  func testNoTickWhenHapticsAreOff() {
    Preferences.shared.haptics = false
    let (view, _, _) = makeView()
    var ticks = 0
    view.performHaptic = { _ in ticks += 1 }
    view.enterPaging()
    view.turnPage(.previous)
    XCTAssertEqual(ticks, 0)
  }

  func testKeysTurnPages() throws {
    let (view, _, _) = makeView()
    view.enterPaging()
    let count = try XCTUnwrap(view.pageState).count
    func page() -> Int? { view.pageState?.number }
    view.keyDown(with: key(49))
    XCTAssertEqual(page(), 2)
    view.keyDown(with: key(124))
    XCTAssertEqual(page(), 3)
    view.keyDown(with: key(121))
    XCTAssertEqual(page(), 4)
    view.keyDown(with: key(49, shift: true))
    XCTAssertEqual(page(), 3)
    view.keyDown(with: key(123))
    XCTAssertEqual(page(), 2)
    view.keyDown(with: key(116))
    XCTAssertEqual(page(), 1)
    view.keyDown(with: key(119))
    XCTAssertEqual(page(), count)
    view.keyDown(with: key(115))
    XCTAssertEqual(page(), 1)
  }

  func testCommandArrowsAreNotPageTurns() {
    let (view, _, _) = makeView()
    view.enterPaging()
    view.keyDown(with: key(124, command: true))
    XCTAssertEqual(view.pageState?.number, 1)
  }

  func testSpaceDoesNotPageWhenFolded() {
    let (view, _, _) = makeView()
    view.keyDown(with: key(49))
    XCTAssertNil(view.pageState)
    XCTAssertEqual(view.mode, .folded)
  }

  func testLeavingPagingReturnsTheRankedLayoutWithMarks() throws {
    let (view, _, document) = makeView()
    view.enterPaging()
    view.turnPage(.next)
    view.leavePaging()
    XCTAssertNil(view.pageState)
    let layout = try XCTUnwrap(view.currentLayout())
    XCTAssertLessThan(layout.k, document.sentences.count)
    XCTAssertFalse(layout.marks.isEmpty)
  }

  func testGrowingTheWindowRepaginatesAroundTheFirstSentenceOfThePage() throws {
    let (view, _, _) = makeView(sentences: 120)
    view.enterPaging()
    view.turnPage(.next)
    view.turnPage(.next)
    let anchor = try XCTUnwrap(view.currentLayout()?.visible.first)
    let before = try XCTUnwrap(view.pageState).count
    view.setFrameSize(NSSize(width: 640, height: 420))
    let layout = try XCTUnwrap(view.currentLayout())
    XCTAssertTrue(layout.visible.contains(anchor))
    XCTAssertLessThan(try XCTUnwrap(view.pageState).count, before)
    view.setFrameSize(size)
    XCTAssertTrue(try XCTUnwrap(view.currentLayout()).visible.contains(anchor), "the anchor survives going back down")
  }

  func testShrinkingTheWindowKeepsTheAnchorOnScreen() throws {
    let (view, _, _) = makeView(sentences: 120)
    view.setFrameSize(NSSize(width: 640, height: 420))
    view.enterPaging()
    view.turnPage(.next)
    view.turnPage(.next)
    let anchor = try XCTUnwrap(view.currentLayout()?.visible.first)
    view.setFrameSize(size)
    XCTAssertTrue(try XCTUnwrap(view.currentLayout()).visible.contains(anchor))
  }

  func testBiggerTextRepaginatesAndKeepsTheAnchorOnScreen() throws {
    let (view, _, _) = makeView(sentences: 120)
    view.enterPaging()
    view.turnPage(.next)
    let anchor = try XCTUnwrap(view.currentLayout()?.visible.first)
    let before = try XCTUnwrap(view.pageState).count
    Preferences.shared.bodySize = 24
    let layout = try XCTUnwrap(view.currentLayout())
    XCTAssertGreaterThan(try XCTUnwrap(view.pageState).count, before)
    XCTAssertTrue(layout.visible.contains(anchor))
    Preferences.shared.typeface = .sanFrancisco
    XCTAssertTrue(try XCTUnwrap(view.currentLayout()).visible.contains(anchor))
    XCTAssertNotNil(view.pageState)
  }

  func testPagingEndsSilentlyWhenTheWholeTextFitsOnOnePage() throws {
    let (view, model, document) = makeView(sentences: 30)
    view.enterPaging()
    XCTAssertNotNil(view.pageState)
    view.setFrameSize(NSSize(width: 3000, height: 2400))
    let layout = try XCTUnwrap(view.currentLayout())
    XCTAssertNil(view.pageState)
    XCTAssertEqual(view.mode, .folded)
    XCTAssertEqual(layout.k, document.sentences.count)
    XCTAssertEqual(view.footerText(for: layout), FooterText.summary(shown: document.sentences.count, of: document.sentences.count,
                                                                   readingProgress: model.rankingReady ? nil : model.rankingProgress))
    view.setFrameSize(size)
    XCTAssertNil(view.pageState, "it does not come back by itself")
  }

  func testOpeningAnotherDocumentLeavesPaging() throws {
    let (view, model, _) = makeView()
    view.enterPaging()
    XCTAssertNotNil(view.pageState)
    model.show(SampleText.document(sentences: 70), title: nil, source: .text)
    XCTAssertNil(view.pageState)
    XCTAssertNotNil(view.currentLayout())
    XCTAssertEqual(view.mode, .folded)
  }

  func testAccessibilityValueIsTheVisiblePageText() throws {
    let (view, _, document) = makeView()
    XCTAssertNil(view.accessibilityValue())
    view.enterPaging()
    view.turnPage(.next)
    let layout = try XCTUnwrap(view.currentLayout())
    XCTAssertEqual(view.accessibilityValue() as? String, FoldText.plain(document.sentences, indices: layout.visible))
  }

  func testFooterFlashStillWinsOverThePageCounter() throws {
    let (view, _, _) = makeView()
    view.enterPaging()
    view.flash("copied 5 sentences")
    XCTAssertEqual(view.footerText(for: try XCTUnwrap(view.currentLayout())), "copied 5 sentences")
  }
}
