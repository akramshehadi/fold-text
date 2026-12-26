import Foundation

extension String {
  var collapsedWhitespace: String {
    var out = ""
    out.reserveCapacity(utf8.count)
    var pendingSpace = false
    for ch in self {
      if ch.isWhitespace {
        pendingSpace = !out.isEmpty
        continue
      }
      if ch == "\u{200B}" || ch == "\u{FEFF}" || ch == "\u{00AD}" || ch == "\u{2060}" { continue }
      if pendingSpace {
        out.append(" ")
        pendingSpace = false
      }
      out.append(ch)
    }
    return out
  }

  var normalizedNewlines: String {
    var s = self
    if s.contains("\r") { s = s.replacingOccurrences(of: "\r\n", with: "\n").replacingOccurrences(of: "\r", with: "\n") }
    if s.contains("\u{2028}") || s.contains("\u{2029}") || s.contains("\u{0C}") {
      s = s.replacingOccurrences(of: "\u{2028}", with: "\n").replacingOccurrences(of: "\u{2029}", with: "\n").replacingOccurrences(of: "\u{0C}", with: "\n")
    }
    return s
  }

  var hasContent: Bool {
    unicodeScalars.contains { $0.properties.isAlphabetic || CharacterSet.decimalDigits.contains($0) || $0.properties.isEmojiPresentation || $0.properties.numericType != nil }
  }

  var wordCount: Int {
    let words = split(whereSeparator: { $0.isWhitespace }).count
    if words < 3 {
      let cjk = unicodeScalars.filter { ($0.value >= 0x3040 && $0.value <= 0x9FFF) || ($0.value >= 0xAC00 && $0.value <= 0xD7AF) }.count
      if cjk * 2 > count { return max(words, count / 2) }
    }
    return words
  }
}

extension NSRegularExpression {
  static func make(_ pattern: String, options: NSRegularExpression.Options = []) -> NSRegularExpression {
    do {
      return try NSRegularExpression(pattern: pattern, options: options)
    } catch {
      preconditionFailure("invalid pattern \(pattern)")
    }
  }

  func replacing(in string: String, with template: String) -> String {
    let range = NSRange(string.startIndex..., in: string)
    return stringByReplacingMatches(in: string, options: [], range: range, withTemplate: template)
  }

  func matches(_ string: String) -> Bool {
    firstMatch(in: string, options: [], range: NSRange(string.startIndex..., in: string)) != nil
  }

  func firstCapture(in string: String, group: Int = 1) -> String? {
    guard let m = firstMatch(in: string, options: [], range: NSRange(string.startIndex..., in: string)),
          group < m.numberOfRanges, let r = Range(m.range(at: group), in: string) else { return nil }
    return String(string[r])
  }
}
