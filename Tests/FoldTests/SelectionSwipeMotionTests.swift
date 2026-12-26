import AppKit
import XCTest
import FoldCore

final class SelectionSwipeMotionTests: XCTestCase {
  private let size = CGSize(width: 420, height: 260)

  override func tearDown() {
    Motion.override = nil
    super.tearDown()
  }

  private func makeView(sentences: Int = 60) -> (FoldView, NSWindow, ReaderModel) {
    let model = ReaderModel { doc, _ in Ranker.leadRanking(doc) }
    let view = FoldView(model: model, frame: NSRect(origin: .zero, size: size))
    view.usesInjectedClock = true
    view.clock = { 5 }
    view.performHaptic = { _ in }
    let window = NSWindow(contentRect: NSRect(origin: .zero, size: size), styleMask: [.borderless], backing: .buffered, defer: true)
    window.contentView = view
    model.show(SampleText.document(sentences: sentences), title: nil, source: .text)
    return (view, window, model)
  }

  private func mouse(_ type: NSEvent.EventType, at point: CGPoint, in view: FoldView, clicks: Int = 1) -> NSEvent {
    NSEvent.mouseEvent(with: type, location: view.convert(point, to: nil), modifierFlags: [], timestamp: 0,
                       windowNumber: view.window?.windowNumber ?? 0, context: nil, eventNumber: 0, clickCount: clicks, pressure: 1)!
  }

  /// A trackpad scroll as the system delivers it: continuous, in points, with a gesture phase.
  private func scroll(dx: Int32, phase: Int64) throws -> NSEvent {
    let cg = try XCTUnwrap(CGEvent(scrollWheelEvent2Source: nil, units: .pixel, wheelCount: 2, wheel1: 0, wheel2: dx, wheel3: 0))
    cg.setIntegerValueField(.scrollWheelEventIsContinuous, value: 1)
    cg.setIntegerValueField(.scrollWheelEventScrollPhase, value: phase)
    return try XCTUnwrap(NSEvent(cgEvent: cg))
  }

  private func swipe(_ view: FoldView, dx: Int32) throws {
    view.scrollWheel(with: try scroll(dx: dx, phase: 1))
    for _ in 0..<4 { view.scrollWheel(with: try scroll(dx: dx, phase: 2)) }
    view.scrollWheel(with: try scroll(dx: 0, phase: 4))
  }

  func testATrackpadSwipeTurnsThePage() throws {
    let (view, _, _) = makeView()
    view.enterPaging()
    XCTAssertEqual(view.pageState?.index, 0)
    let probe = try scroll(dx: -30, phase: 2)
    let forward: Int32 = probe.isDirectionInvertedFromDevice ? -30 : 30
    try swipe(view, dx: forward)
    XCTAssertEqual(view.pageState?.index, 1, "one swipe, one page")
    try swipe(view, dx: -forward)
    XCTAssertEqual(view.pageState?.index, 0)
  }

  func testASwipeWithNoPagesSaysHowToGetThem() throws {
    let (view, _, _) = makeView()
    _ = view.currentLayout()
    XCTAssertNil(view.flashText)
    try swipe(view, dx: 30)
    XCTAssertEqual(view.flashText, FooterText.noPages(everythingShown: false))
    XCTAssertNil(view.pageState)
  }

  func testDraggingAcrossALineSelectsItsWords() throws {
    let (view, _, _) = makeView()
    let layout = try XCTUnwrap(view.currentLayout())
    let line = try XCTUnwrap(layout.lines.first)
    view.mouseDown(with: mouse(.leftMouseDown, at: CGPoint(x: line.rect.minX + 0.5, y: line.rect.midY), in: view))
    XCTAssertNil(view.selectedText, "a click alone selects nothing")
    view.mouseDragged(with: mouse(.leftMouseDragged, at: CGPoint(x: line.rect.maxX + 30, y: line.rect.midY), in: view))
    view.mouseUp(with: mouse(.leftMouseUp, at: CGPoint(x: line.rect.maxX + 30, y: line.rect.midY), in: view))
    let picked = try XCTUnwrap(view.selectedText)
    XCTAssertTrue(picked.hasPrefix("Sentence 0 of the"), picked)
    XCTAssertTrue(layout.text.hasPrefix(picked), "[\(picked.debugDescription)] vs [\(String(layout.text.prefix(40)).debugDescription)]")
  }

