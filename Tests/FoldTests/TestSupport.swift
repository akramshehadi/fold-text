import AppKit
import XCTest
import FoldCore

enum SampleText {
  static func document(sentences count: Int, wordsPerSentence: Int = 14, perParagraph: Int = 5) -> Document {
    let words = ["harbor", "ledger", "signal", "winter", "orchard", "engine", "candle", "meadow", "archive", "river", "lantern", "garden"]
    var paragraphs: [String] = []
    var current: [String] = []
    for i in 0..<count {
      var parts = ["Sentence \(i) of the \(words[i % words.count]) record tells"]
      for j in 0..<wordsPerSentence { parts.append(words[(i * 7 + j * 3) % words.count]) }
      current.append(parts.joined(separator: " ") + ".")
      if current.count == perParagraph || i == count - 1 {
        paragraphs.append(current.joined(separator: " "))
        current = []
      }
    }
    return Document(text: paragraphs.joined(separator: "\n\n"))
  }
}

func spinMainLoop(for seconds: TimeInterval) {
  RunLoop.main.run(until: Date().addingTimeInterval(seconds))
}
