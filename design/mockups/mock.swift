import AppKit
import NaturalLanguage

struct Sent { let text: String; let para: Int }
let raw = try! String(contentsOfFile: "../../scratch/proto-fold/sample.txt", encoding: .utf8)
var sents: [Sent] = []
for (pi, p) in raw.components(separatedBy: "\n\n").map({ $0.trimmingCharacters(in: .whitespacesAndNewlines) }).filter({ !$0.isEmpty }).enumerated() {
  let t = NLTokenizer(unit: .sentence); t.string = p
  t.enumerateTokens(in: p.startIndex..<p.endIndex) { r, _ in
    sents.append(Sent(text: p[r].trimmingCharacters(in: .whitespacesAndNewlines), para: pi)); return true }
}
let top12: Set<Int> = [0,5,6,7,8,13,14,18,32,33,34,48]
let top3: Set<Int> = [0,6,14]
func hex(_ h: UInt32, _ a: CGFloat = 1) -> NSColor { NSColor(srgbRed: CGFloat((h>>16)&255)/255, green: CGFloat((h>>8)&255)/255, blue: CGFloat(h&255)/255, alpha: a) }

struct Theme {
  var name: String
  var bg: NSColor, ink: NSColor, dim: NSColor, accent: NSColor
  var body: (CGFloat) -> NSFont
  var display: (CGFloat) -> NSFont
  var chrome: NSFont
  var justified = false, rules = false, spine = false, masthead = false, marks = false
  var darkChrome = false, gauge = false
}
func serif(_ s: CGFloat, _ w: NSFont.Weight = .regular) -> NSFont {
  let d = NSFont.systemFont(ofSize: s, weight: w).fontDescriptor.withDesign(.serif)!; return NSFont(descriptor: d, size: s)! }
func cond(_ s: CGFloat) -> NSFont { NSFont.systemFont(ofSize: s, weight: .heavy, width: .compressed) }

let galley = Theme(name: "A  Galley", bg: hex(0xF3EDE0), ink: hex(0x1E1A15), dim: hex(0x1E1A15, 0.42), accent: hex(0xD4432A),
  body: { serif($0) }, display: { serif($0, .medium) }, chrome: NSFont.monospacedSystemFont(ofSize: 10, weight: .medium), marks: true)
let instrument = Theme(name: "B  Instrument", bg: hex(0x0D0F11), ink: hex(0xD9DDE1), dim: hex(0xD9DDE1, 0.4), accent: hex(0x6BF2A8),
  body: { NSFont.systemFont(ofSize: $0 - 1.5) }, display: { NSFont.systemFont(ofSize: $0, weight: .semibold) },
  chrome: NSFont.monospacedSystemFont(ofSize: 10, weight: .regular), spine: true, darkChrome: true)
let broadsheet = Theme(name: "C  Broadsheet", bg: hex(0xFBFAF6), ink: hex(0x0A0A0A), dim: hex(0x0A0A0A, 0.5), accent: hex(0xE10600),
  body: { serif($0 - 1) }, display: { cond($0 * 1.35) }, chrome: NSFont.systemFont(ofSize: 10, weight: .bold, width: .condensed),
  justified: true, rules: true, masthead: true)

func attributed(_ idx: [Int], _ th: Theme, size: CGFloat, display: Bool, fresh: Set<Int> = []) -> NSAttributedString {
  let out = NSMutableAttributedString()
  let ps = NSMutableParagraphStyle(); ps.lineSpacing = display ? 2 : 4; ps.paragraphSpacing = size * 0.65
  if th.justified && !display { ps.alignment = .justified; ps.hyphenationFactor = 0.9 }
  let font = display ? th.display(size) : th.body(size)
  var prev: Int? = nil
  for i in idx {
    if let p = prev {
      if sents[p].para != sents[i].para { out.append(NSAttributedString(string: "\n")) }
      else { out.append(NSAttributedString(string: " ")) }
      if th.marks && i != p + 1 && sents[p].para == sents[i].para {
        out.append(NSAttributedString(string: "\u{2009}\u{00B7}\u{2009} ", attributes: [.font: font, .foregroundColor: th.accent, .paragraphStyle: ps])) }
    }
    out.append(NSAttributedString(string: sents[i].text, attributes: [.font: font, .foregroundColor: fresh.contains(i) ? th.accent : th.ink, .paragraphStyle: ps]))
    prev = i
  }
  out.addAttribute(.paragraphStyle, value: ps, range: NSRange(location: 0, length: out.length))
  return out
}

