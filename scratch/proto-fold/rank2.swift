import Foundation
import NaturalLanguage

let text = try! String(contentsOfFile: CommandLine.arguments[1], encoding: .utf8)
struct S { var text: String; var para: Int; var idxInPara: Int }
var sents: [S] = []
let paras = text.components(separatedBy: "\n").map { $0.trimmingCharacters(in: .whitespaces) }.filter { !$0.isEmpty }
for (p, para) in paras.enumerated() {
  let tok = NLTokenizer(unit: .sentence); tok.string = para; var k = 0
  tok.enumerateTokens(in: para.startIndex..<para.endIndex) { r, _ in
    let s = para[r].trimmingCharacters(in: .whitespacesAndNewlines)
    if !s.isEmpty { sents.append(S(text: s, para: p, idxInPara: k)); k += 1 }; return true }
}
let n = sents.count
let emb = NLEmbedding.sentenceEmbedding(for: .english)!
let vecs = sents.map { emb.vector(for: $0.text) ?? Array(repeating: 0, count: 512) }
func cos(_ a: [Double], _ b: [Double]) -> Double {
  var d = 0.0, na = 0.0, nb = 0.0
  for i in 0..<a.count { d += a[i]*b[i]; na += a[i]*a[i]; nb += b[i]*b[i] }
  return d / (sqrt(na)*sqrt(nb) + 1e-9) }
func norm(_ x: [Double]) -> [Double] { let lo = x.min()!, hi = x.max()!; return x.map { ($0-lo)/(hi-lo+1e-9) } }
var centroid = Array(repeating: 0.0, count: 512)
for v in vecs { for i in 0..<512 { centroid[i] += v[i] } }
let cen = norm(vecs.map { cos($0, centroid) })
var sim = Array(repeating: Array(repeating: 0.0, count: n), count: n)
for i in 0..<n { for j in 0..<n where i != j { sim[i][j] = max(0, cos(vecs[i], vecs[j])) } }
var tr = Array(repeating: 1.0/Double(n), count: n)
for _ in 0..<40 { var nx = Array(repeating: 0.15/Double(n), count: n)
  for j in 0..<n { let s = sim[j].reduce(0,+); if s == 0 { continue }; for i in 0..<n { nx[i] += 0.85*tr[j]*sim[j][i]/s } }; tr = nx }
let trn = norm(tr)
let dependentStarts: Set<String> = ["this","that","these","those","it","he","she","they","his","her","their","its","however","but","so","and","or","yet","then","also","instead","still","together","none","here","there","such","both","neither","nor","otherwise","thus","therefore","meanwhile","moreover","furthermore","indeed","if"]
let lastPara = sents.last!.para
var base = [Double](repeating: 0, count: n)
var parent = [Int?](repeating: nil, count: n)
for i in 0..<n {
  let s = sents[i]
  let words = s.text.split(separator: " ")
  let first = words.first.map { $0.lowercased().trimmingCharacters(in: .punctuationCharacters) } ?? ""
  var sc = 0.45*cen[i] + 0.25*trn[i]
  sc += s.idxInPara == 0 ? 0.30 : (s.idxInPara == 1 ? 0.08 : 0)
  sc += 0.25 * exp(-Double(s.para) / 1.5)
  if s.para == lastPara { sc += 0.06 }
  if words.count < 6 { sc -= 0.35 } else if words.count < 9 { sc -= 0.12 }
  if words.count > 40 { sc -= 0.1 }
  if s.text.hasSuffix("?") { sc -= 0.3 }
  if dependentStarts.contains(first) && i > 0 { parent[i] = i-1; sc -= (s.idxInPara == 0 ? 0.30 : 0.08) }
  if i == 0 { sc += 0.5 }
  base[i] = sc
}
// greedy MMR with dependency: a sentence is eligible only once its parent is chosen
var chosen: [Int] = []; var inSet = Set<Int>()
while chosen.count < n {
  var best = -1; var bestV = -Double.infinity
  for i in 0..<n where !inSet.contains(i) {
    if let p = parent[i], !inSet.contains(p) { continue }
    let red = chosen.map { sim[i][$0] }.max() ?? 0
    let v = base[i] - 0.35*red
    if v > bestV { bestV = v; best = i }
  }
  chosen.append(best); inSet.insert(best)
}
for k in [1, 3, 6, 12] {
  print("\n=== \(k) ===")
  for i in chosen.prefix(k).sorted() { print("[\(i) p\(sents[i].para)] \(sents[i].text)") }
}
