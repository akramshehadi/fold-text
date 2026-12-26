import Foundation

public enum ImportError: LocalizedError {
  case unreadable(URL)
  case empty
  case notText
  case unsupported(String)

  public var errorDescription: String? {
    switch self {
    case .unreadable(let url):
      return "Fold couldn\u{2019}t open \u{201C}\(url.lastPathComponent)\u{201D}."
    case .empty:
      return "There\u{2019}s nothing to read in this file."
    case .notText:
      return "This file doesn\u{2019}t contain readable text."
    case .unsupported(let what):
      return "Fold can\u{2019}t open \(what) yet."
    }
  }

  public var recoverySuggestion: String? {
    switch self {
    case .unreadable:
      return "Check that the file still exists and that you have permission to read it, then try again."
    case .empty:
      return "The file has no text in it. If it\u{2019}s a scanned document or an image, copy the text out of it and paste it into Fold instead."
    case .notText:
      return "It looks like a binary file, not a document. Open a plain text, Markdown, RTF, HTML, Word (.docx) or PDF file instead."
    case .unsupported:
      return "Try saving it as plain text, Markdown, RTF, HTML, Word (.docx) or PDF, or paste the text into Fold."
    }
  }
}
