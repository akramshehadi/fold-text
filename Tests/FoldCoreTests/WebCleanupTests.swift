import XCTest
@testable import FoldCore

final class WebCleanupTests: XCTestCase {
  private func wikipedia() throws -> Document {
    let data = try Data(contentsOf: Fixtures.url("wikipedia-ted-nelson.html"))
    return try XCTUnwrap(TextImporter.document(fromHTML: data, baseURL: nil))
  }

  private func extract(_ html: String) throws -> Document {
    try XCTUnwrap(TextImporter.document(fromHTML: Data(html.utf8), baseURL: nil))
  }

  private let filler = String(repeating: "The paragraph keeps going with plain words that read like real prose. ", count: 5)

  func testWikipediaHasNoCitationMarkersLeft() throws {
    let document = try wikipedia()
    let bracketDigit = NSRegularExpression.make("\\[\\s*\\d")
    for sentence in document.sentences {
      XCTAssertFalse(bracketDigit.matches(sentence.text), "citation marker in: \(sentence.text)")
      XCTAssertFalse(sentence.text.hasSuffix("["), "stray bracket: \(sentence.text)")
      XCTAssertFalse(sentence.text.contains("citation needed"), sentence.text)
      XCTAssertFalse(sentence.text.contains("[edit"), sentence.text)
    }
  }

  func testWikipediaDropsApparatusSections() throws {
    let document = try wikipedia()
    let texts = document.sentences.map(\.text)
    for banned in ["References", "External links", "See also", "Further reading", "Notes"] {
      XCTAssertFalse(texts.contains(banned), "\(banned) survived")
    }
    XCTAssertFalse(texts.contains { $0.hasPrefix("\u{2191}") }, "reference list entries survived")
    XCTAssertFalse(texts.contains { $0.contains("Archived from the original") })
  }

  func testWikipediaStartsWithTheProse() throws {
    let document = try wikipedia()
    let first = try XCTUnwrap(document.sentences.first(where: { !$0.isHeading }))
    XCTAssertTrue(first.text.hasPrefix("Theodor Holm Nelson"), first.text)
  }

  func testWikipediaKeepsTheBodySections() throws {
    let headings = try wikipedia().sentences.filter(\.isHeading).map(\.text)
    XCTAssertTrue(headings.contains("Project Xanadu"), "\(headings)")
    XCTAssertTrue(headings.contains("Early life and education"), "\(headings)")
  }

  func testSuperscriptCitationsAreDroppedWithoutLosingText() throws {
    let html = """
    <html><body><article><p>Alpha was first. Beta came next<sup class="reference"><a href="#n1">[1]</a></sup>. \
    Gamma followed<sup>[note 2]</sup> and left.<sup class="noprint Inline-Template"><a>[citation needed]</a></sup> \
    The area is 10<sup>2</sup> square units. \(filler)</p></article></body></html>
    """
    let all = try extract(html).sentences.map(\.text).joined(separator: " ")
    XCTAssertTrue(all.contains("Beta came next."), all)
    XCTAssertTrue(all.contains("Gamma followed and left."), all)
    XCTAssertTrue(all.contains("square units"), all)
    XCTAssertFalse(all.contains("["))
  }

  func testNoiseElementsAreDropped() throws {
    let html = """
    <html><body><article><div class="hatnote">HATNOTE-MARKER</div><table class="infobox"><tr><td>INFOBOX-MARKER</td></tr></table>\
    <div id="toc" class="toc">TOC-MARKER</div><p>Real prose opens the page here. \(filler)</p>\
    <h2>History<span class="mw-editsection">[<a>edit</a>]</span></h2>\
    <figure class="thumb">THUMB-MARKER</figure><div class="catlinks">CATLINKS-MARKER</div>\
    <ul class="gallery"><li>GALLERY-MARKER</li></ul><div class="printfooter">PRINTFOOTER-MARKER</div>\
    <p>More prose closes the page here. \(filler)</p></article></body></html>
    """
    let document = try extract(html)
    let all = document.sentences.map(\.text).joined(separator: "\n")
    for marker in ["HATNOTE", "INFOBOX", "TOC-", "THUMB", "CATLINKS", "GALLERY", "PRINTFOOTER", "edit"] {
      XCTAssertFalse(all.contains(marker), "leaked \(marker)")
    }
    XCTAssertTrue(document.sentences.contains { $0.isHeading && $0.text == "History" })
  }

