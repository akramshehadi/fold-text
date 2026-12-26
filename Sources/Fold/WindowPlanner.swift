import AppKit
import FoldCore

struct WindowPlanner {
  let engine: FoldLayoutEngine
  let fold: Fold
  let style: FoldLayoutStyle
  let bounds: CGSize

  private var minimum: CGSize { FoldLayoutMetrics.minWindow }

  private func fit(_ size: CGSize) -> Int {
    engine.layout(fold: fold, size: size, style: style, allowDisplay: false).k
  }

  private func minimalHeight(forFit target: Int, width: CGFloat, atLeast low: CGFloat) -> CGFloat? {
    let ceiling = bounds.height
    var lo = max(low, minimum.height)
    guard lo <= ceiling else { return nil }
    if fit(CGSize(width: width, height: lo)) >= target { return lo }
    guard fit(CGSize(width: width, height: ceiling)) >= target else { return nil }
    var hi = ceiling
    while hi - lo > 4 {
      let mid = ((lo + hi) / 2).rounded()
      if fit(CGSize(width: width, height: mid)) >= target { hi = mid } else { lo = mid }
    }
    return hi
  }

  private static func columnWidths() -> [CGFloat] {
    var widths = (1...16).map { FoldLayoutMetrics.width(forColumns: $0) }
    widths.append(2 * FoldLayoutMetrics.margin + FoldLayoutMetrics.maxSingleColumn)
    return Array(Set(widths)).sorted()
  }

  /// Narrowest width that reaches the goal without the window turning into a tower; widths are tried
  /// from `width` outward, and the squarest result wins when none is comfortably landscape.
  private func comfortable(goal: Int, width: CGFloat, atLeast low: CGFloat) -> CGSize? {
    let wider = WindowPlanner.columnWidths().filter { $0 > width + 1 && $0 <= bounds.width }
    var best: CGSize?
    for candidate in [min(width, bounds.width)] + wider {
      guard let height = minimalHeight(forFit: goal, width: candidate, atLeast: low) else { continue }
      let size = CGSize(width: candidate, height: height)
      if height <= candidate * 0.9 { return size }
      if best.map({ height / candidate < $0.height / $0.width }) ?? true { best = size }
    }
    return best
  }

  func growing(to target: Int, from size: CGSize) -> CGSize {
    let goal = min(max(target, 1), fold.count)
    if let found = comfortable(goal: goal, width: size.width, atLeast: size.height) { return found }
    let widest = WindowPlanner.columnWidths().last { $0 <= bounds.width } ?? size.width
    return CGSize(width: max(size.width, widest), height: bounds.height)
  }

  func shrinking(to target: Int, from size: CGSize) -> CGSize {
    let goal = max(1, target)
    let narrower = WindowPlanner.columnWidths().filter { $0 < size.width - 1 && $0 >= 300 }.reversed()
    var best = size
    for width in [size.width] + Array(narrower) {
      let height = minimalHeight(forFit: goal, width: width, atLeast: minimum.height) ?? min(size.height, bounds.height)
      best = CGSize(width: width, height: height)
      let reached = fit(best)
      if Double(reached) <= max(Double(goal) + 1, Double(goal) * 1.35) { return best }
    }
    return best
  }

  /// The roomiest small window whose body-size fit is a single sentence, so it can be set in display type.
  func oneSentence() -> CGSize {
    let candidates: [CGSize] = [
      CGSize(width: 420, height: 230), CGSize(width: 380, height: 230), CGSize(width: 380, height: 200),
      CGSize(width: 360, height: 180), CGSize(width: 340, height: 170), CGSize(width: 300, height: 160),
    ]
    return candidates.first { fit($0) == 1 } ?? minimum
  }

  enum Everything: Equatable {
    /// The whole text fits at once in a window of this size.
    case fits(CGSize)
    /// It does not fit any window the bounds allow; this is the largest one, and the text turns pages in it.
    case pages(CGSize)
  }

  func everything(startingAt width: CGFloat, atLeast height: CGFloat) -> Everything {
    let goal = max(1, fold.count)
    if let found = comfortable(goal: goal, width: width, atLeast: height) { return .fits(found) }
    let widest = WindowPlanner.columnWidths().last { $0 <= bounds.width } ?? width
    return .pages(CGSize(width: max(width, widest), height: bounds.height))
  }

  func exactly(_ target: Int, startingAt width: CGFloat) -> CGSize {
    let goal = min(max(target, 1), fold.count)
    if let found = comfortable(goal: goal, width: width, atLeast: minimum.height) { return found }
    let widest = WindowPlanner.columnWidths().last { $0 <= bounds.width } ?? width
    return CGSize(width: max(width, widest), height: bounds.height)
  }
}

enum WindowGeometry {
  static func frameToRemember(current: NSRect, isFullScreen: Bool, beforeFullScreen: NSRect?) -> NSRect {
    isFullScreen ? (beforeFullScreen ?? current) : current
  }

  static func frame(contentSize: CGSize, anchoredTopLeftOf current: NSRect, within visible: NSRect) -> NSRect {
    let width = min(max(contentSize.width, FoldLayoutMetrics.minWindow.width), visible.width)
    let height = min(max(contentSize.height, FoldLayoutMetrics.minWindow.height), visible.height)
    var x = current.minX
    var top = current.maxY
    x = min(max(x, visible.minX), visible.maxX - width)
    top = min(max(top, visible.minY + height), visible.maxY)
    return NSRect(x: x, y: top - height, width: width, height: height)
  }
}
