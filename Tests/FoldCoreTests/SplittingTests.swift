import XCTest
@testable import FoldCore

final class SplittingTests: XCTestCase {
  private func texts(_ source: String) -> [String] {
    Document(text: source).sentences.map(\.text)
  }

  func testPlainSentencesSplit() {
    XCTAssertEqual(
      texts("The first sentence is here. The second one follows it. And a third closes the thought."),
      ["The first sentence is here.", "The second one follows it.", "And a third closes the thought."]
    )
  }

  func testAbbreviationsDoNotSplit() {
    let result = texts("Dr. Smith met Mr. Jones at the station, e.g. last week. They talked about the plan for hours.")
    XCTAssertEqual(result.count, 2)
    XCTAssertTrue(result[0].hasPrefix("Dr. Smith met Mr. Jones"))
    XCTAssertTrue(result[0].hasSuffix("last week."))
  }

  func testAFullStopInsideBracketsDoesNotEndTheSentence() {
    let result = texts("He taught at Vassar College (lecturer in sociology; c. 1964. to 1966) and later at Swarthmore. The second sentence stands alone here.")
    XCTAssertEqual(result.count, 2)
    XCTAssertTrue(result[0].hasSuffix("at Swarthmore."))
  }

  func testAStrayBracketDoesNotSwallowTheParagraph() {
    let result = texts("This one opens (a bracket and never closes it. A second sentence follows here. A third sentence follows that. A fourth sentence ends the run. A fifth is still its own.")
    XCTAssertGreaterThanOrEqual(result.count, 3)
  }

  func testInitialsDoNotSplit() {
    let result = texts("He met J. R. Doe in the capital yesterday. The meeting went well for everyone involved.")
    XCTAssertEqual(result.count, 2)
    XCTAssertTrue(result[0].contains("J. R. Doe"))
  }

  func testQuotedQuestionStaysWithAttribution() {
    let result = texts("\"Is this really the plan?\" he asked quietly. Nobody answered him for a long while.")
    XCTAssertEqual(result.count, 2)
    XCTAssertTrue(result[0].contains("he asked quietly."))
  }

  func testHardWrappedLinesAreRejoined() {
    let wrapped = """
    Folding is not summarizing. A folded text is the original with
    pieces put away, and nothing on the screen was ever invented
    by a model along the way. It reads like the author wrote it.
    """
    let result = texts(wrapped)
    XCTAssertEqual(result.count, 3)
    XCTAssertEqual(result[1], "A folded text is the original with pieces put away, and nothing on the screen was ever invented by a model along the way.")
  }

  func testBlankLinesSeparateParagraphs() {
    let document = Document(text: "First paragraph has this sentence.\n\nSecond paragraph has that one.")
    XCTAssertEqual(document.sentences.map(\.paragraph), [0, 1])
    XCTAssertEqual(document.sentences.map(\.indexInParagraph), [0, 0])
  }

  func testIndicesAreSequentialAndParagraphsMonotonic() {
    let document = Document(text: try! Fixtures.text("sample.txt"))
    XCTAssertEqual(document.sentences.map(\.index), Array(0..<document.sentences.count))
    let paragraphs = document.sentences.map(\.paragraph)
    XCTAssertEqual(paragraphs, paragraphs.sorted())
  }

  func testWhitespaceIsCollapsed() {
    let result = texts("Too   many    spaces\there. And a\u{00A0}non-breaking one follows.")
    XCTAssertEqual(result.first, "Too many spaces here.")
    XCTAssertFalse(result.joined().contains("  "))
  }

  func testEmptyAndWhitespaceOnlyGiveNoSentences() {
    XCTAssertEqual(Document(text: "").sentences.count, 0)
    XCTAssertEqual(Document(text: "   \n\n \t \n").sentences.count, 0)
  }

  func testSingleSentence() {
    let document = Document(text: "Just one sentence lives here.")
    XCTAssertEqual(document.sentences.map(\.text), ["Just one sentence lives here."])
  }

  func testUnicodeAndEmojiSurvive() {
    let result = texts("Café Müller opened on Königsallee in 1982 \u{1F389}. Das Wetter war schön und die Gäste kamen früh.")
    XCTAssertEqual(result.count, 2)
    XCTAssertTrue(result[0].contains("Café Müller"))
    XCTAssertTrue(result[0].contains("\u{1F389}"))
  }

  func testShortFragmentsAreMerged() {
    let result = texts("This is the opening sentence of the paragraph. Really? Yes, the whole thing is true and checked.")
    XCTAssertFalse(result.contains("Really?"))
  }

  func testMarkdownStripping() throws {
    let document = Document(text: try Fixtures.text("sample.md"))
    let all = document.sentences.map(\.text).joined(separator: "\n")
    XCTAssertFalse(all.contains("**"))
    XCTAssertFalse(all.contains("]("))
    XCTAssertFalse(all.contains("`"))
    XCTAssertFalse(all.contains("https://"))
    XCTAssertTrue(all.contains("Folding is not summarizing."))
    XCTAssertTrue(all.contains("see the essay for more"))
    let headings = document.sentences.filter(\.isHeading).map(\.text)
    XCTAssertTrue(headings.contains("Why it works"), "headings: \(headings)")
  }

  func testMarkdownBulletsAreOwnSentences() throws {
    let document = Document(text: try Fixtures.text("sample.md"))
    let texts = document.sentences.map(\.text)
    XCTAssertTrue(texts.contains("Every word on screen is the author's own words."))
    XCTAssertTrue(texts.contains("Nothing is invented by a model along the way."))
  }

  func testPlainTextHasNoHeadings() throws {
    let document = Document(text: try Fixtures.text("sample.txt"))
    XCTAssertFalse(document.sentences.isEmpty)
    XCTAssertTrue(document.sentences.allSatisfy { !$0.isHeading })
  }

  func testLanguageDetection() throws {
    let document = Document(text: try Fixtures.text("sample.txt"))
    XCTAssertEqual(document.language?.rawValue, "en")
  }

  func testLargeDocumentSplitsAndRanksWithinBound() {
    let source = Synthetic.text(sentences: 5000)
    let started = Date()
    let document = Document(text: source)
    XCTAssertEqual(document.sentences.count, 5000)
    let ranking = Ranker.rank(document, embedder: LexicalEmbedder())
    XCTAssertEqual(Set(ranking.order), Set(0..<5000))
    XCTAssertEqual(ranking.order.count, 5000)
    XCTAssertLessThan(Date().timeIntervalSince(started), 120)
  }
}
