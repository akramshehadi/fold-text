import NaturalLanguage
import XCTest
@testable import FoldCore

private final class CallCounter: @unchecked Sendable {
  private let lock = NSLock()
  private var value = 0

  func bump() {
    lock.lock()
    value += 1
    lock.unlock()
  }

  var count: Int {
    lock.lock()
    defer { lock.unlock() }
    return value
  }
}

private struct CountingEmbedder: Embedder {
  let calls = CallCounter()

  func vectors(for sentences: [String]) -> [[Double]]? {
    calls.bump()
    return LexicalEmbedder().vectors(for: sentences)
  }
}

final class LargeDocumentTests: XCTestCase {
  func testFiveThousandSentenceDocumentRanksInTimeAsFullPermutation() {
    let document = Document(text: Synthetic.text(sentences: 5000, perParagraph: 6, seed: 21))
    XCTAssertEqual(document.sentences.count, 5000)
    let start = Date()
    let ranking = Ranker.rank(document, embedder: NLSentenceEmbedder(language: .english))
    let elapsed = Date().timeIntervalSince(start)
    XCTAssertEqual(ranking.order.sorted(), Array(0..<document.sentences.count))
    XCTAssertLessThan(elapsed, 10, "ranking 5000 sentences took \(elapsed) s")
  }

  func testTextsAboveTheSemanticLimitSkipTheSentenceModel() {
    let document = Document(text: Synthetic.text(sentences: Ranker.semanticLimit + 50, seed: 5))
    let embedder = CountingEmbedder()
    let ranking = Ranker.rank(document, embedder: embedder)
    XCTAssertEqual(embedder.calls.count, 0)
    XCTAssertEqual(ranking.order.sorted(), Array(0..<document.sentences.count))
  }

  func testTextsAtTheSemanticLimitStillUseTheSentenceModel() {
    let document = Document(text: Synthetic.text(sentences: Ranker.semanticLimit, seed: 5))
    let embedder = CountingEmbedder()
    _ = Ranker.rank(document, embedder: embedder)
    XCTAssertEqual(embedder.calls.count, 1)
  }

  func testRankingOfLongTextReportsProgressMonotonically() {
    let document = Document(text: Synthetic.text(sentences: 2600, seed: 9))
    var values: [Double] = []
    _ = Ranker.rank(document, embedder: CountingEmbedder(), progress: { values.append($0) })
    XCTAssertEqual(values, values.sorted())
    XCTAssertEqual(values.last ?? 0, 1, accuracy: 1e-9)
  }

  func testParallelSentenceEmbeddingMatchesSequential() throws {
    let embedding = try XCTUnwrap(NLEmbedding.sentenceEmbedding(for: .english), "sentence model unavailable")
    let sentences = Document(text: Synthetic.text(sentences: 150, seed: 2)).sentences.map(\.text)
    let parallel = try XCTUnwrap(NLSentenceEmbedder(language: .english).vectors(for: sentences))
    let zero = [Double](repeating: 0, count: embedding.dimension)
    let sequential = sentences.map { embedding.vector(for: $0) ?? zero }
    XCTAssertEqual(parallel, sequential)
  }

  func testParallelEmbeddingProgressIsMonotonicAndComplete() throws {
    try XCTSkipIf(NLEmbedding.sentenceEmbedding(for: .english) == nil, "sentence model unavailable")
    let sentences = Document(text: Synthetic.text(sentences: 300, seed: 4)).sentences.map(\.text)
    var values: [Double] = []
    _ = NLSentenceEmbedder(language: .english).vectors(for: sentences, progress: { values.append($0) })
    XCTAssertEqual(values, values.sorted())
    XCTAssertEqual(values.last ?? 0, 1, accuracy: 1e-9)
  }
}
