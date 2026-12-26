import Foundation

enum Markdown {
  private static let heading = NSRegularExpression.make("^#{1,6}\\s+(.*?)(?:\\s+#+)?\\s*$")
  private static let emptyHeading = NSRegularExpression.make("^#{1,6}\\s*$")
  private static let looseRule = NSRegularExpression.make("^([-*_])(\\s*\\1){2,}$")
  private static let setextEquals = NSRegularExpression.make("^=+$")
  private static let setextDash = NSRegularExpression.make("^-{2,}$")
  private static let listItem = NSRegularExpression.make("^(?:[-*+]|\\d{1,3}[.)])\\s+(.*)$")
  private static let tableSeparator = NSRegularExpression.make("^\\|?\\s*:?-{2,}:?\\s*(\\|\\s*:?-{2,}:?\\s*)*\\|?$")
  private static let task = NSRegularExpression.make("^\\[[ xX]\\]\\s+")
  private static let detectLink = NSRegularExpression.make("\\[[^\\]\\n]+\\]\\([^)\\n]+\\)")
  private static let detectBold = NSRegularExpression.make("\\*\\*[^*\\n]+\\*\\*")
  private static let detectHeading = NSRegularExpression.make("^#{1,6}\\s+\\S", options: .anchorsMatchLines)
  private static let detectBullets = NSRegularExpression.make("^\\s*[-*+]\\s+\\S", options: .anchorsMatchLines)
  private static let detectFence = NSRegularExpression.make("^\\s*(```|~~~)", options: .anchorsMatchLines)

  private static let inlineRules: [(NSRegularExpression, String)] = [
    (.make("!\\[([^\\]]*)\\]\\([^)]*\\)"), "$1"),
    (.make("\\[([^\\]]+)\\]\\([^)]*\\)"), "$1"),
    (.make("\\[([^\\]]+)\\]\\[[^\\]]*\\]"), "$1"),
    (.make("\\[\\^[^\\]]+\\]"), ""),
    (.make("<(https?://[^>\\s]+)>"), "$1"),
    (.make("<!--.*?-->", options: .dotMatchesLineSeparators), ""),
    (.make("</?[A-Za-z][^>]*>"), ""),
    (.make("`+([^`]+)`+"), "$1"),
    (.make("(\\*\\*|__)(?=\\S)(.+?)(?<=\\S)\\1"), "$2"),
    (.make("\\*(?=\\S)(.+?)(?<=\\S)\\*"), "$1"),
    (.make("(?<![\\p{L}\\p{N}_])_(?=\\S)(.+?)(?<=\\S)_(?![\\p{L}\\p{N}_])"), "$1"),
    (.make("~~(.+?)~~"), "$1"),
    (.make("\\\\([\\\\`*_{}\\[\\]()#+\\-.!>|~])"), "$1")
  ]

  static func looksLikeMarkdown(_ text: String) -> Bool {
    let whole = NSRange(text.startIndex..., in: text)
    if detectHeading.firstMatch(in: text, options: [], range: whole) != nil { return true }
    if detectFence.firstMatch(in: text, options: [], range: whole) != nil { return true }
    if detectLink.matches(text) || detectBold.matches(text) { return true }
    return detectBullets.numberOfMatches(in: text, options: [], range: whole) >= 2
  }

  static func inline(_ text: String) -> String {
    var s = text
    for (rule, template) in inlineRules { s = rule.replacing(in: s, with: template) }
    return s.collapsedWhitespace
  }

  static func parse(_ text: String) -> (blocks: [TextBlock], title: String?) {
    var lines = text.components(separatedBy: "\n")
    var title: String?
    if lines.first?.trimmingCharacters(in: .whitespaces) == "---",
       let end = lines.dropFirst().prefix(60).firstIndex(where: { $0.trimmingCharacters(in: .whitespaces) == "---" }) {
      for line in lines[1..<end] {
        let parts = line.split(separator: ":", maxSplits: 1).map { $0.trimmingCharacters(in: .whitespaces) }
        if parts.count == 2, parts[0].lowercased() == "title", !parts[1].isEmpty {
          title = parts[1].trimmingCharacters(in: CharacterSet(charactersIn: "\"'"))
        }
      }
      lines.removeSubrange(0...end)
    }

    var blocks: [TextBlock] = []
    var paragraph: [String] = []
    var code: [String] = []
    var inFence = false

    func flushParagraph() {
      guard !paragraph.isEmpty else { return }
      let text = inline(paragraph.joined(separator: " "))
      if !text.isEmpty { blocks.append(TextBlock(text: text)) }
      paragraph = []
    }
    func flushCode() {
      let text = code.joined(separator: " ").collapsedWhitespace
      if !text.isEmpty { blocks.append(TextBlock(text: text)) }
      code = []
    }

    for raw in lines {
      var line = raw.trimmingCharacters(in: .whitespaces)
      if line.hasPrefix("```") || line.hasPrefix("~~~") {
        if inFence {
          flushCode()
          inFence = false
        } else {
          flushParagraph()
          inFence = true
        }
        continue
      }
      if inFence {
        code.append(line)
        continue
      }
      while line.hasPrefix(">") { line = String(line.dropFirst()).trimmingCharacters(in: .whitespaces) }
      if line.isEmpty {
        flushParagraph()
        continue
      }
      if setextEquals.matches(line), !paragraph.isEmpty {
        let text = inline(paragraph.joined(separator: " "))
        paragraph = []
        if !text.isEmpty { blocks.append(TextBlock(text: text, isHeading: true)) }
        continue
      }
      if setextDash.matches(line), !paragraph.isEmpty, listItem.firstCapture(in: paragraph[0]) == nil {
        let text = inline(paragraph.joined(separator: " "))
        paragraph = []
        if !text.isEmpty { blocks.append(TextBlock(text: text, isHeading: true)) }
        continue
      }
      if looseRule.matches(line) || setextEquals.matches(line) || setextDash.matches(line) {
        flushParagraph()
        continue
      }
      if emptyHeading.matches(line) {
        flushParagraph()
        continue
      }
      if let captured = heading.firstCapture(in: line) {
        flushParagraph()
        let text = inline(captured)
        if !text.isEmpty { blocks.append(TextBlock(text: text, isHeading: true)) }
        continue
      }
      if line.hasPrefix("|") {
        flushParagraph()
        if tableSeparator.matches(line) { continue }
        let cells = line.split(separator: "|").map { inline(String($0)) }.filter { !$0.isEmpty }
        if !cells.isEmpty { blocks.append(TextBlock(text: cells.joined(separator: "; "))) }
        continue
      }
      if let item = listItem.firstCapture(in: line) {
        flushParagraph()
        paragraph = [task.replacing(in: item, with: "")]
        continue
      }
      paragraph.append(line)
    }
    if inFence { flushCode() }
    flushParagraph()
    return (blocks, title)
  }
}
