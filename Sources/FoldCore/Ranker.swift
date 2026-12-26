import Accelerate
import Foundation
import NaturalLanguage

public struct Ranking: Equatable, Sendable {
  public let order: [Int]

  public init(order: [Int]) {
    self.order = order
  }
}

public enum Ranker {
  static let denseLimit = 800
  static let window = 60
  /// Above this many sentences the on-device sentence model costs about a millisecond per sentence even spread over
  /// every core, so very long texts are ranked with the lexical embedder instead and finish in well under a second.
  static let semanticLimit = 2000

  private static let dependents: Set<String> = [
    "this", "that", "these", "those", "it", "he", "she", "they", "his", "her", "their", "its", "however", "but",
    "so", "and", "or", "yet", "then", "also", "instead", "still", "together", "none", "here", "there", "such",
    "both", "neither", "nor", "otherwise", "thus", "therefore", "meanwhile", "moreover", "furthermore", "indeed",
    "if", "because", "which", "hence", "nevertheless", "nonetheless", "consequently", "additionally", "although",
    "though", "whereas", "similarly", "conversely"
  ]

  /// A fragment, a sentence with no verb, or a list or citation entry is kept in the ranking but scored at a quarter.
  private static let weakFactor = 0.25
  private static let listMarker = NSRegularExpression.make("^\\s*(?:[\u{2191}-\u{2193}\u{2190}\u{2192}\u{25B2}\u{25BC}\u{25BA}\u{2022}\u{25E6}\u{25AA}\u{2023}\u{00B7}*>]|[-\u{2013}\u{2014}]\\s|\\d{1,3}[.)]\\s)")
  private static let titledYear = NSRegularExpression.make(
    "^[^()]{0,120}\\((?:1[4-9]|20)\\d\\d[a-z]?\\)[.,:;]?\\s*(?:[\\p{Lu}\"\u{201C}'][^.!?()]*)?\\.?$")
  private static let subtitledYear = NSRegularExpression.make("^[^.!?()]{0,300}:[^.!?():]*\\((?:1[4-9]|20)\\d\\d[a-z]?\\)")

  public static func leadRanking(_ doc: Document) -> Ranking {
    let sentences = doc.sentences
    var firsts: [Int] = []
    var rest: [Int] = []
    var seenParagraph = -1
    for s in sentences where !s.isHeading {
      if s.paragraph != seenParagraph {
        seenParagraph = s.paragraph
        firsts.append(s.index)
      } else {
        rest.append(s.index)
      }
    }
    return Ranking(order: weaveHeadings(into: firsts + rest, sentences: sentences))
  }

  public static func rank(_ doc: Document, embedder: Embedder, progress: ((Double) -> Void)? = nil) -> Ranking {
    let sentences = doc.sentences
    let n = sentences.count
    guard n > 0 else {
      progress?(1)
      return Ranking(order: [])
    }
    let content = sentences.filter { !$0.isHeading }
    let m = content.count
    guard m > 0 else {
      progress?(1)
      return Ranking(order: Array(0..<n))
    }

    var reported = 0.0
    func report(_ value: Double) {
      guard let progress, value > reported + 0.005 || value >= 1 else { return }
      reported = max(reported, min(1, value))
      progress(reported)
    }
    report(0.001)

    let texts = content.map(\.text)
    let embedded = m > semanticLimit ? nil : embedder.vectors(for: texts, progress: { report(0.3 * $0) })
    let unit = normalizedVectors(embedded, count: m) ?? normalizedVectors(LexicalEmbedder().vectors(for: texts), count: m)
    guard let unit else { return Ranking(order: weaveHeadings(into: content.map(\.index), sentences: sentences)) }
    report(0.3)

    let dim = unit.dimension
    let graph = unit.flat.withUnsafeBufferPointer { buffer -> Graph in
      let base = buffer.baseAddress!
      let similarityRows = Graph(count: m, window: m <= denseLimit ? m : window, base: base, dim: dim) { report(0.3 + 0.3 * $0) }
      return similarityRows
    }

    let centroid = centroidSimilarities(unit: unit, count: m)
    report(0.62)
    let textRank = graph.textRank()
    report(0.7)

    let weak = proseWeakness(content.map(\.text), language: doc.language, checkVerbs: m <= semanticLimit)
    let base = baseScores(content: content, centroid: centroid, textRank: textRank, weak: weak)
    let parents = parentLinks(content: content)
    let chosen = selectGreedily(base: base, parents: parents, graph: graph) { report(0.7 + 0.3 * $0) }
    report(1)
    return Ranking(order: weaveHeadings(into: chosen.map { content[$0].index }, sentences: sentences))
  }

  private struct Vectors {
    var flat: [Double]
    var dimension: Int
  }

