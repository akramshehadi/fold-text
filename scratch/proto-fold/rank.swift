import Foundation
import NaturalLanguage
#if canImport(FoundationModels)
import FoundationModels
#endif

let text = try! String(contentsOfFile: CommandLine.arguments[1], encoding: .utf8)
let tok = NLTokenizer(unit: .sentence); tok.string = text
var sents: [String] = []
tok.enumerateTokens(in: text.startIndex..<text.endIndex) { r, _ in
  let s = text[r].trimmingCharacters(in: .whitespacesAndNewlines); if !s.isEmpty { sents.append(s) }; return true }
print("sentences:", sents.count)
let t0 = Date()
guard let emb = NLEmbedding.sentenceEmbedding(for: .english) else { print("NO sentence embedding"); exit(1) }
print("embedding dim", emb.dimension, "load", Date().timeIntervalSince(t0))
let t1 = Date()
let vecs = sents.map { emb.vector(for: $0) ?? [] }
print("embed time", Date().timeIntervalSince(t1))
func cos(_ a: [Double], _ b: [Double]) -> Double {
  if a.isEmpty || b.isEmpty { return 0 }
  var d = 0.0, na = 0.0, nb = 0.0
  for i in 0..<a.count { d += a[i]*b[i]; na += a[i]*a[i]; nb += b[i]*b[i] }
  return d / (sqrt(na)*sqrt(nb) + 1e-9) }
let n = sents.count
var sim = Array(repeating: Array(repeating: 0.0, count: n), count: n)
for i in 0..<n { for j in 0..<n where i != j { sim[i][j] = max(0, cos(vecs[i], vecs[j])) } }
var score = Array(repeating: 1.0/Double(n), count: n)
for _ in 0..<40 {
  var next = Array(repeating: 0.15/Double(n), count: n)
  for j in 0..<n { let s = sim[j].reduce(0,+); if s == 0 { continue }
    for i in 0..<n { next[i] += 0.85 * score[j] * sim[j][i] / s } }
  score = next }
let order = (0..<n).sorted { score[$0] > score[$1] }
for k in [1, 3, 8] {
  print("\n=== top \(k) ===")
  for i in order.prefix(k).sorted() { print("[\(i)] \(sents[i])") }
}
#if canImport(FoundationModels)
if #available(macOS 26.0, *) {
  print("\nFoundationModels availability:", SystemLanguageModel.default.availability)
}
#else
print("no FoundationModels module")
#endif
