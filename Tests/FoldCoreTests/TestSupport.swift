import Foundation
import XCTest
@testable import FoldCore

final class BundleToken {}

enum Fixtures {
  static func url(_ name: String) throws -> URL {
    let bundle = Bundle(for: BundleToken.self)
    let base = try XCTUnwrap(bundle.resourceURL, "test bundle has no resource directory")
    let url = base.appendingPathComponent("Fixtures").appendingPathComponent(name)
    XCTAssertTrue(FileManager.default.fileExists(atPath: url.path), "missing fixture \(name)")
    return url
  }

  static func text(_ name: String) throws -> String {
    try String(contentsOf: url(name), encoding: .utf8)
  }
}

struct StubEmbedder: Embedder {
  let rows: [[Double]]?

  func vectors(for sentences: [String]) -> [[Double]]? {
    guard let rows else { return nil }
    return sentences.indices.map { rows[$0 % rows.count] }
  }
}

struct SeededGenerator {
  private var state: UInt64

  init(seed: UInt64) { state = seed }

  mutating func next() -> Int {
    state = state &* 6364136223846793005 &+ 1442695040888963407
    return Int(truncatingIfNeeded: state >> 33)
  }

  mutating func below(_ bound: Int) -> Int { next() % bound }
}

enum Synthetic {
  static let vocabulary: [String] = {
    let syllables = ["ka", "to", "mi", "ra", "ne", "lo", "su", "vi", "de", "pa", "gor", "lun", "bex", "tal", "min"]
    var words: [String] = []
    for a in syllables { for b in syllables { words.append(a + b) } }
    return words
  }()

  static let openers = ["However", "This", "Then", "It", "The", "A", "Every", "Some", "Most", "Our"]

  static func text(sentences count: Int, perParagraph: Int = 5, seed: UInt64 = 7) -> String {
    var rng = SeededGenerator(seed: seed)
    var paragraphs: [String] = []
    var current: [String] = []
    for i in 0..<count {
      let length = 8 + rng.below(10)
      var words = [openers[rng.below(openers.count)]]
      for _ in 0..<length { words.append(vocabulary[rng.below(vocabulary.count)]) }
      current.append(words.joined(separator: " ") + ".")
      if current.count == perParagraph || i == count - 1 {
        paragraphs.append(current.joined(separator: " "))
        current = []
      }
    }
    return paragraphs.joined(separator: "\n\n")
  }
}

func tempFile(_ name: String, contents: Data) throws -> URL {
  let directory = FileManager.default.temporaryDirectory.appendingPathComponent("FoldCoreTests-\(UUID().uuidString)")
  try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
  let url = directory.appendingPathComponent(name)
  try contents.write(to: url)
  return url
}

func tempFile(_ name: String, text: String) throws -> URL {
  try tempFile(name, contents: Data(text.utf8))
}