func drawWindow(_ ctx: CGContext, _ r: CGRect, _ th: Theme, idx: [Int], fresh: Set<Int> = []) {
  let path = CGPath(roundedRect: r, cornerWidth: 12, cornerHeight: 12, transform: nil)
  ctx.saveGState(); ctx.setShadow(offset: CGSize(width: 0, height: 18), blur: 44, color: NSColor.black.withAlphaComponent(0.38).cgColor)
  ctx.addPath(path); ctx.setFillColor(th.bg.cgColor); ctx.fillPath(); ctx.restoreGState()
  ctx.saveGState(); ctx.addPath(path); ctx.clip()
  for (k, c) in [0xFF5F57, 0xFEBC2E, 0x28C840].enumerated() {
    ctx.setFillColor(hex(UInt32(c)).cgColor); ctx.fillEllipse(in: CGRect(x: r.minX + 13 + CGFloat(k)*20, y: r.minY + 13, width: 12, height: 12)) }
  let n = idx.count
  let display = n <= 3
  var top: CGFloat = 40, left: CGFloat = 36, right: CGFloat = 36
  let bottom: CGFloat = 34
  if th.masthead {
    let m = NSAttributedString(string: "STRETCHTEXT, AT LAST", attributes: [.font: cond(r.width < 400 ? 13 : 20), .foregroundColor: th.ink, .kern: 0.6])
    m.draw(at: CGPoint(x: r.minX + 36, y: r.minY + 38))
    let y = r.minY + (r.width < 400 ? 60 : 68)
    ctx.setFillColor(th.ink.cgColor); ctx.fill(CGRect(x: r.minX + 36, y: y, width: r.width - 72, height: 2))
    ctx.fill(CGRect(x: r.minX + 36, y: y + 4, width: r.width - 72, height: 0.5))
    top = (r.width < 400 ? 74 : 86)
  }
  if th.spine {
    left = 58
    let h = (r.height - 80) / CGFloat(sents.count)
    for i in 0..<sents.count {
      let on = idx.contains(i)
      ctx.setFillColor((on ? (fresh.contains(i) ? th.accent : th.ink.withAlphaComponent(0.75)) : th.ink.withAlphaComponent(0.13)).cgColor)
      let w: CGFloat = min(16, 4 + CGFloat(sents[i].text.count) / 12)
      ctx.fill(CGRect(x: r.minX + 20, y: r.minY + 44 + CGFloat(i) * h, width: on ? w : w * 0.6, height: max(1.5, h - 2.5)))
    }
  }
  let area = CGRect(x: r.minX + left, y: r.minY + top, width: r.width - left - right, height: r.height - top - bottom)
  let ncol = max(1, Int((area.width + 30) / 360))
  let gap: CGFloat = 30
  var colW = (area.width - gap * CGFloat(ncol - 1)) / CGFloat(ncol)
  var x0 = area.minX
  if ncol == 1 && colW > 560 { x0 += (colW - 560) / 2; colW = 560 }
  func fit(_ size: CGFloat) -> Bool {
    let fs = CTFramesetterCreateWithAttributedString(attributed(idx, th, size: size, display: display, fresh: fresh))
    var loc = 0; let len = attributed(idx, th, size: size, display: display).length
    for _ in 0..<ncol {
      let f = CTFramesetterCreateFrame(fs, CFRange(location: loc, length: 0), CGPath(rect: CGRect(x: 0, y: 0, width: colW, height: area.height), transform: nil), nil)
      loc += CTFrameGetVisibleStringRange(f).length; if loc >= len { return true } }
    return false
  }
  var size: CGFloat = 17
  if display { size = 64; while size > 17 && !fit(size) { size -= 1 } }
  let s = attributed(idx, th, size: size, display: display, fresh: fresh)
  let fs = CTFramesetterCreateWithAttributedString(s)
  var loc = 0
  for c in 0..<ncol {
    let cr = CGRect(x: x0 + CGFloat(c) * (colW + gap), y: area.minY, width: colW, height: area.height)
    if th.rules && c > 0 { ctx.setFillColor(th.ink.withAlphaComponent(0.25).cgColor); ctx.fill(CGRect(x: cr.minX - gap/2, y: cr.minY, width: 0.5, height: cr.height)) }
    ctx.saveGState(); ctx.translateBy(x: 0, y: cr.maxY + cr.minY); ctx.scaleBy(x: 1, y: -1)
    let f = CTFramesetterCreateFrame(fs, CFRange(location: loc, length: 0), CGPath(rect: cr, transform: nil), nil)
    ctx.textMatrix = .identity; CTFrameDraw(f, ctx); loc += CTFrameGetVisibleStringRange(f).length; ctx.restoreGState()
    if loc >= s.length { break }
  }
  let pct = Int((Double(n) / Double(sents.count) * 100).rounded())
  let label: String
  if th.spine { label = n == sents.count ? "52/52  FULL" : String(format: "%02d/52  %d%%", n, pct) }
  else if th.masthead { label = n == sents.count ? "COMPLETE AND UNABRIDGED" : "\(n) OF 52 SENTENCES" }
  else { label = n == sents.count ? "everything" : "\(n) of 52  \u{00B7}  \(pct)%" }
  NSAttributedString(string: label, attributes: [.font: th.chrome, .foregroundColor: th.masthead && n < 52 ? th.accent : th.dim, .kern: 0.8])
    .draw(at: CGPoint(x: r.minX + left, y: r.maxY - 24))
  if th.gauge {
    let gw = min(CGFloat(sents.count) * 4, r.width * 0.45), step = gw / CGFloat(sents.count)
    for i in 0..<sents.count {
      let on = idx.contains(i)
      ctx.setFillColor((fresh.contains(i) ? th.accent : (on ? th.ink.withAlphaComponent(0.8) : th.ink.withAlphaComponent(0.22))).cgColor)
      let h: CGFloat = on ? 9 : 3
      ctx.fill(CGRect(x: r.maxX - right - gw + CGFloat(i) * step, y: r.maxY - 13 - h, width: 1.5, height: h))
    }
  }
  ctx.restoreGState()
  ctx.addPath(path); ctx.setStrokeColor(NSColor.black.withAlphaComponent(0.25).cgColor); ctx.setLineWidth(0.5); ctx.strokePath()
}

