import Foundation

enum FooterText {
  /// `readingProgress` is nil once the ranking is final.
  static func summary(shown k: Int, of total: Int, readingProgress: Double?, cutShort: Bool = false) -> String {
    var text: String
    if cutShort {
      text = "cut short \u{00B7} widen"
    } else if k >= total {
      text = "everything \u{00B7} \(total) \(total == 1 ? "sentence" : "sentences")"
    } else {
      let percent = max(1, Int((Double(k) / Double(max(1, total)) * 100).rounded()))
      text = "\(k) of \(total) \u{00B7} \(percent)%"
    }
    if let readingProgress { text += " \u{00B7} " + reading(readingProgress) }
    return text
  }

  static func paged(page: Int, of pages: Int) -> String {
    "page \(page) of \(pages) \u{00B7} everything"
  }

  static func reading(_ progress: Double) -> String {
    let percent = Int(min(1, max(0, progress)) * 100)
    return percent == 0 ? "reading\u{2026}" : "reading \(percent)%"
  }

  /// Shown when a two-finger swipe arrives and there are no pages to turn.
  static func noPages(everythingShown: Bool) -> String {
    everythingShown ? "everything fits \u{00B7} no pages to turn" : "nothing to scroll \u{00B7} widen the window to unfold"
  }

  static func folded(_ count: Int) -> String {
    "\(count) \(count == 1 ? "sentence" : "sentences") folded here \u{00B7} click to unfold"
  }
}
