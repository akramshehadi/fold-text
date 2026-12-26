import Foundation
import NaturalLanguage

public protocol Embedder: Sendable {
  func vectors(for sentences: [String]) -> [[Double]]?
  func vectors(for sentences: [String], progress: ((Double) -> Void)?) -> [[Double]]?
}

public extension Embedder {
  func vectors(for sentences: [String], progress: ((Double) -> Void)?) -> [[Double]]? {
    vectors(for: sentences)
  }
}

public struct NLSentenceEmbedder: Embedder {
  public let language: NLLanguage

  public init(language: NLLanguage) {
    self.language = language
  }

  public func vectors(for sentences: [String]) -> [[Double]]? {
    vectors(for: sentences, progress: nil)
  }

  public func vectors(for sentences: [String], progress: ((Double) -> Void)?) -> [[Double]]? {
    guard let embedding = NLEmbedding.sentenceEmbedding(for: language) else { return nil }
    let zero = [Double](repeating: 0, count: embedding.dimension)
    var found = 0
    var out: [[Double]] = []
    out.reserveCapacity(sentences.count)
    let step = max(1, sentences.count / 50)
    for (i, sentence) in sentences.enumerated() {
      if let v = embedding.vector(for: sentence) {
        out.append(v)
        found += 1
      } else {
        out.append(zero)
      }
      if i % step == 0 { progress?(Double(i) / Double(sentences.count)) }
    }
    return found == 0 ? nil : out
  }
}

public struct LexicalEmbedder: Embedder {
  static let dimensions = 1024

  public init() {}

  public func vectors(for sentences: [String]) -> [[Double]]? {
    let bags = sentences.map { LexicalEmbedder.bag(of: $0) }
    var documentFrequency: [String: Int] = [:]
    for bag in bags { for term in bag.keys { documentFrequency[term, default: 0] += 1 } }
    let total = Double(sentences.count)
    return bags.map { bag in
      var vector = [Double](repeating: 0, count: LexicalEmbedder.dimensions)
      for (term, count) in bag {
        let idf = log((total + 1) / (Double(documentFrequency[term] ?? 1) + 1)) + 1
        let hash = LexicalEmbedder.fnv1a(term)
        let slot = Int(hash % UInt64(LexicalEmbedder.dimensions))
        let sign: Double = (hash >> 40) & 1 == 0 ? 1 : -1
        vector[slot] += sign * (1 + log(Double(count))) * idf
      }
      return vector
    }
  }

  static func bag(of sentence: String) -> [String: Int] {
    var bag: [String: Int] = [:]
    var word = ""
    func commit() {
      defer { word = "" }
      guard word.count > 1 || word.unicodeScalars.contains(where: { CharacterSet.decimalDigits.contains($0) }) else { return }
      guard !stopWords.contains(word) else { return }
      bag[stem(word), default: 0] += 1
    }
    for scalar in sentence.lowercased().unicodeScalars {
      if scalar.properties.isAlphabetic || CharacterSet.decimalDigits.contains(scalar) || scalar.properties.generalCategory == .nonspacingMark {
        word.unicodeScalars.append(scalar)
      } else if scalar == "'" || scalar == "’" {
        continue
      } else {
        commit()
      }
    }
    commit()
    return bag
  }

  static func stem(_ word: String) -> String {
    guard word.count > 3, word.utf8.allSatisfy({ $0 >= 97 && $0 <= 122 }) else { return word }
    var w = word
    if w.hasSuffix("sses") {
      w.removeLast(2)
    } else if w.hasSuffix("ies"), w.count > 4 {
      w.removeLast(3)
      w += "y"
    } else if w.hasSuffix("s"), !w.hasSuffix("ss"), !w.hasSuffix("us"), !w.hasSuffix("is") {
      w.removeLast()
    }
    if w.hasSuffix("ing"), w.count > 5 {
      w.removeLast(3)
      w = undouble(w)
    } else if w.hasSuffix("ed"), w.count > 4 {
      w.removeLast(2)
      w = undouble(w)
    } else if w.hasSuffix("ly"), w.count > 5 {
      w.removeLast(2)
    } else if w.hasSuffix("ness"), w.count > 6 {
      w.removeLast(4)
    }
    if w.hasSuffix("e"), w.count > 4 { w.removeLast() }
    return w
  }

  private static func undouble(_ w: String) -> String {
    let u = Array(w.utf8)
    guard u.count > 3, u[u.count - 1] == u[u.count - 2] else { return w }
    let c = Character(UnicodeScalar(u[u.count - 1]))
    return "lsz".contains(c) ? w : String(w.dropLast())
  }

  private static func fnv1a(_ s: String) -> UInt64 {
    var h: UInt64 = 0xcbf29ce484222325
    for b in s.utf8 {
      h ^= UInt64(b)
      h = h &* 0x100000001b3
    }
    return h
  }

  static let stopWords = Set<String>([
    "a", "about", "above", "after", "again", "against", "all", "also", "am", "an", "and", "any", "are", "as", "at",
    "be", "because", "been", "before", "being", "below", "between", "both", "but", "by", "can", "cannot", "could",
    "did", "do", "does", "doing", "down", "during", "each", "even", "few", "for", "from", "further", "had", "has",
    "have", "having", "he", "her", "here", "hers", "herself", "him", "himself", "his", "how", "however", "i", "if",
    "in", "into", "is", "it", "its", "itself", "just", "least", "less", "like", "may", "me", "more", "most", "much",
    "must", "my", "myself", "no", "nor", "not", "now", "of", "off", "on", "once", "one", "only", "or", "other",
    "ought", "our", "ours", "ourselves", "out", "over", "own", "rather", "same", "shall", "she", "should", "so",
    "some", "still", "such", "than", "that", "the", "their", "theirs", "them", "themselves", "then", "there",
    "these", "they", "this", "those", "through", "thus", "to", "too", "under", "until", "up", "upon", "us", "very",
    "was", "we", "were", "what", "when", "where", "which", "while", "who", "whom", "whose", "why", "will", "with",
    "would", "yet", "you", "your", "yours", "yourself", "yourselves", "dont", "doesnt", "didnt", "isnt", "arent",
    "wasnt", "werent", "cant", "couldnt", "wouldnt", "shouldnt", "wont", "ive", "youve", "weve", "theyve", "im",
    "youre", "were", "theyre", "hes", "shes", "thats", "theres", "lets", "something", "everything", "anything"
  ])
}