  func testPressingOutsideTheTextMovesTheWindowAndSelectsNothing() throws {
    let (view, _, _) = makeView()
    let layout = try XCTUnwrap(view.currentLayout())
    let line = try XCTUnwrap(layout.lines.first)
    var drags = 0
    view.dragWindow = { _ in drags += 1 }
    let aboveTheText = CGPoint(x: line.rect.midX, y: line.rect.minY - 20)
    let inTheMargin = CGPoint(x: line.rect.minX - 20, y: line.rect.midY)
    for point in [aboveTheText, inTheMargin] {
      view.mouseDown(with: mouse(.leftMouseDown, at: point, in: view))
      view.mouseDragged(with: mouse(.leftMouseDragged, at: CGPoint(x: line.rect.maxX, y: line.rect.midY + 40), in: view))
      view.mouseUp(with: mouse(.leftMouseUp, at: CGPoint(x: line.rect.maxX, y: line.rect.midY + 40), in: view))
      XCTAssertNil(view.selectedText, "\(point)")
    }
    XCTAssertEqual(drags, 2)
    view.mouseDown(with: mouse(.leftMouseDown, at: CGPoint(x: line.rect.midX, y: line.rect.midY), in: view))
    XCTAssertEqual(drags, 2, "a press on the text starts a selection, not a window move")
  }

  func testADoubleClickSelectsAWordAndAPlainClickClearsIt() throws {
    let (view, _, _) = makeView()
    let layout = try XCTUnwrap(view.currentLayout())
    let line = try XCTUnwrap(layout.lines.first)
    let point = CGPoint(x: line.rect.minX + 6, y: line.rect.midY)
    view.mouseDown(with: mouse(.leftMouseDown, at: point, in: view, clicks: 2))
    XCTAssertEqual(view.selectedText, "Sentence")
    view.mouseDown(with: mouse(.leftMouseDown, at: point, in: view))
    view.mouseUp(with: mouse(.leftMouseUp, at: point, in: view))
    XCTAssertNil(view.selection)
  }

  func testSelectAllThenResizingDropsTheSelection() throws {
    let (view, window, _) = makeView()
    view.selectAll(nil)
    let all = try XCTUnwrap(view.selectedText)
    XCTAssertFalse(all.contains("\u{00B7}"))
    XCTAssertTrue(all.contains("Sentence 0 of the harbor record"))
    window.setContentSize(CGSize(width: 520, height: 400))
    _ = view.currentLayout()
    XCTAssertNil(view.selection, "offsets from the old page mean nothing on the new one")
  }

  func testTheSelectionIsOfferedToServices() throws {
    let (view, _, _) = makeView()
    XCTAssertNil(view.validRequestor(forSendType: .string, returnType: nil) as? FoldView)
    view.selectAll(nil)
    XCTAssertTrue(view.validRequestor(forSendType: .string, returnType: nil) as? FoldView === view)
    let board = NSPasteboard(name: NSPasteboard.Name("lab.mia.fold.tests.\(UUID().uuidString)"))
    defer { board.releaseGlobally() }
    XCTAssertTrue(view.writeSelection(to: board, types: [.string]))
    XCTAssertEqual(board.string(forType: .string), view.selectedText)
  }

  func testReduceMotionKeepsArrivingSentencesPlain() throws {
    for reduced in [false, true] {
      Motion.override = reduced
      let document = SampleText.document(sentences: 40)
      let gate = DispatchSemaphore(value: 0)
      let model = ReaderModel { _, _ in
        gate.wait()
        return Ranking(order: Array((0..<document.sentences.count).reversed()))
      }
      let view = FoldView(model: model, frame: NSRect(origin: .zero, size: size))
      view.usesInjectedClock = true
      view.clock = { 5 }
      model.show(document, title: nil, source: .text)
      _ = view.currentLayout()
      let settled = expectation(description: "settled")
      model.onSettled = { settled.fulfill() }
      gate.signal()
      wait(for: [settled], timeout: 10)
      _ = view.currentLayout()
      XCTAssertEqual(view.fresh.isEmpty, reduced, "reduced \(reduced)")
    }
  }

  func testReduceMotionTurnsPagesWithoutACrossfade() throws {
    for reduced in [false, true] {
      Motion.override = reduced
      let (view, _, _) = makeView()
      view.enterPaging()
      XCTAssertTrue(view.turnPage(.next))
      XCTAssertEqual(view.isCrossfading, !reduced, "reduced \(reduced)")
    }
  }

  func testTheServiceIsShownInOtherAppsWithoutBeingSwitchedOn() throws {
    let plist = URL(fileURLWithPath: #filePath).deletingLastPathComponent().deletingLastPathComponent().deletingLastPathComponent()
      .appendingPathComponent("Config/Fold-Info.plist")
    let info = try XCTUnwrap(NSDictionary(contentsOf: plist) as? [String: Any])
    let services = try XCTUnwrap(info["NSServices"] as? [[String: Any]])
    let service = try XCTUnwrap(services.first)
    XCTAssertEqual((service["NSMenuItem"] as? [String: String])?["default"], "Fold Selection")
    XCTAssertNotNil(service["NSRequiredContext"], "macOS leaves a service without this key switched off in Keyboard settings")
  }
}
