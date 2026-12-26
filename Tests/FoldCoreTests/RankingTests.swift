import XCTest
@testable import FoldCore

final class RankingTests: XCTestCase {
  private let spec: Set<String> = [
    "this", "that", "these", "those", "it", "he", "she", "they", "his", "her", "their", "its", "however", "but",
    "so", "and", "or", "yet", "then", "also", "instead", "still", "together", "none", "here", "there", "such",
    "both", "neither", "nor", "otherwise", "thus", "therefore", "meanwhile", "moreover", "furthermore", "indeed", "if"
  ]

  private func sample() throws -> Document {
    Document(text: try Fixtures.text("sample.txt"))
  }

  private func firstWord(_ s: String) -> String {
    let word = s.split(separator: " ").first.map(String.init) ?? ""
    return word.lowercased().trimmingCharacters(in: .punctuationCharacters)
  }

  private func assertAnaphora(_ document: Document, file: StaticString = #filePath, line: UInt = #line) {
    let ranking = Ranker.rank(document, embedder: LexicalEmbedder())
    let fold = Fold(count: document.sentences.count, ranking: ranking)
    var previous: [Int: Int] = [:]
    var last: Int?
    for s in document.sentences where !s.isHeading {
      if let last { previous[s.index] = last }
      last = s.index
    }
    for k in 1...document.sentences.count {
      let shown = Set(fold.visible(k))
      for index in shown where spec.contains(firstWord(document.sentences[index].text)) {
        guard let parent = previous[index] else { continue }
        XCTAssertTrue(shown.contains(parent), "k=\(k): sentence \(index) shown without \(parent)", file: file, line: line)
      }
    }
  }

  func testRankingIsPermutation() throws {
    let document = try sample()
    let ranking = Ranker.rank(document, embedder: LexicalEmbedder())
    XCTAssertEqual(ranking.order.sorted(), Array(0..<document.sentences.count))
  }

  func testRankingIsDeterministic() throws {
    let document = try sample()
    let a = Ranker.rank(document, embedder: LexicalEmbedder())
    let b = Ranker.rank(document, embedder: LexicalEmbedder())
    XCTAssertEqual(a, b)
  }

  func testLeadSentenceComesFirstOnSample() throws {
    let document = try sample()
    let ranking = Ranker.rank(document, embedder: LexicalEmbedder())
    XCTAssertEqual(ranking.order.first, 0)
  }

  func testAnaphoraRuleOnSample() throws {
    assertAnaphora(try sample())
  }

  func testAnaphoraRuleOnSynthetic() {
    assertAnaphora(Document(text: Synthetic.text(sentences: 120, perParagraph: 6, seed: 11)))
  }

  func testFallsBackWhenEmbedderReturnsNil() throws {
    let document = try sample()
    let fallback = Ranker.rank(document, embedder: StubEmbedder(rows: nil))
    let lexical = Ranker.rank(document, embedder: LexicalEmbedder())
    XCTAssertEqual(fallback, lexical)
  }

  func testStubEmbedderIsHonoured() throws {
    let document = try sample()
    let rows = (0..<document.sentences.count).map { i in (0..<8).map { Double(($0 + i) % 5) + 1 } }
    let ranking = Ranker.rank(document, embedder: StubEmbedder(rows: rows))
    XCTAssertEqual(ranking.order.sorted(), Array(0..<document.sentences.count))
  }

  func testHeadingsNeverAppearWithoutASentenceOfTheirSection() throws {
    let document = Document(text: try Fixtures.text("sample.md"))
    XCTAssertTrue(document.sentences.contains(where: \.isHeading))
    let ranking = Ranker.rank(document, embedder: LexicalEmbedder())
    let fold = Fold(count: document.sentences.count, ranking: ranking)
    let sentences = document.sentences
    for k in 1...sentences.count {
      let shown = Set(fold.visible(k))
      for index in shown where sentences[index].isHeading {
        let section = sentences[(index + 1)...].prefix { !$0.isHeading }
        XCTAssertTrue(section.contains { shown.contains($0.index) }, "k=\(k): heading \(index) shown alone")
      }
    }
  }

