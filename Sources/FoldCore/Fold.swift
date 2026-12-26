import Foundation

public struct HiddenRun: Equatable, Sendable {
  public let range: Range<Int>
  public let afterVisible: Int?

  public init(range: Range<Int>, afterVisible: Int?) {
    self.range = range
    self.afterVisible = afterVisible
  }

  public var count: Int { range.count }
}

public struct Fold: Equatable, Sendable {
  public let count: Int
  public let ranking: Ranking
  public var pinned: Set<Int> = []

  public init(count: Int, ranking: Ranking) {
    self.count = max(0, count)
    var seen = Set<Int>()
    var order = ranking.order.filter { $0 >= 0 && $0 < count && seen.insert($0).inserted }
    if order.count < count { order += (0..<count).filter { !seen.contains($0) } }
    self.ranking = Ranking(order: order)
  }

  public func visible(_ k: Int) -> [Int] {
    let pins = pinned.filter { $0 >= 0 && $0 < count }
    var shown = pins
    var budget = min(max(k, 0), count) - pins.count
    if budget > 0 {
      for index in ranking.order where !pins.contains(index) {
        shown.insert(index)
        budget -= 1
        if budget == 0 { break }
      }
    }
    return shown.sorted()
  }

  public func hiddenRuns(_ k: Int) -> [HiddenRun] {
    var runs: [HiddenRun] = []
    var cursor = 0
    var previous: Int?
    for index in visible(k) {
      if index > cursor { runs.append(HiddenRun(range: cursor..<index, afterVisible: previous)) }
      cursor = index + 1
      previous = index
    }
    if cursor < count { runs.append(HiddenRun(range: cursor..<count, afterVisible: previous)) }
    return runs
  }

  public mutating func unfold(_ run: HiddenRun) {
    for index in run.range where index >= 0 && index < count { pinned.insert(index) }
  }

  public mutating func refoldAll() {
    pinned.removeAll()
  }
}