  private static func normalizedVectors(_ vectors: [[Double]]?, count: Int) -> Vectors? {
    guard let vectors, vectors.count == count, let dim = vectors.first?.count, dim > 0,
          vectors.allSatisfy({ $0.count == dim }) else { return nil }
    var flat = [Double](repeating: 0, count: count * dim)
    for (i, v) in vectors.enumerated() {
      var sumSquares = 0.0
      for x in v where x.isFinite { sumSquares += x * x }
      let norm = sumSquares.squareRoot()
      guard norm > 0 else { continue }
      for (j, x) in v.enumerated() where x.isFinite { flat[i * dim + j] = x / norm }
    }
    return Vectors(flat: flat, dimension: dim)
  }

  private static func centroidSimilarities(unit: Vectors, count m: Int) -> [Double] {
    let dim = unit.dimension
    var centroid = [Double](repeating: 0, count: dim)
    for i in 0..<m { for j in 0..<dim { centroid[j] += unit.flat[i * dim + j] } }
    let norm = centroid.reduce(0) { $0 + $1 * $1 }.squareRoot()
    if norm > 0 { centroid = centroid.map { $0 / norm } }
    var out = [Double](repeating: 0, count: m)
    for i in 0..<m {
      var d = 0.0
      unit.flat.withUnsafeBufferPointer { a in
        centroid.withUnsafeBufferPointer { b in
          vDSP_dotprD(a.baseAddress! + i * dim, 1, b.baseAddress!, 1, &d, vDSP_Length(dim))
        }
      }
      out[i] = d
    }
    return minMax(out)
  }

  private static func minMax(_ x: [Double]) -> [Double] {
    guard let lo = x.min(), let hi = x.max() else { return x }
    return x.map { ($0 - lo) / (hi - lo + 1e-9) }
  }

  private static func firstWord(_ text: String) -> String {
    var word = ""
    for ch in text {
      if ch.isLetter {
        word.append(ch)
      } else if !word.isEmpty {
        break
      }
    }
    return word.lowercased()
  }

  private static func parentLinks(content: [Sentence]) -> [Int?] {
    content.enumerated().map { position, sentence in
      position > 0 && dependents.contains(firstWord(sentence.text)) ? position - 1 : nil
    }
  }

  static func proseWeakness(_ texts: [String], language: NLLanguage?, checkVerbs: Bool) -> [Bool] {
    let verbs = checkVerbs ? VerbFinder(language: language) : nil
    return texts.map { text in
      text.wordCount < 5 || looksLikeListEntry(text) || looksUnfinished(text)
        || (verbs.map { !$0.hasVerb(text) } ?? false)
    }
  }

  /// A lead-in that ends in a colon promises something the fold would hide, and a piece that starts in lower
  /// case and never reaches a full stop is the tail of a list. Neither stands alone.
  static func looksUnfinished(_ text: String) -> Bool {
    let trimmed = text.trimmingCharacters(in: .whitespacesAndNewlines)
    guard let first = trimmed.first, let last = trimmed.last else { return false }
    if last == ":" { return true }
    let closers: Set<Character> = [".", "!", "?", "\u{2026}", "\"", "\u{201D}", "'", "\u{2019}", "\u{3002}"]
    return first.isLowercase && !closers.contains(last)
  }

  static func looksLikeListEntry(_ text: String) -> Bool {
    if listMarker.matches(text) { return true }
    if text.contains("ISBN") || text.contains("Archived from the original") { return true }
    var noise = 0
    var total = 0
    for ch in text {
      total += 1
      if ch.isNumber || ch.isPunctuation || ch.isSymbol { noise += 1 }
    }
    if total > 0, noise * 3 > total { return true }
    return titledYear.matches(text) || subtitledYear.matches(text)
  }

  private struct VerbFinder {
    private let tagger = NLTagger(tagSchemes: [.lexicalClass])
    private let language: NLLanguage

    /// Nil when the system cannot tag the language, so such a document is never penalised for lacking verbs.
    init?(language: NLLanguage?) {
      guard let language, NLTagger.availableTagSchemes(for: .word, language: language).contains(.lexicalClass) else {
        return nil
      }
      self.language = language
    }

    func hasVerb(_ text: String) -> Bool {
      tagger.string = text
      let range = text.startIndex..<text.endIndex
      tagger.setLanguage(language, range: range)
      var found = false
      tagger.enumerateTags(in: range, unit: .word, scheme: .lexicalClass,
                           options: [.omitWhitespace, .omitPunctuation]) { tag, _ in
        if tag == .verb {
          found = true
          return false
        }
        return true
      }
      return found
    }
  }

