import AppKit
import FoldCore

final class FoldAccessibilityElement: NSAccessibilityElement {
  var onPress: (() -> Void)?

  override func accessibilityPerformPress() -> Bool {
    guard let onPress else { return false }
    onPress()
    return true
  }
}

extension FoldView {
  override func isAccessibilityElement() -> Bool { true }

  override func accessibilityRole() -> NSAccessibility.Role? { .group }

  override func accessibilityLabel() -> String? {
    model.title ?? "Fold"
  }

  override func accessibilityValue() -> Any? {
    guard let document = model.document, let visible = currentLayout()?.visible, mode.isPaged else { return nil }
    return FoldText.plain(document.sentences, indices: visible)
  }

  override func accessibilityChildren() -> [Any]? {
    guard let window else { return [] }
    func screenFrame(_ rect: NSRect) -> NSRect {
      window.convertToScreen(convert(rect, to: nil))
    }
    func element(_ role: NSAccessibility.Role, label: String, rect: NSRect) -> FoldAccessibilityElement {
      let item = FoldAccessibilityElement()
      item.setAccessibilityRole(role)
      item.setAccessibilityLabel(label)
      item.setAccessibilityParent(self)
      item.setAccessibilityFrame(screenFrame(rect))
      return item
    }
    switch model.state {
    case .reading(let document, _, _):
      guard let layout = currentLayout() else { return [] }
      var children: [Any] = []
      for entry in layout.sentences {
        guard let sentence = document.sentences[safe: entry.index] else { continue }
        children.append(element(.staticText, label: sentence.text, rect: entry.rect))
      }
      for mark in layout.marks {
        let count = mark.run.count
        let item = element(.button, label: "\(count) \(count == 1 ? "sentence" : "sentences") folded. Unfold.", rect: markHitRect(mark))
        item.onPress = { [weak self] in
          guard let self else { return }
          self.delegate?.foldView(self, unfold: mark.run)
        }
        children.append(item)
      }
      let footer = NSRect(x: FoldLayoutMetrics.margin, y: bounds.height - FoldLayoutMetrics.footer, width: max(0, bounds.width - 2 * FoldLayoutMetrics.margin), height: FoldLayoutMetrics.footer)
      children.append(element(.staticText, label: footerText(for: layout), rect: footer))
      return children
    case .empty:
      return [element(.staticText, label: "Drop a text here. Or paste, or press Command O.", rect: bounds)]
    case .fetching(let host):
      return [element(.staticText, label: "Fetching \(host)", rect: bounds)]
    case .failed(let message, let suggestion):
      return [element(.staticText, label: "\(message) \(suggestion)", rect: bounds)]
    }
  }
}