func render(_ th: Theme, _ file: String) {
  let W = 2260, H = 940
  let rep = NSBitmapImageRep(bitmapDataPlanes: nil, pixelsWide: W, pixelsHigh: H, bitsPerSample: 8, samplesPerPixel: 4, hasAlpha: true, isPlanar: false, colorSpaceName: .deviceRGB, bytesPerRow: 0, bitsPerPixel: 0)!
  let g = NSGraphicsContext(bitmapImageRep: rep)!; NSGraphicsContext.current = g
  let ctx = g.cgContext; ctx.translateBy(x: 0, y: CGFloat(H)); ctx.scaleBy(x: 1, y: -1)
  NSGraphicsContext.current = NSGraphicsContext(cgContext: ctx, flipped: true)
  ctx.setFillColor(hex(0x8E9AA6).cgColor); ctx.fill(CGRect(x: 0, y: 0, width: W, height: H))
  NSAttributedString(string: th.name, attributes: [.font: NSFont.systemFont(ofSize: 15, weight: .semibold), .foregroundColor: NSColor.white]).draw(at: CGPoint(x: 40, y: 16))
  drawWindow(ctx, CGRect(x: 40, y: 60, width: 340, height: 210), th, idx: [0])
  drawWindow(ctx, CGRect(x: 40, y: 320, width: 340, height: 330), th, idx: top3.sorted())
  drawWindow(ctx, CGRect(x: 420, y: 60, width: 620, height: 560), th, idx: top12.sorted(), fresh: [13, 33])
  drawWindow(ctx, CGRect(x: 1080, y: 60, width: 1140, height: 830), th, idx: Array(0..<sents.count))
  try! rep.representation(using: .png, properties: [:])!.write(to: URL(fileURLWithPath: file))
}
var g2 = galley; g2.name = "A2  Galley refined, light"; g2.gauge = true
var g3 = g2; g3.name = "A2  Galley refined, dark"; g3.bg = hex(0x1A1714); g3.ink = hex(0xEDE6D6); g3.dim = hex(0xEDE6D6, 0.42); g3.accent = hex(0xF0603F)
render(g2, "A2-galley-light.png"); render(g3, "A2-galley-dark.png")
render(galley, "A-galley.png"); render(instrument, "B-instrument.png"); render(broadsheet, "C-broadsheet.png")
print(sents.count)
