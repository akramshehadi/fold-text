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

  func growing(to target: Int, from size: CGSize) -> CGSize {
    let goal = min(max(target, 1), fold.count)
    let wider = WindowPlanner.columnWidths().filter { $0 > size.width + 1 && $0 <= bounds.width }
    for width in [min(size.width, bounds.width)] + wider {
      if let height = minimalHeight(forFit: goal, width: width, atLeast: size.height) {
        return CGSize(width: width, height: height)
      }
    }
    return CGSize(width: max(size.width, wider.last ?? size.width), height: bounds.height)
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

  func exactly(_ target: Int, startingAt width: CGFloat) -> CGSize {
    let goal = min(max(target, 1), fold.count)
    let wider = WindowPlanner.columnWidths().filter { $0 > width + 1 && $0 <= bounds.width }
    for candidate in [min(width, bounds.width)] + wider {
      if let height = minimalHeight(forFit: goal, width: candidate, atLeast: minimum.height) {
        return CGSize(width: candidate, height: height)
      }
    }
    return CGSize(width: max(width, wider.last ?? width), height: bounds.height)
  }
}

enum WindowGeometry {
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
