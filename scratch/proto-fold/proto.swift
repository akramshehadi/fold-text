import AppKit
import NaturalLanguage
import CoreText

struct Sent { var text: String; var para: Int; var idxInPara: Int }

func rank(_ text: String) -> ([Sent], [Int]) {
  var sents: [Sent] = []
  let paras = text.components(separatedBy: "\n").map { $0.trimmingCharacters(in: .whitespaces) }.filter { !$0.isEmpty }
  for (p, para) in paras.enumerated() {
    let tok = NLTokenizer(unit: .sentence); tok.string = para; var k = 0
    tok.enumerateTokens(in: para.startIndex..<para.endIndex) { r, _ in
      let s = para[r].trimmingCharacters(in: .whitespacesAndNewlines)
      if !s.isEmpty { sents.append(Sent(text: s, para: p, idxInPara: k)); k += 1 }; return true }
  }
  let n = sents.count
  guard let emb = NLEmbedding.sentenceEmbedding(for: .english) else { return (sents, Array(0..<n)) }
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
  let dep: Set<String> = ["this","that","these","those","it","he","she","they","his","her","their","its","however","but","so","and","or","yet","then","also","instead","still","together","none","here","there","such","both","neither","nor","otherwise","thus","therefore","meanwhile","moreover","furthermore","indeed","if"]
  let lastPara = sents.last!.para
  var base = [Double](repeating: 0, count: n); var parent = [Int?](repeating: nil, count: n)
  for i in 0..<n {
    let s = sents[i]; let words = s.text.split(separator: " ")
    let first = words.first.map { $0.lowercased().trimmingCharacters(in: .punctuationCharacters) } ?? ""
    var sc = 0.45*cen[i] + 0.25*trn[i]
    sc += s.idxInPara == 0 ? 0.30 : (s.idxInPara == 1 ? 0.08 : 0)
    sc += 0.25 * exp(-Double(s.para) / 1.5)
    if s.para == lastPara { sc += 0.06 }
    if words.count < 6 { sc -= 0.35 } else if words.count < 9 { sc -= 0.12 }
    if words.count > 40 { sc -= 0.1 }
    if s.text.hasSuffix("?") { sc -= 0.3 }
    if dep.contains(first) && i > 0 { parent[i] = i-1; sc -= (s.idxInPara == 0 ? 0.30 : 0.08) }
    if i == 0 { sc += 0.5 }
    base[i] = sc
  }
  var chosen: [Int] = []; var inSet = Set<Int>()
  while chosen.count < n {
    var best = -1; var bestV = -Double.infinity
    for i in 0..<n where !inSet.contains(i) {
      if let p = parent[i], !inSet.contains(p) { continue }
      let v = base[i] - 0.35*(chosen.map { sim[i][$0] }.max() ?? 0)
      if v > bestV { bestV = v; best = i }
    }
    chosen.append(best); inSet.insert(best)
  }
  return (sents, chosen)
}

final class FoldView: NSView {
  var sents: [Sent] = []; var rankOf: [Int] = []
  var k = 1
  var born: [Int: CFTimeInterval] = [:]
  var timer: Timer?
  let font = NSFont(name: "NewYork-Regular", size: 17) ?? NSFont(descriptor: NSFont.systemFont(ofSize: 17).fontDescriptor.withDesign(.serif)!, size: 17)!
  let margin: CGFloat = 36, gap: CGFloat = 32, footer: CGFloat = 30

