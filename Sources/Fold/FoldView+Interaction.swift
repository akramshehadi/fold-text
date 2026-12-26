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

  private func isOverText(_ point: NSPoint) -> Bool {
    guard case .reading = model.state, let layout else { return false }
    return layout.lines.contains { $0.rect.insetBy(dx: -6, dy: -4).contains(point) }
  }

  private func updateCursor(at point: NSPoint) {
    if markIndex(at: point) != nil {
      NSCursor.pointingHand.set()
    } else if isOverText(point) {
      NSCursor.iBeam.set()
    } else {
      NSCursor.arrow.set()
    }
  }

  override func mouseMoved(with event: NSEvent) {
    let point = convert(event.locationInWindow, from: nil)
    hoverMark = markIndex(at: point)
    updateCursor(at: point)
  }

  override func cursorUpdate(with event: NSEvent) {
    updateCursor(at: convert(event.locationInWindow, from: nil))
  }

  override func mouseExited(with event: NSEvent) {
    hoverMark = nil
    NSCursor.arrow.set()
  }

  override func mouseDown(with event: NSEvent) {
    window?.makeFirstResponder(self)
    let point = convert(event.locationInWindow, from: nil)
    if let index = markIndex(at: point), let mark = layout?.marks[index] {
      hoverMark = nil
      delegate?.foldView(self, unfold: mark.run)
      return
    }
    focusedMark = nil
    guard isOverText(point), let layout, let index = layout.characterIndex(at: point) else {
      selection = nil
      // A double-click goes on to the title bar, which zooms the window.
      if event.clickCount > 1 { super.mouseDown(with: event) } else { dragWindow(event) }
      return
    }
    if event.clickCount >= 3 {
      selection = layout.paragraphRange(at: index).map(TextSelection.init)
    } else if event.clickCount == 2 {
      selection = layout.wordRange(at: index).map(TextSelection.init)
    } else if event.modifierFlags.contains(.shift), let anchor = selection?.anchor {
      selection = TextSelection(anchor: anchor, head: index)
    } else {
      selection = TextSelection(anchor: index, head: index)
    }
  }

  override func mouseDragged(with event: NSEvent) {
    guard let anchor = selection?.anchor, let index = layout?.characterIndex(at: convert(event.locationInWindow, from: nil)) else { return }
    selection = TextSelection(anchor: anchor, head: index)
  }

  override func mouseUp(with event: NSEvent) {
    if selection?.isEmpty == true { selection = nil }
  }

  override func selectAll(_ sender: Any?) {
    guard case .reading = model.state, let layout = currentLayout() else { return }
    selection = TextSelection(layout.wholeTextRange)
  }

  override func validRequestor(forSendType sendType: NSPasteboard.PasteboardType?, returnType: NSPasteboard.PasteboardType?) -> Any? {
    if returnType == nil, sendType == .string, selectedText != nil { return self }
    return super.validRequestor(forSendType: sendType, returnType: returnType)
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
      if focusedMark != nil { focusedMark = nil } else if selection != nil { selection = nil } else { super.keyDown(with: event) }
    default:
      super.keyDown(with: event)
    }
  }

  override func scrollWheel(with event: NSEvent) {
    guard case .reading = model.state else {
      super.scrollWheel(with: event)
      return
    }
    let dx = event.isDirectionInvertedFromDevice ? event.scrollingDeltaX : -event.scrollingDeltaX
    let dy = event.scrollingDeltaY
    guard let turn = swipe.feed(deltaX: dx, deltaY: dy, phase: event.phase, momentum: event.momentumPhase) else { return }
    if mode.isPaged {
      turnPage(turn)
    } else if let layout = currentLayout() {
      // A swipe with no pages to turn says why, instead of looking broken.
      flash(FooterText.noPages(everythingShown: layout.k >= (model.document?.sentences.count ?? 0)))
      if Preferences.shared.haptics { performHaptic(.generic) }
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

extension FoldView: NSServicesMenuRequestor {
  func writeSelection(to pasteboard: NSPasteboard, types: [NSPasteboard.PasteboardType]) -> Bool {
    guard types.contains(.string), let text = selectedText else { return false }
    pasteboard.clearContents()
    return pasteboard.setString(text, forType: .string)
  }
}
