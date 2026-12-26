import AppKit
import CoreText
import FoldCore

final class FoldView: NSView {
  private var document = Document(text: "")
  private var fold = Fold(count: 0, ranking: Ranking(order: []))
  private var k = 1
  private var born: [Int: CFTimeInterval] = [:]
  private var timer: Timer?
  private var generation = 0

  private let font = NSFont(name: "NewYork-Regular", size: 17)
    ?? NSFont(descriptor: NSFont.systemFont(ofSize: 17).fontDescriptor.withDesign(.serif)!, size: 17)!
  private let margin: CGFloat = 36
  private let gap: CGFloat = 32
  private let footer: CGFloat = 30

  func load(_ document: Document) {
    self.document = document
    fold = Fold(count: document.sentences.count, ranking: Ranker.leadRanking(document))
    born = [:]
    refit(animated: false)
    generation += 1
    let current = generation
    let language = document.language ?? .english
    DispatchQueue.global(qos: .userInitiated).async { [weak self] in
      let ranking = Ranker.rank(document, embedder: NLSentenceEmbedder(language: language))
      DispatchQueue.main.async {
        guard let self, self.generation == current else { return }
        self.fold = Fold(count: document.sentences.count, ranking: ranking)
        self.refit(animated: false)
      }
    }
  }

  private func columns(_ size: CGSize) -> [CGRect] {
    let w = size.width - 2 * margin
    let h = size.height - margin - footer - 8
    let n = max(1, Int((w + gap) / (360 + gap)))
    var cw = (w - CGFloat(n - 1) * gap) / CGFloat(n)
    var x0 = margin
    if n == 1 && cw > 560 {
      x0 += (cw - 560) / 2
      cw = 560
    }
    return (0..<n).map { CGRect(x: x0 + CGFloat($0) * (cw + gap), y: footer + 8, width: cw, height: max(h, 10)) }
  }

  private func attributed(_ k: Int, now: CFTimeInterval) -> NSAttributedString {
    let out = NSMutableAttributedString()
    let style = NSMutableParagraphStyle()
    style.lineSpacing = 4
    style.paragraphSpacing = 11
    style.hyphenationFactor = 0.6
    let bold = NSFontManager.shared.convert(font, toHaveTrait: .boldFontMask)
    var lastParagraph = -1
    let ink = NSColor.textColor
    let fresh = NSColor.systemOrange
    for index in fold.visible(k) {
      let sentence = document.sentences[index]
      if lastParagraph >= 0 {
        out.append(NSAttributedString(string: sentence.paragraph == lastParagraph ? " " : "\n", attributes: [.font: font, .paragraphStyle: style]))
      }
      lastParagraph = sentence.paragraph
      var color = ink
      if let b = born[index] {
        let t = min(1, (now - b) / 0.7)
        color = (fresh.blended(withFraction: t * t, of: ink) ?? ink).withAlphaComponent(0.25 + 0.75 * min(1, t * 3))
      }
      out.append(NSAttributedString(string: sentence.text, attributes: [.font: sentence.isHeading ? bold : font, .paragraphStyle: style, .foregroundColor: color]))
    }
    return out
  }

  private func fits(_ k: Int, _ size: CGSize) -> Bool {
    let text = attributed(k, now: 0)
    let framesetter = CTFramesetterCreateWithAttributedString(text)
    var start = 0
    for column in columns(size) {
      let frame = CTFramesetterCreateFrame(framesetter, CFRange(location: start, length: 0), CGPath(rect: column, transform: nil), nil)
      start += CTFrameGetVisibleStringRange(frame).length
    }
    return start >= text.length
  }

  private func refit(animated: Bool = true) {
    let count = document.sentences.count
    guard count > 0 else { return }
    var lo = 1
    var hi = count
    while lo < hi {
      let mid = (lo + hi + 1) / 2
      if fits(mid, bounds.size) { lo = mid } else { hi = mid - 1 }
    }
    if lo != k {
      if animated && lo > k {
        let now = CACurrentMediaTime()
        let before = Set(fold.visible(k))
        for index in fold.visible(lo) where !before.contains(index) { born[index] = now }
      }
      k = lo
      if timer == nil && !born.isEmpty {
        let t = Timer(timeInterval: 1 / 60.0, repeats: true) { [weak self] _ in self?.tick() }
        RunLoop.main.add(t, forMode: .common)
        timer = t
      }
    }
    needsDisplay = true
  }

  private func tick() {
    let now = CACurrentMediaTime()
    born = born.filter { now - $0.value < 0.7 }
    needsDisplay = true
    if born.isEmpty {
      timer?.invalidate()
      timer = nil
    }
  }

  override func setFrameSize(_ newSize: NSSize) {
    super.setFrameSize(newSize)
    refit()
  }

  override func draw(_ dirtyRect: NSRect) {
    NSColor.textBackgroundColor.setFill()
    bounds.fill()
    guard let context = NSGraphicsContext.current?.cgContext, !document.sentences.isEmpty else { return }
    let text = attributed(k, now: CACurrentMediaTime())
    let framesetter = CTFramesetterCreateWithAttributedString(text)
    var start = 0
    for column in columns(bounds.size) {
      let frame = CTFramesetterCreateFrame(framesetter, CFRange(location: start, length: 0), CGPath(rect: column, transform: nil), nil)
      CTFrameDraw(frame, context)
      start += CTFrameGetVisibleStringRange(frame).length
    }
    let total = document.sentences.count
    let shown = fold.visible(k).count
    let percent = Int((Double(shown) / Double(total) * 100).rounded())
    let label = shown == total ? "everything" : "\(shown) of \(total) sentences · \(percent)%"
    (label as NSString).draw(at: CGPoint(x: margin, y: 12), withAttributes: [
      .font: NSFont.monospacedDigitSystemFont(ofSize: 11, weight: .medium),
      .foregroundColor: NSColor.tertiaryLabelColor
    ])
  }
}
