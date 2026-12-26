import AppKit
import FoldCore

/// How the text is laid out. `.folded` is the ranked layout; `.paged` shows everything, a page at a time, and
/// remembers the sentence the current page starts with so a resize or a text size change can repaginate around it.
enum ReadingMode: Equatable {
  case folded
  case paged(documentID: Int, firstSentence: Int)

  var isPaged: Bool {
    if case .paged = self { return true }
    return false
  }
}

struct PageInfo: Equatable {
  let index: Int
  let count: Int

  var number: Int { index + 1 }
}

enum PageTurn: Equatable {
  case next, previous, first, last

  init?(keyCode: UInt16, shift: Bool) {
    switch keyCode {
    case 49: self = shift ? .previous : .next
    case 124, 121: self = .next
    case 123, 116: self = .previous
    case 115: self = .first
    case 119: self = .last
    default: return nil
    }
  }

  func target(from page: Int, pages: Int) -> Int {
    switch self {
    case .next: return min(pages - 1, page + 1)
    case .previous: return max(0, page - 1)
    case .first: return 0
    case .last: return max(0, pages - 1)
    }
  }
}

struct PageTransition {
  static let duration: CFTimeInterval = 0.18

  /// The page being faded out; nil when a second turn arrives mid-fade and the new page simply fades in.
  let outgoing: FoldLayoutResult?
  let start: CFTimeInterval

  func isFinished(at now: CFTimeInterval) -> Bool { now - start >= PageTransition.duration }

  /// The page to draw and its opacity: the old page fades out over the first half, the new one in over the second.
  func frame(at now: CFTimeInterval) -> (showsOutgoing: Bool, alpha: CGFloat) {
    let progress = min(1, max(0, (now - start) / PageTransition.duration))
    if outgoing != nil, progress < 0.5 { return (true, CGFloat(1 - 2 * progress)) }
    return (false, CGFloat(min(1, max(0, (progress - 0.5) * 2))))
  }
}

/// Turns a two-finger swipe or scroll, along either axis, into at most one page turn per gesture; momentum is ignored.
struct SwipeAccumulator {
  static let threshold: CGFloat = 36

  private var x: CGFloat = 0
  private var y: CGFloat = 0
  private var spent = false

  /// `deltaX` is positive when the fingers move right; `deltaY` is negative when the reader scrolls on through the text.
  mutating func feed(deltaX: CGFloat, deltaY: CGFloat, phase: NSEvent.Phase, momentum: NSEvent.Phase) -> PageTurn? {
    guard momentum.isEmpty else { return nil }
    let continuous = !phase.isEmpty
    if phase.contains(.began) || phase.contains(.mayBegin) { reset() }
    x += deltaX
    y += deltaY
    var turn: PageTurn?
    if !spent, abs(x) >= SwipeAccumulator.threshold, abs(x) > abs(y) * 1.5 {
      turn = x < 0 ? .next : .previous
    } else if !spent, abs(y) >= SwipeAccumulator.threshold, abs(y) > abs(x) * 1.5 {
      turn = y < 0 ? .next : .previous
    }
    if turn != nil {
      if continuous { spent = true } else { reset() }
    }
    if phase.contains(.ended) || phase.contains(.cancelled) { reset() }
    return turn
  }

  private mutating func reset() {
    x = 0
    y = 0
    spent = false
  }
}
