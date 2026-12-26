import PDFKit
import XCTest
@testable import FoldCore

final class ImporterTests: XCTestCase {
  func testLoadsPlainText() throws {
    let url = try tempFile("notes.txt", text: "A plain file has this sentence. It also has another sentence for good measure.")
    let document = try TextImporter.load(url: url)
    XCTAssertEqual(document.sentences.count, 2)
    XCTAssertEqual(document.title, "notes")
  }

  func testLoadsMarkdownWithHeadingTitle() throws {
    let document = try TextImporter.load(url: Fixtures.url("sample.md"))
    XCTAssertEqual(document.title, "Notes on Folding")
    XCTAssertFalse(document.sentences.map(\.text).joined().contains("**"))
    XCTAssertTrue(document.sentences.contains(where: \.isHeading))
  }

  func testLoadsRTF() throws {
    let rtf = #"{\rtf1\ansi\deff0 {\fonttbl{\f0 Helvetica;}} Rich text keeps this first sentence. \b It also keeps bold words\b0  in the second one.\par A new paragraph starts with this third sentence.}"#
    let url = try tempFile("letter.rtf", text: rtf)
    let document = try TextImporter.load(url: url)
    XCTAssertEqual(document.sentences.count, 3)
    XCTAssertFalse(document.sentences.map(\.text).joined().contains("\\"))
    XCTAssertEqual(document.sentences.map(\.paragraph), [0, 0, 1])
  }

  func testLoadsHTMLFile() throws {
    let document = try TextImporter.load(url: Fixtures.url("article.html"))
    XCTAssertFalse(document.sentences.isEmpty)
    XCTAssertEqual(document.title, "The Slow Return of Stretchtext & Friends")
  }

  func testLoadsDocx() throws {
    let document = try TextImporter.load(url: Fixtures.url("sample.docx"))
    let texts = document.sentences.map(\.text)
    XCTAssertTrue(texts.contains("The first paragraph says something worth reading."))
    XCTAssertTrue(texts.contains("It continues in bold."))
    XCTAssertTrue(document.sentences.first?.isHeading == true)
    XCTAssertEqual(document.sentences.first?.text, "A Word Document")
  }

  func testLoadsGeneratedPDF() throws {
    let data = NSMutableData()
    var box = CGRect(x: 0, y: 0, width: 612, height: 792)
    let consumer = try XCTUnwrap(CGDataConsumer(data: data))
    let context = try XCTUnwrap(CGContext(consumer: consumer, mediaBox: &box, nil))
    context.beginPDFPage(nil)
    let text = NSAttributedString(
      string: "The portable format keeps this sentence readable. Extraction should recover the second sentence as well.",
      attributes: [.font: NSFont.systemFont(ofSize: 12)]
    )
    let framesetter = CTFramesetterCreateWithAttributedString(text)
    let frame = CTFramesetterCreateFrame(framesetter, CFRange(location: 0, length: 0), CGPath(rect: CGRect(x: 40, y: 400, width: 500, height: 300), transform: nil), nil)
    CTFrameDraw(frame, context)
    context.endPDFPage()
    context.closePDF()
    let url = try tempFile("paper.pdf", contents: data as Data)
    let document = try TextImporter.load(url: url)
    XCTAssertEqual(document.sentences.count, 2)
  }

  func testHTMLExtractionKeepsArticleAndDropsBoilerplate() throws {
    let data = try Data(contentsOf: Fixtures.url("article.html"))
    let document = try XCTUnwrap(TextImporter.document(fromHTML: data, baseURL: nil))
    let all = document.sentences.map(\.text).joined(separator: "\n")
    XCTAssertTrue(all.contains("In 1967 a young man proposed that text should stretch."))
    XCTAssertTrue(all.contains("Links won, and links are jumps"))
    XCTAssertTrue(all.contains("This is not magic & it does not require a data center."))
    XCTAssertTrue(all.contains("First point worth keeping"))
    XCTAssertTrue(all.contains("Nothing on the screen was invented"))
    for marker in ["NAV-MARKER", "SCRIPT-MARKER", "SIDEBAR-MARKER", "FOOTER-MARKER", "COMMENTS-MARKER", "FIGCAPTION-MARKER", "SITE-HEADER-MARKER", "SECOND-SCRIPT-MARKER", "injected"] {
      XCTAssertFalse(all.contains(marker), "leaked \(marker)")
    }
    XCTAssertFalse(all.contains("&amp;"))
    XCTAssertFalse(all.contains("&mdash;"))
    XCTAssertTrue(all.contains("\u{2014}"))
    XCTAssertEqual(document.title, "The Slow Return of Stretchtext & Friends")
    let headings = document.sentences.filter(\.isHeading).map(\.text)
    XCTAssertTrue(headings.contains("What changed"), "headings: \(headings)")
  }