  func testDataTablesAreDroppedButLayoutTablesStillWork() throws {
    let data = "<table><tr><td>DATA-MARKER 1</td><td>DATA-MARKER 2</td></tr></table>"
    let article = "<html><body><article>\(data)<p>Real prose opens the page here. \(filler)</p></article></body></html>"
    XCTAssertFalse(try extract(article).sentences.map(\.text).joined().contains("DATA-MARKER"))

    let layout = "<html><body><table><tr><td><font>\(filler)\(filler)</font><br><br>\(filler)</td></tr></table></body></html>"
    let document = try extract(layout)
    XCTAssertGreaterThan(document.sentences.count, 5)
  }

  func testApparatusCutStopsAtTheNextHeadingOfTheSameOrHigherLevel() throws {
    let html = """
    <html><body><article><h1>Title</h1><p>Opening prose of the article sits here. \(filler)</p>\
    <h2>Notes</h2><p>NOTES-BODY-MARKER</p><h3>Sub notes</h3><p>SUB-MARKER</p>\
    <h2>Legacy</h2><p>Legacy prose stays in place. \(filler)</p>\
    <h2>References</h2><ul><li>REF-ENTRY-MARKER</li></ul>\
    <h3>Deeper</h3><p>DEEPER-MARKER</p></article></body></html>
    """
    let document = try extract(html)
    let all = document.sentences.map(\.text).joined(separator: "\n")
    for marker in ["NOTES-BODY", "SUB-MARKER", "REF-ENTRY", "DEEPER", "Sub notes"] { XCTAssertFalse(all.contains(marker), "kept \(marker)") }
    XCTAssertTrue(all.contains("Legacy prose stays in place."))
    XCTAssertTrue(document.sentences.contains { $0.isHeading && $0.text == "Legacy" })
  }

  func testApparatusHeadingsMatchCaseInsensitivelyAndTrimmed() throws {
    let html = "<html><body><article><p>Opening prose of the article sits here. \(filler)</p><h2>  EXTERNAL   Links </h2><p>LINK-MARKER</p></article></body></html>"
    let all = try extract(html).sentences.map(\.text).joined(separator: "\n")
    XCTAssertFalse(all.contains("LINK-MARKER"))
    XCTAssertFalse(all.lowercased().contains("external"))
  }

  func testPageWhoseOnlyProseSitsUnderAnApparatusHeadingIsKept() throws {
    let html = "<html><body><article><h2>Sources</h2><p>Only prose lives here on this page. \(filler)</p></article></body></html>"
    XCTAssertTrue(try extract(html).sentences.map(\.text).joined().contains("Only prose lives here"))
  }

  func testBracketedCitationsAreStrippedFromPlainTextNodes() throws {
    let html = """
    <html><body><article><p>Plain brackets appear in text[12] and also [ 3 ] here and again[a]. \
    One more claim [citation needed] stands. Ranges like [4, 5] go too[6]. Keep [this phrase] and arrays[index]. \(filler)</p></article></body></html>
    """
    let all = try extract(html).sentences.map(\.text).joined(separator: " ")
    XCTAssertFalse(all.contains("[12]"))
    XCTAssertFalse(all.contains("[ 3 ]"))
    XCTAssertFalse(all.contains("[a]"))
    XCTAssertFalse(all.contains("citation needed"))
    XCTAssertFalse(all.contains("[4, 5]"))
    XCTAssertFalse(all.contains("[6]"))
    XCTAssertTrue(all.contains("[this phrase]"))
    XCTAssertTrue(all.contains("arrays[index]"))
    XCTAssertTrue(all.contains("appear in text and also here and again."), all)
  }
}
