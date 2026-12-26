import AppKit
import FoldCore

extension FoldView {
  func markIndex(at point: NSPoint) -> Int? {
    guard let marks = layout?.marks else { return nil }
    var best: (index: Int, distance: CGFloat)?
    for (i, mark) in marks.enumerated() where markHitRect(mark).contains(point) {
      let distance = hypot(mark.center.x - point.x, mark.center.y - point.y)
      if best == nil || distance < best!.distance { best = (i, distance) }
    }
    return best?.index
  }

  override func updateTrackingAreas() {
    super.updateTrackingAreas()
    for area in trackingAreas { removeTrackingArea(area) }
    addTrackingArea(NSTrackingArea(rect: .zero, options: [.mouseMoved, .mouseEnteredAndExited, .activeAlways, .inVisibleRect], owner: self, userInfo: nil))
  }

  override func resetCursorRects() {
    super.resetCursorRects()
    for mark in layout?.marks ?? [] { addCursorRect(markHitRect(mark), cursor: .pointingHand) }
  }

  override func mouseMoved(with event: NSEvent) {
    hoverMark = markIndex(at: convert(event.locationInWindow, from: nil))
  }

  override func mouseExited(with event: NSEvent) {
    hoverMark = nil
  }

  override func mouseDown(with event: NSEvent) {
    window?.makeFirstResponder(self)
    if let index = markIndex(at: convert(event.locationInWindow, from: nil)), let mark = layout?.marks[index] {
      hoverMark = nil
      delegate?.foldView(self, unfold: mark.run)
    } else {
      focusedMark = nil
      super.mouseDown(with: event)
    }
  }

  override func keyDown(with event: NSEvent) {
    if mode.isPaged, event.modifierFlags.intersection([.command, .control, .option]).isEmpty,
       let turn = PageTurn(keyCode: event.keyCode, shift: event.modifierFlags.contains(.shift)) {
      turnPage(turn)
      return
    }
    let count = layout?.marks.count ?? 0
    switch event.keyCode {
    case 48 where count > 0:
      let backwards = event.modifierFlags.contains(.shift)
      if let current = focusedMark {
        focusedMark = (current + (backwards ? count - 1 : 1)) % count
      } else {
        focusedMark = backwards ? count - 1 : 0
      }
    case 49, 36, 76:
      if let focus = focusedMark, let mark = layout?.marks[safe: focus] {
        delegate?.foldView(self, unfold: mark.run)
      } else {
        super.keyDown(with: event)
      }
    case 53:
      if focusedMark != nil { focusedMark = nil } else { super.keyDown(with: event) }
    default:
      super.keyDown(with: event)
    }
  }

  override func scrollWheel(with event: NSEvent) {
    guard mode.isPaged else {
      super.scrollWheel(with: event)
      return
    }
    let dx = event.isDirectionInvertedFromDevice ? event.scrollingDeltaX : -event.scrollingDeltaX
    let dy = event.isDirectionInvertedFromDevice ? event.scrollingDeltaY : -event.scrollingDeltaY
    if let turn = swipe.feed(deltaX: dx, deltaY: dy, phase: event.phase, momentum: event.momentumPhase) {
      turnPage(turn)
    }
  }

  override func performKeyEquivalent(with event: NSEvent) -> Bool {
    let flags = event.modifierFlags.intersection(.deviceIndependentFlagsMask)
    if flags == .command, event.charactersIgnoringModifiers == "=" {
      Preferences.shared.biggerText()
      return true
    }
    return super.performKeyEquivalent(with: event)
  }

  override func draggingEntered(_ sender: NSDraggingInfo) -> NSDragOperation {
    guard delegate?.foldView(self, canAcceptDrop: sender.draggingPasteboard) == true else { return [] }
    isDropTargeted = true
    return .copy
  }

  override func draggingUpdated(_ sender: NSDraggingInfo) -> NSDragOperation {
    isDropTargeted ? .copy : []
  }

  override func draggingExited(_ sender: NSDraggingInfo?) {
    isDropTargeted = false
  }

  override func draggingEnded(_ sender: NSDraggingInfo) {
    isDropTargeted = false
  }

  override func performDragOperation(_ sender: NSDraggingInfo) -> Bool {
    isDropTargeted = false
    return delegate?.foldView(self, acceptDrop: sender.draggingPasteboard) ?? false
  }
}

extension Array {
  subscript(safe index: Int) -> Element? { indices.contains(index) ? self[index] : nil }
}
