import AppKit
import Foundation
import PDFKit

public enum TextImporter {
  public static func load(url: URL) throws -> Document {
    var isDirectory: ObjCBool = false
    guard FileManager.default.fileExists(atPath: url.path, isDirectory: &isDirectory) else {
      throw ImportError.unreadable(url)
    }
    let ext = url.pathExtension.lowercased()
    let document: Document
    switch ext {
    case "rtfd":
      document = try rtfd(url)
    case "pdf":
      document = try pdf(url)
    default:
      guard !isDirectory.boolValue else { throw ImportError.unsupported("folders") }
      guard let data = try? Data(contentsOf: url) else { throw ImportError.unreadable(url) }
      document = try parse(data, extension: ext, url: url)
    }
    guard !document.sentences.isEmpty else { throw ImportError.empty }
    return document.with(title: document.title ?? document.leadingHeading ?? url.deletingPathExtension().lastPathComponent)
  }

  public static func document(fromHTML data: Data, baseURL: URL?) -> Document? {
    HTMLExtractor.document(from: data, encodingName: nil, baseURL: baseURL, minimumProse: HTMLExtractor.minimumProse)
  }

  public static func document(fromPasted string: String) -> Document {
    let document = Document(text: string)
    return document.with(title: document.title ?? document.leadingHeading)
  }

  private static func parse(_ data: Data, extension ext: String, url: URL) throws -> Document {
    switch ext {
    case "md", "markdown", "mdown":
      return Document(text: try text(from: data, url: url), title: nil, rewrap: true, markdown: true)
    case "rtf":
      return try rtf(data, url: url)
    case "html", "htm", "xhtml":
      return try html(data, encodingName: nil, url: url)
    case "webarchive":
      return try webArchive(data, url: url)
    case "docx":
      return try docx(data, url: url)
    case "doc", "pages", "odt", "epub", "key", "numbers", "xls", "xlsx", "ppt", "pptx":
      throw ImportError.unsupported("\(ext.uppercased()) files")
    default:
      guard looksLikeText(data) else { throw ImportError.notText }
      return Document(text: try text(from: data, url: url))
    }
  }

  private static func hasUTF16ByteOrderMark(_ data: Data) -> Bool {
    data.starts(with: [0xFF, 0xFE]) || data.starts(with: [0xFE, 0xFF])
  }

  /// Text may contain any bytes in a legacy encoding, so only NULs (outside UTF-16) and a heavy share of control codes give a file away.
  static func looksLikeText(_ data: Data) -> Bool {
    if hasUTF16ByteOrderMark(data) { return true }
    let sample = data.prefix(4096)
    var controls = 0
    for byte in sample {
      if byte == 0 { return false }
      if byte < 32, byte != 9, byte != 10, byte != 12, byte != 13, byte != 27 { controls += 1 }
    }
    return controls * 10 <= sample.count
  }

  private static func text(from data: Data, url: URL) throws -> String {
    if hasUTF16ByteOrderMark(data), let s = String(data: data, encoding: .utf16) { return s }
    if let s = String(data: data, encoding: .utf8) { return s }
    var converted: NSString?
    var lossy = ObjCBool(false)
    let suggested: [NSNumber] = [
      NSNumber(value: String.Encoding.windowsCP1252.rawValue),
      NSNumber(value: String.Encoding.macOSRoman.rawValue)
    ]
    _ = NSString.stringEncoding(
      for: data,
      encodingOptions: [.suggestedEncodingsKey: suggested, .allowLossyKey: false],
      convertedString: &converted,
      usedLossyConversion: &lossy
    )
    if let converted { return converted as String }
    if let s = String(data: data, encoding: .windowsCP1252) ?? String(data: data, encoding: .isoLatin1) { return s }
    throw ImportError.unreadable(url)
  }

  private static func rtf(_ data: Data, url: URL) throws -> Document {
    guard let attributed = try? NSAttributedString(data: data, options: [.documentType: NSAttributedString.DocumentType.rtf], documentAttributes: nil) else {
      throw ImportError.unreadable(url)
    }
    return Document(text: attributed.string, title: nil, rewrap: false, markdown: false)
  }

  private static func rtfd(_ url: URL) throws -> Document {
    guard let attributed = try? NSAttributedString(url: url, options: [.documentType: NSAttributedString.DocumentType.rtfd], documentAttributes: nil) else {
      throw ImportError.unreadable(url)
    }
    return Document(text: attributed.string, title: nil, rewrap: false, markdown: false)
  }

  private static func html(_ data: Data, encodingName: String?, url: URL) throws -> Document {
    guard let document = HTMLExtractor.document(from: data, encodingName: encodingName, baseURL: nil, minimumProse: 1) else {
      throw ImportError.empty
    }
    return document
  }

  private static func webArchive(_ data: Data, url: URL) throws -> Document {
    guard let plist = try? PropertyListSerialization.propertyList(from: data, options: [], format: nil) as? [String: Any],
          let main = plist["WebMainResource"] as? [String: Any],
          let html = main["WebResourceData"] as? Data else {
      throw ImportError.unreadable(url)
    }
    return try self.html(html, encodingName: main["WebResourceTextEncodingName"] as? String, url: url)
  }

  private static func docx(_ data: Data, url: URL) throws -> Document {
    guard let xml = ZipReader.entry(named: "word/document.xml", in: data) else { throw ImportError.unreadable(url) }
    let reader = WordXMLReader()
    let parser = XMLParser(data: xml)
    parser.delegate = reader
    guard parser.parse() else { throw ImportError.unreadable(url) }
    return Document(blocks: reader.blocks)
  }

  private static func pdf(_ url: URL) throws -> Document {
    guard let pdf = PDFDocument(url: url) else { throw ImportError.unreadable(url) }
    if pdf.isLocked { throw ImportError.unsupported("password-protected PDFs") }
    var pages: [String] = []
    for index in 0..<pdf.pageCount {
      if let s = pdf.page(at: index)?.string { pages.append(s) }
    }
    let title = (pdf.documentAttributes?[PDFDocumentAttribute.titleAttribute] as? String)
    return Document(text: pages.joined(separator: "\n"), title: title?.collapsedWhitespace.isEmpty == false ? title : nil, rewrap: true, markdown: false)
  }
}

private final class WordXMLReader: NSObject, XMLParserDelegate {
  var blocks: [TextBlock] = []
  private var text = ""
  private var heading = false
  private var inText = false

  func parser(_ parser: XMLParser, didStartElement elementName: String, namespaceURI: String?, qualifiedName qName: String?, attributes attributeDict: [String: String] = [:]) {
    switch elementName {
    case "w:p":
      text = ""
      heading = false
    case "w:t":
      inText = true
    case "w:tab", "w:br", "w:cr":
      text += " "
    case "w:pStyle":
      let style = (attributeDict["w:val"] ?? "").lowercased()
      if style.hasPrefix("heading") || style == "title" || style == "subtitle" { heading = true }
    default:
      break
    }
  }

  func parser(_ parser: XMLParser, foundCharacters string: String) {
    if inText { text += string }
  }

  func parser(_ parser: XMLParser, didEndElement elementName: String, namespaceURI: String?, qualifiedName qName: String?) {
    switch elementName {
    case "w:t":
      inText = false
    case "w:p":
      let collapsed = text.collapsedWhitespace
      if !collapsed.isEmpty { blocks.append(TextBlock(text: collapsed, isHeading: heading)) }
      text = ""
    default:
      break
    }
  }
}