  func testHeadingIsPlacedRightAfterFirstChosenSentenceOfItsSection() {
    let blocks = [
      TextBlock(text: "Opening", isHeading: true),
      TextBlock(text: "The opening paragraph explains the whole idea in plain words. It then adds a second supporting sentence here."),
      TextBlock(text: "Middle", isHeading: true),
      TextBlock(text: "The middle section covers an entirely different subject about gardens and soil. It continues with more garden detail for good measure.")
    ]
    let document = Document(blocks: blocks)
    let ranking = Ranker.rank(document, embedder: LexicalEmbedder())
    for (position, index) in ranking.order.enumerated() where document.sentences[index].isHeading {
      XCTAssertGreaterThan(position, 0)
      let before = ranking.order[position - 1]
      XCTAssertFalse(document.sentences[before].isHeading)
      XCTAssertEqual(before, index + 1, "heading must follow the first sentence of its section it precedes")
    }
  }

  func testDuplicatedSentenceNotTwiceInTopFive() {
    var lines: [String] = []
    let topics = ["harbor", "orchard", "foundry", "meadow", "glacier", "library", "kitchen", "railway", "theatre", "market"]
    for (i, topic) in topics.enumerated() {
      lines.append("The \(topic) was quiet on morning number \(i) and nobody walked past the \(topic) gate.")
      lines.append("A keeper of the \(topic) wrote down what happened there in the ledger kept for \(topic) records.")
      lines.append("Later the \(topic) filled with visitors who talked about weather, prices and the long road home.")
    }
    let duplicate = "Everything the essay argues comes down to one claim about the size of a window and its text."
    lines[4] = duplicate
    lines[19] = duplicate
    let document = Document(text: lines.joined(separator: " "))
    XCTAssertEqual(document.sentences.count, 30)
    let ranking = Ranker.rank(document, embedder: LexicalEmbedder())
    let top = ranking.order.prefix(5).map { document.sentences[$0].text }
    XCTAssertLessThanOrEqual(top.filter { $0 == duplicate }.count, 1)
  }

  func testLeadRankingFirstSentencesOfParagraphsComeFirst() throws {
    let document = try sample()
    let ranking = Ranker.leadRanking(document)
    XCTAssertEqual(ranking.order.sorted(), Array(0..<document.sentences.count))
    let paragraphs = Set(document.sentences.map(\.paragraph)).count
    let head = ranking.order.prefix(paragraphs).map { document.sentences[$0].indexInParagraph }
    XCTAssertTrue(head.allSatisfy { $0 == 0 })
  }

  func testEmptyAndTinyDocuments() {
    XCTAssertEqual(Ranker.rank(Document(text: ""), embedder: LexicalEmbedder()).order, [])
    XCTAssertEqual(Ranker.rank(Document(text: "Only one sentence here."), embedder: LexicalEmbedder()).order, [0])
    XCTAssertEqual(Ranker.leadRanking(Document(text: "")).order, [])
  }

  func testProgressIsMonotonicAndFinishesAtOne() throws {
    let document = Document(text: Synthetic.text(sentences: 900, seed: 3))
    var values: [Double] = []
    _ = Ranker.rank(document, embedder: LexicalEmbedder(), progress: { values.append($0) })
    XCTAssertFalse(values.isEmpty)
    XCTAssertEqual(values, values.sorted())
    XCTAssertEqual(values.last ?? 0, 1, accuracy: 1e-9)
    XCTAssertTrue(values.allSatisfy { $0 >= 0 && $0 <= 1 })
  }

  func testLexicalEmbedderRowsHaveEqualLength() {
    let rows = LexicalEmbedder().vectors(for: ["alpha beta gamma delta", "epsilon zeta eta theta", "alpha zeta"])
    XCTAssertEqual(rows?.count, 3)
    XCTAssertEqual(Set(rows?.map(\.count) ?? []).count, 1)
  }
}
