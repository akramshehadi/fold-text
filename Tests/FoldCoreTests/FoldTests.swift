import XCTest
@testable import FoldCore

final class FoldTests: XCTestCase {
  private func makeFold(_ n: Int = 40, seed: UInt64 = 5) -> Fold {
    var rng = SeededGenerator(seed: seed)
    var order = Array(0..<n)
    for i in stride(from: n - 1, to: 0, by: -1) { order.swapAt(i, rng.below(i + 1)) }
    return Fold(count: n, ranking: Ranking(order: order))
  }

  func testVisibleSetsNestAcrossAllK() {
    let fold = makeFold()
    var previous = Set<Int>()
    for k in 0...fold.count {
      let shown = Set(fold.visible(k))
      XCTAssertTrue(previous.isSubset(of: shown), "k=\(k)")
      previous = shown
    }
    XCTAssertEqual(previous, Set(0..<fold.count))
  }

  func testVisibleIsSortedAndSizedToK() {
    let fold = makeFold()
    for k in 0...fold.count {
      let shown = fold.visible(k)
      XCTAssertEqual(shown, shown.sorted())
      XCTAssertEqual(shown.count, k)
    }
    XCTAssertEqual(fold.visible(999).count, fold.count)
    XCTAssertEqual(fold.visible(-3).count, 0)
  }

  func testVisibleIsTopOfRanking() {
    let fold = makeFold()
    XCTAssertEqual(Set(fold.visible(7)), Set(fold.ranking.order.prefix(7)))
  }

  func testPinnedAlwaysIncluded() {
    var fold = makeFold()
    let last = fold.ranking.order.last!
    fold.pinned = [last, fold.ranking.order[fold.count - 2]]
    for k in 0...fold.count {
      let shown = fold.visible(k)
      XCTAssertTrue(shown.contains(last), "k=\(k)")
      XCTAssertEqual(shown, shown.sorted())
    }
    XCTAssertEqual(fold.visible(1).count, 2)
    XCTAssertEqual(fold.visible(5).count, 5)
  }

  func testHiddenRunsPartitionExactlyTheHiddenSentences() {
    var fold = makeFold()
    fold.pinned = [3, 17]
    for k in 0...fold.count {
      let shown = Set(fold.visible(k))
      let runs = fold.hiddenRuns(k)
      var covered = Set<Int>()
      for run in runs {
        XCTAssertFalse(run.range.isEmpty)
        for i in run.range {
          XCTAssertTrue(covered.insert(i).inserted, "overlap at \(i)")
        }
      }
      XCTAssertEqual(covered, Set(0..<fold.count).subtracting(shown), "k=\(k)")
      XCTAssertEqual(runs.map(\.range.lowerBound), runs.map(\.range.lowerBound).sorted())
    }
  }

  func testRunsAreMaximalAndReportThePrecedingVisibleSentence() {
    let fold = Fold(count: 6, ranking: Ranking(order: [1, 4, 0, 2, 3, 5]))
    let runs = fold.hiddenRuns(2)
    XCTAssertEqual(runs, [
      HiddenRun(range: 0..<1, afterVisible: nil),
      HiddenRun(range: 2..<4, afterVisible: 1),
      HiddenRun(range: 5..<6, afterVisible: 4)
    ])
    XCTAssertEqual(runs[1].count, 2)
  }

  func testNothingHiddenWhenEverythingVisible() {
    let fold = makeFold()
    XCTAssertTrue(fold.hiddenRuns(fold.count).isEmpty)
  }

  func testWholeDocumentIsOneRunAtZero() {
    let fold = makeFold(10)
    XCTAssertEqual(fold.hiddenRuns(0), [HiddenRun(range: 0..<10, afterVisible: nil)])
  }

  func testUnfoldThenRefoldAllRoundTrips() {
    var fold = makeFold()
    let before = fold.visible(6)
    let runs = fold.hiddenRuns(6)
    fold.unfold(runs[0])
    let unfolded = fold.visible(6)
    XCTAssertTrue(Set(runs[0].range).isSubset(of: Set(unfolded)))
    XCTAssertTrue(Set(before).isSubset(of: Set(unfolded)) || unfolded.count >= before.count)
    fold.refoldAll()
    XCTAssertTrue(fold.pinned.isEmpty)
    XCTAssertEqual(fold.visible(6), before)
  }

  func testUnfoldedRunDisappearsFromHiddenRuns() {
    var fold = makeFold()
    let runs = fold.hiddenRuns(8)
    fold.unfold(runs[0])
    let after = fold.hiddenRuns(8)
    XCTAssertFalse(after.contains { $0.range.overlaps(runs[0].range) })
  }

  func testMalformedRankingIsRepairedIntoPermutation() {
    let fold = Fold(count: 5, ranking: Ranking(order: [3, 3, 9, -1, 1]))
    XCTAssertEqual(fold.ranking.order.sorted(), [0, 1, 2, 3, 4])
    XCTAssertEqual(Array(fold.ranking.order.prefix(2)), [3, 1])
  }

  func testEmptyFold() {
    let fold = Fold(count: 0, ranking: Ranking(order: []))
    XCTAssertEqual(fold.visible(3), [])
    XCTAssertEqual(fold.hiddenRuns(3), [])
  }
}
