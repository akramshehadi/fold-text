import Foundation

/// Where each page of a fully shown text begins. Pages cover every sentence once, in order.
public struct Pagination: Equatable, Sendable {
  public let starts: [Int]
  public let sentenceCount: Int

  public init(starts: [Int], sentenceCount: Int) {
    self.starts = starts
    self.sentenceCount = sentenceCount
  }

  public var pageCount: Int { starts.count }

  public func range(ofPage page: Int) -> Range<Int> {
    guard starts.indices.contains(page) else { return 0..<0 }
    let end = page + 1 < starts.count ? starts[page + 1] : sentenceCount
    return starts[page]..<end
  }

  /// The page holding `sentence`, clamped to the text so a stale anchor still lands somewhere sensible.
  public func page(containing sentence: Int) -> Int {
    guard !starts.isEmpty else { return 0 }
    var lo = 0
    var hi = starts.count - 1
    while lo < hi {
      let mid = (lo + hi + 1) / 2
      if starts[mid] <= sentence { lo = mid } else { hi = mid - 1 }
    }
    return lo
  }
}
