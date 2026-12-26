import NaturalLanguage
import XCTest
@testable import FoldCore

final class ProseRankingTests: XCTestCase {
  private func wikipedia() throws -> Document {
    let data = try Data(contentsOf: Fixtures.url("wikipedia-ted-nelson.html"))
    return try XCTUnwrap(TextImporter.document(fromHTML: data, baseURL: nil))
  }

  private func hasVerb(_ text: String) -> Bool {
    let tagger = NLTagger(tagSchemes: [.lexicalClass])
    tagger.string = text
    var found = false
    tagger.enumerateTags(in: text.startIndex..<text.endIndex, unit: .word, scheme: .lexicalClass,
                         options: [.omitWhitespace, .omitPunctuation]) { tag, _ in
      if tag == .verb { found = true }
      return !found
    }
    return found
  }

  func testWikipediaTopSentencesAreProseNotListEntries() throws {
    let document = try wikipedia()
    let ranking = Ranker.rank(document, embedder: NLSentenceEmbedder(language: .english))
    let listStart = try XCTUnwrap(document.sentences.first(where: { $0.isHeading && $0.text == "Publications" })).index
    let top = ranking.order.prefix(12).map { document.sentences[$0] }.filter { !$0.isHeading }
    XCTAssertGreaterThanOrEqual(top.count, 5)
    for sentence in top {
      XCTAssertTrue(hasVerb(sentence.text), "no verb: \(sentence.text)")
      XCTAssertGreaterThanOrEqual(sentence.text.wordCount, 6, sentence.text)
      XCTAssertLessThan(sentence.index, listStart, "from a list section: \(sentence.text)")
    }
  }

  func testWelcomeTopFiveStartWithTheInstruction() throws {
    let url = URL(fileURLWithPath: #filePath).deletingLastPathComponent().deletingLastPathComponent().deletingLastPathComponent()
      .appendingPathComponent("Resources/Welcome.txt")
    let document = Document(text: try String(contentsOf: url, encoding: .utf8))
    let ranking = Ranker.rank(document, embedder: NLSentenceEmbedder(language: .english))
    let top = ranking.order.prefix(5).map { document.sentences[$0].text }
    XCTAssertEqual(top, [
      "Pull the corner of this window and this text will grow.",
      "Push it back and the text will fold up again, keeping the sentences it could least afford to lose.",
      "A computer can now make a fair guess at which sentences matter.",
      "In 1967 Ted Nelson described a kind of writing he called stretchtext.",
      "For forty years a window has been a hole you look through at a document that does not care how big the hole is."
    ])
  }

  func testListAndCitationEntriesAreRecognised() {
    let entries = [
      "\u{2191} Smith, John (2004). The history of things and other matters of note.",
      "\u{2022} A bulleted line that is long enough to count as a sentence",
      "12. Collected works of somebody in nine volumes and an index",
      "Literary Machines: The report on Project Xanadu concerning word processing and other topics (1981), Mindful Press",
      "The Home Computer Revolution (1977)",
      "Computer Lib/Dream Machines (1974), ISBN 0-914845-49-7 and a few more words here",
      "Orality and Hypertext, Archived from the original on 4 May 2010 at the Wayback Machine",
      "1959 1960 1961 (1962) 1963, 1964; 1965 -- 1966 1967 1968"
    ]
    for entry in entries { XCTAssertTrue(Ranker.looksLikeListEntry(entry), entry) }
  }

  func testOrdinaryProseIsNotMistakenForAListEntry() {
    let prose = [
      "Nelson founded the company in 1976 and ran it for two years before moving to Texas.",
      "In the film (1959) he played a student who falls in love with his teacher.",
      "He said: \"We are not at the end, we are at the beginning, and the map is still blank.\"",
      "The effort is documented in the books Computer Lib (1974), The Home Computer Revolution (1977) and others."
    ]
    for sentence in prose { XCTAssertFalse(Ranker.looksLikeListEntry(sentence), sentence) }
  }

  func testWeaknessFlagsFragmentsAndVerblessLines() {
    let texts = [
      "The window decides how much of the text you see.",
      "Too short here.",
      "The Epiphany of Slocum Furlow and the Computers for Cynics series of short videos",
      "\u{2192} See the other page for a longer account of how it works in practice"
    ]
    XCTAssertEqual(Ranker.proseWeakness(texts, language: .english, checkVerbs: true), [false, true, true, true])
    XCTAssertEqual(Ranker.proseWeakness(texts, language: .english, checkVerbs: false), [false, true, false, true])
    XCTAssertEqual(Ranker.proseWeakness(texts, language: nil, checkVerbs: true), [false, true, false, true])
  }

  func testLeadInsAndListTailsLookUnfinished() {
    let unfinished = [
      "Jaron Lanier explained the difference between the World Wide Web and Nelson's vision, and the implications:",
      "hypertext and hypermedia in 1963 and first published in 1965"
    ]
    for text in unfinished { XCTAssertTrue(Ranker.looksUnfinished(text), text) }
    let whole = [
      "He coined the terms hypertext and hypermedia in 1963 and published them in 1965.",
      "iPhone sales rose again that year.",
      "The committee asked \"why now?\"",
      "A heading without a full stop",
      "\u{6587}\u{7AE0}\u{306F}\u{7A93}\u{306B}\u{5408}\u{308F}\u{305B}\u{3066}\u{6298}\u{308A}\u{305F}\u{305F}\u{307E}\u{308C}\u{308B}\u{3002}"
    ]
    for text in whole { XCTAssertFalse(Ranker.looksUnfinished(text), text) }
  }

  func testWeakSentencesStayInTheRankingButSinkBelowProse() {
    let prose = (1...6).map { "Reader number \($0) opens the window and watches the text rearrange itself around the new size." }
    let debris = (1...4).map { "\u{2022} Item \($0) of the list, 19\(60 + $0)" }
    let text = (prose.prefix(3) + debris.prefix(2) + prose.suffix(3) + debris.suffix(2)).joined(separator: "\n\n")
    let document = Document(text: text)
    let ranking = Ranker.rank(document, embedder: LexicalEmbedder())
    XCTAssertEqual(Set(ranking.order), Set(0..<document.sentences.count))
    XCTAssertEqual(ranking.order.count, document.sentences.count)
    let top = ranking.order.prefix(prose.count).map { document.sentences[$0].text }
    XCTAssertTrue(top.allSatisfy { $0.hasPrefix("Reader number") }, "\(top)")
  }

  func testVerbCheckIsSkippedForVeryLongDocuments() {
    let text = Synthetic.text(sentences: Ranker.semanticLimit + 50)
    let document = Document(text: text)
    let ranking = Ranker.rank(document, embedder: LexicalEmbedder())
    XCTAssertEqual(Set(ranking.order).count, document.sentences.count)
  }
}