  private static func baseScores(content: [Sentence], centroid: [Double], textRank: [Double], weak: [Bool]) -> [Double] {
    let m = content.count
    var ordinal: [Int] = []
    var seen = -1
    var current = -1
    for s in content {
      if s.paragraph != seen {
        seen = s.paragraph
        current += 1
      }
      ordinal.append(current)
    }
    let lastParagraph = ordinal.last ?? 0
    let parents = parentLinks(content: content)
    var scores = [Double](repeating: 0, count: m)
    for i in 0..<m {
      let s = content[i]
      let words = s.text.wordCount
      var score = 0.45 * centroid[i] + 0.25 * textRank[i]
      score += s.indexInParagraph == 0 ? 0.30 : (s.indexInParagraph == 1 ? 0.08 : 0)
      score += 0.25 * exp(-Double(ordinal[i]) / 1.5)
      if ordinal[i] == lastParagraph { score += 0.06 }
      if words < 6 { score -= 0.35 } else if words < 9 { score -= 0.12 }
      if words > 40 { score -= 0.1 }
      if s.text.hasSuffix("?") || s.text.hasSuffix("？") { score -= 0.3 }
      if parents[i] != nil { score -= s.indexInParagraph == 0 ? 0.30 : 0.08 }
      if i == 0, words >= 5 { score += 0.5 }
      if weak[i] { score = score > 0 ? score * weakFactor : score / weakFactor }
      scores[i] = score
    }
    return scores
  }

  private static func selectGreedily(base: [Double], parents: [Int?], graph: Graph, progress: (Double) -> Void) -> [Int] {
    let m = base.count
    var chosen = [Bool](repeating: false, count: m)
    var closest = [Double](repeating: 0, count: m)
    var order: [Int] = []
    order.reserveCapacity(m)
    let step = max(1, m / 50)
    while order.count < m {
      var best = -1
      var bestValue = -Double.infinity
      for i in 0..<m where !chosen[i] {
        if let p = parents[i], !chosen[p] { continue }
        let s = closest[i]
        let value = base[i] - 0.35 * s - 2.5 * max(0, s - 0.8)
        if value > bestValue {
          bestValue = value
          best = i
        }
      }
      chosen[best] = true
      order.append(best)
      graph.forEachNeighbor(of: best) { j, w in closest[j] = max(closest[j], w) }
      if order.count % step == 0 { progress(Double(order.count) / Double(m)) }
    }
    return order
  }

  static func weaveHeadings(into contentOrder: [Int], sentences: [Sentence]) -> [Int] {
    var sectionHeading = [Int?](repeating: nil, count: sentences.count)
    var lastHeading: Int?
    for s in sentences {
      if s.isHeading { lastHeading = s.index } else { sectionHeading[s.index] = lastHeading }
    }
    var emitted = [Bool](repeating: false, count: sentences.count)
    var out: [Int] = []
    out.reserveCapacity(sentences.count)
    for c in contentOrder {
      out.append(c)
      emitted[c] = true
      guard let h = sectionHeading[c], !emitted[h] else { continue }
      var first = h
      while first > 0, sentences[first - 1].isHeading, !emitted[first - 1] { first -= 1 }
      for x in first...h where !emitted[x] {
        out.append(x)
        emitted[x] = true
      }
    }
    for s in sentences where s.isHeading && !emitted[s.index] { out.append(s.index) }
    return out
  }

  private struct Graph {
    let count: Int
    var neighbors: [[Int32]]
    var weights: [[Double]]
    var rowSums: [Double]

    init(count: Int, window: Int, base: UnsafePointer<Double>, dim: Int, progress: (Double) -> Void) {
      self.count = count
      neighbors = [[Int32]](repeating: [], count: count)
      weights = [[Double]](repeating: [], count: count)
      rowSums = [Double](repeating: 0, count: count)
      let step = max(1, count / 50)
      for i in 0..<count {
        let upper = min(count - 1, i + window)
        if i < upper {
          for j in (i + 1)...upper {
            var d = 0.0
            vDSP_dotprD(base + i * dim, 1, base + j * dim, 1, &d, vDSP_Length(dim))
            guard d > 1e-6 else { continue }
            neighbors[i].append(Int32(j))
            weights[i].append(d)
            neighbors[j].append(Int32(i))
            weights[j].append(d)
            rowSums[i] += d
            rowSums[j] += d
          }
        }
        if i % step == 0 { progress(Double(i) / Double(count)) }
      }
    }

    func forEachNeighbor(of i: Int, _ body: (Int, Double) -> Void) {
      let js = neighbors[i]
      let ws = weights[i]
      for k in 0..<js.count { body(Int(js[k]), ws[k]) }
    }

    func textRank() -> [Double] {
      let n = Double(count)
      var rank = [Double](repeating: 1 / n, count: count)
      for _ in 0..<40 {
        var next = [Double](repeating: 0.15 / n, count: count)
        var dangling = 0.0
        for j in 0..<count {
          guard rowSums[j] > 0 else {
            dangling += rank[j]
            continue
          }
          let share = 0.85 * rank[j] / rowSums[j]
          let js = neighbors[j]
          let ws = weights[j]
          for k in 0..<js.count { next[Int(js[k])] += share * ws[k] }
        }
        let spread = 0.85 * dangling / n
        var delta = 0.0
        for i in 0..<count {
          next[i] += spread
          delta += abs(next[i] - rank[i])
        }
        rank = next
        if delta < 1e-10 { break }
      }
      return Ranker.minMax(rank)
    }
  }
}
