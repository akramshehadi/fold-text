import Foundation
import NaturalLanguage

public struct Sentence: Equatable, Sendable {
  public let index: Int
  public let text: String
  public let paragraph: Int
  public let indexInParagraph: Int
  public let isHeading: Bool

  public init(index: Int, text: String, paragraph: Int, indexInParagraph: Int, isHeading: Bool) {
    self.index = index
    self.text = text
    self.paragraph = paragraph
    self.indexInParagraph = indexInParagraph
    self.isHeading = isHeading
  }
}

public struct TextBlock: Equatable, Sendable {
  public let text: String
  public let isHeading: Bool
  /// Outline depth of a heading, 1 being the highest; 0 when the source does not say.
  public let level: Int

  public init(text: String, isHeading: Bool = false, level: Int = 0) {
    self.text = text
    self.isHeading = isHeading
    self.level = isHeading ? max(0, level) : 0
  }
}

public struct Document: Sendable {
  public let title: String?
  public let sentences: [Sentence]
  public let language: NLLanguage?

  public init(text: String, title: String? = nil) {
    self.init(text: text, title: title, rewrap: true, markdown: nil)
  }

  public init(blocks: [TextBlock], title: String? = nil) {
    let language = Document.detectLanguage(blocks)
    let splitter = SentenceSplitter(language: language)
    var sentences: [Sentence] = []
    var paragraph = 0
    for block in blocks {
      let text = block.text.collapsedWhitespace
      guard !text.isEmpty else { continue }
      let pieces = block.isHeading ? [text] : splitter.split(text)
      var k = 0
      for piece in pieces where piece.hasContent {
        sentences.append(Sentence(index: sentences.count, text: piece, paragraph: paragraph, indexInParagraph: k, isHeading: block.isHeading))
        k += 1
      }
      if k > 0 { paragraph += 1 }
    }
    self.title = title?.collapsedWhitespace.isEmpty == false ? title?.collapsedWhitespace : nil
    self.sentences = sentences
    self.language = language
  }

  init(text: String, title: String?, rewrap: Bool, markdown: Bool?) {
    let normalized = text.normalizedNewlines
    let isMarkdown = markdown ?? Markdown.looksLikeMarkdown(normalized)
    if isMarkdown {
      let parsed = Markdown.parse(normalized)
      self.init(blocks: parsed.blocks, title: title ?? parsed.title)
    } else {
      self.init(blocks: PlainText.blocks(normalized, rewrap: rewrap), title: title)
    }
  }

  init(sentences: [Sentence], title: String?, language: NLLanguage?) {
    self.sentences = sentences
    self.title = title
    self.language = language
  }

  func with(title: String?) -> Document {
    Document(sentences: sentences, title: title, language: language)
  }

  var leadingHeading: String? {
    sentences.prefix(3).first(where: { $0.isHeading })?.text
  }

  private static func detectLanguage(_ blocks: [TextBlock]) -> NLLanguage? {
    var sample = ""
    for block in blocks where !block.isHeading {
      sample += block.text
      sample += " "
      if sample.utf8.count > 4000 { break }
    }
    guard sample.hasContent else { return nil }
    let recognizer = NLLanguageRecognizer()
    recognizer.processString(sample)
    guard let language = recognizer.dominantLanguage, language != .undetermined else { return nil }
    return language
  }
}

struct SentenceSplitter {
  private let tokenizer: NLTokenizer

  init(language: NLLanguage?) {
    tokenizer = NLTokenizer(unit: .sentence)
    if let language { tokenizer.setLanguage(language) }
  }

  func split(_ paragraph: String) -> [String] {
    tokenizer.string = paragraph
    var raw: [String] = []
    tokenizer.enumerateTokens(in: paragraph.startIndex..<paragraph.endIndex) { range, _ in
      let piece = String(paragraph[range]).collapsedWhitespace
      if !piece.isEmpty { raw.append(piece) }
      return true
    }
    return SentenceSplitter.merge(raw)
  }

  private static let forwardAbbreviations: Set<String> = [
    "mr.", "mrs.", "ms.", "dr.", "prof.", "sr.", "jr.", "st.", "vs.", "e.g.", "i.e.", "cf.", "viz.",
    "fig.", "figs.", "approx.", "mt.", "gen.", "col.", "lt.", "sgt.", "rev.", "hon.", "capt.",
    "cmdr.", "gov.", "sen.", "rep.", "vol.", "pp.", "eds.", "dept."
  ]
  private static let initial = NSRegularExpression.make("^\\p{Lu}\\.$")
  private static let openingPunctuation = CharacterSet(charactersIn: "(\"'“‘[«")

  static func merge(_ raw: [String]) -> [String] {
    var out: [String] = []
    var carry: String?
    var parenthesisCarries = 0
    for (idx, piece) in raw.enumerated() {
      var s = piece
      if let c = carry {
        s = c + " " + s
        carry = nil
      } else if let previous = out.last, startsLowercaseWord(s), continuesAfter(previous) {
        out.removeLast()
        s = previous + " " + s
      }
      let isLast = idx == raw.count - 1
      if !isLast && (s.wordCount < 3 || endsWithForwardAbbreviation(s)) {
        carry = s
        continue
      }
      if !isLast, parenthesisCarries < maxParenthesisCarries, leavesParenthesisOpen(s) {
        parenthesisCarries += 1
        carry = s
        continue
      }
      parenthesisCarries = 0
      out.append(s)
    }
    return out
  }

  /// A full stop inside brackets, as in "(c. 1967)", does not end the sentence. The cap stops a stray
  /// bracket from swallowing a paragraph.
  private static let maxParenthesisCarries = 2

  private static func leavesParenthesisOpen(_ s: String) -> Bool {
    var depth = 0
    for ch in s {
      if ch == "(" { depth += 1 } else if ch == ")" { depth = max(0, depth - 1) }
    }
    return depth > 0
  }

  private static func startsLowercaseWord(_ s: String) -> Bool {
    var it = s.unicodeScalars.makeIterator()
    guard let first = it.next(), first.properties.isLowercase else { return false }
    if let second = it.next(), second.properties.isUppercase { return false }
    return true
  }

  private static func continuesAfter(_ previous: String) -> Bool {
    guard let last = previous.last else { return false }
    if "?!\"”’»".contains(last) { return true }
    return endsWithForwardAbbreviation(previous) || lastToken(previous).lowercased().hasSuffix(".") && lastToken(previous).filter({ $0 == "." }).count >= 2
  }

  private static func lastToken(_ s: String) -> String {
    let token = s.split(whereSeparator: { $0.isWhitespace }).last.map(String.init) ?? ""
    return token.trimmingCharacters(in: openingPunctuation)
  }

  private static func endsWithForwardAbbreviation(_ s: String) -> Bool {
    let token = lastToken(s)
    if forwardAbbreviations.contains(token.lowercased()) { return true }
    return initial.matches(token)
  }
}