  func load(_ text: String) {
    let (s, order) = rank(text); sents = s
    rankOf = Array(repeating: 0, count: s.count)
    for (r, i) in order.enumerated() { rankOf[i] = r }
    refit(animated: false)
  }
  func columns(_ size: CGSize) -> [CGRect] {
    let w = size.width - 2*margin, h = size.height - margin - footer - 8
    let n = max(1, Int((w + gap) / (360 + gap)))
    var cw = (w - CGFloat(n-1)*gap) / CGFloat(n)
    var x0 = margin
    if n == 1 && cw > 560 { x0 += (cw - 560)/2; cw = 560 }
    return (0..<n).map { CGRect(x: x0 + CGFloat($0)*(cw+gap), y: footer + 8, width: cw, height: max(h, 10)) }
  }
  func attributed(_ k: Int, now: CFTimeInterval) -> NSAttributedString {
    let out = NSMutableAttributedString()
    let ps = NSMutableParagraphStyle(); ps.lineSpacing = 4; ps.paragraphSpacing = 11; ps.hyphenationFactor = 0.6
    var lastPara = -1
    let ink = NSColor.textColor, fresh = NSColor.systemOrange
    for (i, s) in sents.enumerated() where rankOf[i] < k {
      if lastPara >= 0 { out.append(NSAttributedString(string: s.para == lastPara ? " " : "\n", attributes: [.font: font, .paragraphStyle: ps])) }
      lastPara = s.para
      var color = ink
      if let b = born[i] { let t = min(1, (now - b) / 0.7); color = fresh.blended(withFraction: t*t, of: ink)!.withAlphaComponent(0.25 + 0.75*min(1, t*3)) }
      out.append(NSAttributedString(string: s.text, attributes: [.font: font, .paragraphStyle: ps, .foregroundColor: color]))
    }
    return out
  }
  func fits(_ k: Int, _ size: CGSize) -> Bool {
    let a = attributed(k, now: 0); let fs = CTFramesetterCreateWithAttributedString(a)
    var start = 0
    for c in columns(size) {
      let f = CTFramesetterCreateFrame(fs, CFRange(location: start, length: 0), CGPath(rect: c, transform: nil), nil)
      start += CTFrameGetVisibleStringRange(f).length
    }
    return start >= a.length
  }
  func refit(animated: Bool = true) {
    guard !sents.isEmpty else { return }
    var lo = 1, hi = sents.count
    while lo < hi { let mid = (lo + hi + 1) / 2; if fits(mid, bounds.size) { lo = mid } else { hi = mid - 1 } }
    if lo != k {
      let now = CACurrentMediaTime()
      if animated && lo > k { for i in 0..<sents.count where rankOf[i] >= k && rankOf[i] < lo { born[i] = now } }
      k = lo
      if timer == nil { timer = Timer.scheduledTimer(withTimeInterval: 1/60.0, repeats: true) { [weak self] _ in self?.tick() }; RunLoop.main.add(timer!, forMode: .eventTracking) }
    }
    needsDisplay = true
  }
  func tick() {
    let now = CACurrentMediaTime(); born = born.filter { now - $0.value < 0.7 }
    needsDisplay = true
    if born.isEmpty { timer?.invalidate(); timer = nil }
  }
  override func setFrameSize(_ s: NSSize) { super.setFrameSize(s); refit() }
  override func draw(_ dirty: NSRect) {
    NSColor.textBackgroundColor.setFill(); bounds.fill()
    guard let ctx = NSGraphicsContext.current?.cgContext, !sents.isEmpty else { return }
    let a = attributed(k, now: CACurrentMediaTime()); let fs = CTFramesetterCreateWithAttributedString(a)
    var start = 0
    for c in columns(bounds.size) {
      let f = CTFramesetterCreateFrame(fs, CFRange(location: start, length: 0), CGPath(rect: c, transform: nil), nil)
      CTFrameDraw(f, ctx); start += CTFrameGetVisibleStringRange(f).length
    }
    let pct = Int((Double(k) / Double(sents.count) * 100).rounded())
    let label = k == sents.count ? "everything" : "\(k) of \(sents.count) sentences · \(pct)%"
    (label as NSString).draw(at: CGPoint(x: margin, y: 12), withAttributes: [.font: NSFont.monospacedDigitSystemFont(ofSize: 11, weight: .medium), .foregroundColor: NSColor.tertiaryLabelColor])
  }
}

let args = CommandLine.arguments
let path = (Bundle.main.path(forResource: "sample", ofType: "txt") ?? "sample.txt")
let text = (try? String(contentsOfFile: path, encoding: .utf8)) ?? "No text."
let app = NSApplication.shared
app.setActivationPolicy(.regular)
var W: CGFloat = 720, H: CGFloat = 560
if let i = args.firstIndex(of: "--size"), i+1 < args.count { let p = args[i+1].split(separator: "x").compactMap { Double($0) }; if p.count == 2 { W = p[0]; H = p[1] } }
let win = NSWindow(contentRect: NSRect(x: 200, y: 200, width: W, height: H), styleMask: [.titled, .closable, .resizable, .miniaturizable, .fullSizeContentView], backing: .buffered, defer: false)
win.titlebarAppearsTransparent = true; win.title = "Fold"; win.titleVisibility = .hidden
win.minSize = NSSize(width: 260, height: 150)
let v = FoldView(frame: win.contentLayoutRect)
win.contentView = v
v.load(text)
win.makeKeyAndOrderFront(nil)
if args.contains("--demo") {
  let t0 = CACurrentMediaTime()
  Timer.scheduledTimer(withTimeInterval: 1/60.0, repeats: true) { _ in
    let t = CACurrentMediaTime() - t0; let u = CGFloat(0.5 - 0.5*cos(t * 0.5))
    win.setFrame(NSRect(x: 200, y: 200, width: 300 + u*1000, height: 180 + u*640), display: true)
  }
}
app.run()
