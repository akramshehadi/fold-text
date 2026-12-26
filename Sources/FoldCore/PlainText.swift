import Foundation

enum PlainText {
  private static let wrapLimit = 90
  private static let rule = NSRegularExpression.make("^\\s*([-=*_~#])(\\s*\\1){2,}\\s*$")
  private static let bullet = NSRegularExpression.make("^[\\u2022\\u00B7\\u25AA\\u25E6\\u2043*+-]\\s+(?=\\S)")
  private static let terminal = CharacterSet(charactersIn: ".!?…:\"”’)»」。！？")

  static func blocks(_ text: String, rewrap: Bool) -> [TextBlock] {
    let lines = text.components(separatedBy: "\n").map { $0.trimmingCharacters(in: .whitespaces) }
    let wrapWidth = lines.map(\.count).filter { $0 < wrapLimit }.max() ?? 0
    var paragraphs: [String] = []
    var current = ""
    var previousLine = ""

    func flush() {
      if !current.isEmpty { paragraphs.append(current) }
      current = ""
    }

    for raw in lines {
      if raw.isEmpty || rule.matches(raw) {
        flush()
        continue
      }
      let line = bullet.replacing(in: raw, with: "")
      let isBullet = line != raw
      if rewrap, !current.isEmpty, !isBullet, joins(previousLine, line, wrapWidth: wrapWidth) {
        current = merge(current, line)
      } else {
        flush()
        current = line
      }
      previousLine = line
    }
    flush()
    return paragraphs.map { TextBlock(text: $0) }
  }

  private static func joins(_ previous: String, _ next: String, wrapWidth: Int) -> Bool {
    guard previous.count < wrapLimit, next.count < wrapLimit else { return false }
    guard previous.count * 10 >= wrapWidth * 6 else { return false }
    guard let last = previous.unicodeScalars.last else { return false }
    return !terminal.contains(last)
  }

  private static func merge(_ previous: String, _ next: String) -> String {
    if previous.hasSuffix("-"), previous.count > 1 {
      let beforeHyphen = previous[previous.index(previous.endIndex, offsetBy: -2)]
      if beforeHyphen.isLetter, next.first?.isLowercase == true {
        return String(previous.dropLast()) + next
      }
    }
    return previous + " " + next
  }
}