  func testHTMLTitleFallsBackToTitleElement() throws {
    let body = String(repeating: "This paragraph is long enough to count as real prose for extraction purposes. ", count: 5)
    let html = "<html><head><title>Plain Title</title></head><body><article><p>\(body)</p></article></body></html>"
    let document = try XCTUnwrap(TextImporter.document(fromHTML: Data(html.utf8), baseURL: nil))
    XCTAssertEqual(document.title, "Plain Title")
  }

  func testHTMLWithoutProseReturnsNil() {
    let html = "<html><body><nav><a href='/'>Home</a></nav><p>Short.</p></body></html>"
    XCTAssertNil(TextImporter.document(fromHTML: Data(html.utf8), baseURL: nil))
  }

  func testHTMLWithoutArticlePicksDensestContainer() throws {
    let prose = (0..<6).map { "<p>Paragraph number \($0) carries a reasonable amount of sentence text so that it counts.</p>" }.joined()
    let html = "<html><body><div id='menu'><p>Home</p><p>About</p><p>Contact</p></div><div id='story'>\(prose)</div></body></html>"
    let document = try XCTUnwrap(TextImporter.document(fromHTML: Data(html.utf8), baseURL: nil))
    let all = document.sentences.map(\.text).joined(separator: " ")
    XCTAssertTrue(all.contains("Paragraph number 3"))
    XCTAssertFalse(all.contains("Contact"))
  }

  func testPastedText() {
    let document = TextImporter.document(fromPasted: "Pasted text arrives as is.\n\nIt may have two paragraphs of content.")
    XCTAssertEqual(document.sentences.count, 2)
    XCTAssertEqual(document.sentences.map(\.paragraph), [0, 1])
  }

  func testUnreadablePathThrows() {
    let url = URL(fileURLWithPath: "/definitely/not/here/missing.txt")
    XCTAssertThrowsError(try TextImporter.load(url: url)) { error in
      guard case ImportError.unreadable(let failed) = error else { return XCTFail("wrong error \(error)") }
      XCTAssertEqual(failed, url)
    }
  }

  func testEmptyFileThrows() throws {
    let url = try tempFile("blank.txt", text: "  \n\n  ")
    XCTAssertThrowsError(try TextImporter.load(url: url)) { error in
      guard case ImportError.empty = error else { return XCTFail("wrong error \(error)") }
    }
  }

  func testBinaryFileIsNotText() throws {
    let url = try tempFile("blob.bin", contents: Data([0, 1, 2, 0, 255, 0, 9, 0]))
    XCTAssertThrowsError(try TextImporter.load(url: url)) { error in
      guard case ImportError.notText = error else { return XCTFail("wrong error \(error)") }
    }
  }

  func testBinaryDataNamedTxtGivesTruthfulMessage() throws {
    XCTAssertThrowsError(try TextImporter.load(url: Fixtures.url("binary.txt"))) { error in
      guard case ImportError.notText = error else { return XCTFail("wrong error \(error)") }
      let message = (error as? LocalizedError)?.errorDescription
      XCTAssertEqual(message, "This file doesn\u{2019}t contain readable text.")
      XCTAssertFalse(message?.contains("can\u{2019}t open") ?? true)
    }
  }

  func testControlCodeHeavyFileWithoutNULsIsNotText() throws {
    let url = try tempFile("noise.txt", contents: Data((0..<2000).map { UInt8($0 % 7 + 1) }))
    XCTAssertThrowsError(try TextImporter.load(url: url)) { error in
      guard case ImportError.notText = error else { return XCTFail("wrong error \(error)") }
    }
  }

  func testUTF16TextWithByteOrderMarkStillLoads() throws {
    var data = Data([0xFF, 0xFE])
    data.append("A sentence stored as UTF-16 text. Another one follows it.".data(using: .utf16LittleEndian)!)
    let url = try tempFile("wide.txt", contents: data)
    XCTAssertEqual(try TextImporter.load(url: url).sentences.count, 2)
  }

  func testLegacyEncodedTextStillLoads() throws {
    let url = try tempFile("cafe.txt", contents: try XCTUnwrap("Un caf\u{00E9} tr\u{00E8}s chaud. Il fait froid dehors.".data(using: .windowsCP1252)))
    XCTAssertEqual(try TextImporter.load(url: url).sentences.count, 2)
  }

  func testErrorsHaveFriendlyMessages() {
    let errors: [ImportError] = [.unreadable(URL(fileURLWithPath: "/x/y.txt")), .empty, .notText, .unsupported("Pages")]
    for error in errors {
      XCTAssertFalse(error.errorDescription?.isEmpty ?? true)
      XCTAssertFalse(error.recoverySuggestion?.isEmpty ?? true)
    }
  }
}
