import AppKit
import FoldCore

protocol FoldViewDelegate: AnyObject {
  func foldView(_ view: FoldView, unfold run: HiddenRun)
  func foldView(_ view: FoldView, canAcceptDrop pasteboard: NSPasteboard) -> Bool
  func foldView(_ view: FoldView, acceptDrop pasteboard: NSPasteboard) -> Bool
}

final class FoldView: NSView {
  static let fadeDuration: CFTimeInterval = 0.7

  struct LayoutKey: Equatable {
    var documentID: Int
    var rankingRevision: Int
    var pinned: Set<Int>
    var size: CGSize
    var style: FoldLayoutStyle
  }

  let model: ReaderModel
  weak var delegate: FoldViewDelegate?

  var clock: () -> CFTimeInterval = CACurrentMediaTime
  var usesInjectedClock = false
  private(set) var lastLayoutMs: Double = 0
  private(set) var layout: FoldLayoutResult?

  private let engine = FoldLayoutEngine()
  private var engineDocumentID = -1
  private var layoutKey: LayoutKey?
  private var previousVisible = Set<Int>()
  private(set) var fresh: [Int: CFTimeInterval] = [:]
  private var fadeLink: CADisplayLink?

  var hoverMark: Int? { didSet { if hoverMark != oldValue { needsDisplay = true } } }
  var focusedMark: Int? { didSet { if focusedMark != oldValue { needsDisplay = true } } }
  var isDropTargeted = false { didSet { if isDropTargeted != oldValue { needsDisplay = true } } }
  private(set) var flashText: String?
  private var flashTimer: Timer?
  private var lastHaptic: CFTimeInterval = 0
  private var announceItem: DispatchWorkItem?

  override var isFlipped: Bool { true }
  override var isOpaque: Bool { true }
  override var acceptsFirstResponder: Bool { true }
  override func acceptsFirstMouse(for event: NSEvent?) -> Bool { true }

  init(model: ReaderModel, frame: NSRect) {
    self.model = model
    super.init(frame: frame)
    wantsLayer = true
    layerContentsRedrawPolicy = .duringViewResize
    registerForDraggedTypes([.fileURL, .URL, .string])
  }

  @available(*, unavailable)
  required init?(coder: NSCoder) { fatalError("init(coder:) is not used") }

  deinit {
    fadeLink?.invalidate()
    flashTimer?.invalidate()
  }

  override func setFrameSize(_ newSize: NSSize) {
    super.setFrameSize(newSize)
    needsDisplay = true
  }

  override func viewDidChangeBackingProperties() {
    super.viewDidChangeBackingProperties()
    needsDisplay = true
  }

  override func viewDidChangeEffectiveAppearance() {
    super.viewDidChangeEffectiveAppearance()
    needsDisplay = true
  }

  override func viewDidMoveToWindow() {
    super.viewDidMoveToWindow()
    if window == nil { stopFading() } else { startFadingIfNeeded() }
  }

  func contentChanged() {
    focusedMark = nil
    hoverMark = nil
    needsDisplay = true
    window?.invalidateCursorRects(for: self)
  }

  func flash(_ text: String) {
    flashText = text
    flashTimer?.invalidate()
    flashTimer = Timer.scheduledTimer(withTimeInterval: 1.2, repeats: false) { [weak self] _ in
      self?.flashText = nil
      self?.needsDisplay = true
    }
    needsDisplay = true
  }

  var maxColumns: Int { (window?.styleMask.contains(.fullScreen) ?? false) ? 3 : 64 }

  func currentLayout() -> FoldLayoutResult? {
    guard let document = model.document, let fold = model.fold else {
      layout = nil
      layoutKey = nil
      return nil
    }
    var style = Preferences.shared.layoutStyle
    style.maxColumns = maxColumns
    let key = LayoutKey(documentID: model.documentID, rankingRevision: model.rankingRevision, pinned: fold.pinned, size: bounds.size, style: style)
    if key == layoutKey, let layout { return layout }
    if engineDocumentID != model.documentID {
      engine.setDocument(document.sentences)
      engineDocumentID = model.documentID
    }
    let sameDocument = layoutKey?.documentID == key.documentID && layoutKey?.rankingRevision == key.rankingRevision
    let previousK = layout?.k
    let start = DispatchTime.now().uptimeNanoseconds
    let result = engine.layout(fold: fold, size: bounds.size, style: style, hint: sameDocument ? previousK : nil)
    lastLayoutMs = Double(DispatchTime.now().uptimeNanoseconds - start) / 1_000_000
    let sizeChanged = layoutKey?.size != key.size
    layoutKey = key
    layout = result
    trackVisibility(result, isContinuation: sameDocument)
    if sameDocument, let previousK, previousK != result.k, sizeChanged {
      kDidChange(to: result.k, total: fold.count)
    }
    if let focus = focusedMark, focus >= result.marks.count { focusedMark = nil }
    if let hover = hoverMark, hover >= result.marks.count { hoverMark = nil }
    window?.invalidateCursorRects(for: self)
    return result
  }

  private func trackVisibility(_ result: FoldLayoutResult, isContinuation: Bool) {
    let now = Set(result.visible)
    defer { previousVisible = now }
    guard isContinuation else {
      fresh.removeAll()
      return
    }
    fresh = fresh.filter { now.contains($0.key) }
    guard !NSWorkspace.shared.accessibilityDisplayShouldReduceMotion else { return }
    let stamp = clock()
    for index in now.subtracting(previousVisible) { fresh[index] = stamp }
    startFadingIfNeeded()
  }

  func markFresh(_ indices: [Int], at stamp: CFTimeInterval) {
    for index in indices { fresh[index] = stamp }
  }

  private func kDidChange(to k: Int, total: Int) {
    if inLiveResize, Preferences.shared.haptics {
      let now = CACurrentMediaTime()
      if now - lastHaptic >= 0.04 {
        lastHaptic = now
        NSHapticFeedbackManager.defaultPerformer.perform(.alignment, performanceTime: .now)
      }
    }
    announceItem?.cancel()
    let item = DispatchWorkItem { [weak self] in
      guard let self else { return }
      NSAccessibility.post(element: self, notification: .announcementRequested, userInfo: [
        .announcement: "\(k) of \(total) sentences",
        .priority: NSAccessibilityPriorityLevel.low.rawValue
      ])
    }
    announceItem = item
    DispatchQueue.main.asyncAfter(deadline: .now() + 0.6, execute: item)
  }

  private func startFadingIfNeeded() {
    guard !fresh.isEmpty, !usesInjectedClock, fadeLink == nil, window != nil else { return }
    let link = displayLink(target: self, selector: #selector(fadeTick(_:)))
    link.add(to: .main, forMode: .common)
    fadeLink = link
  }

  private func stopFading() {
    fadeLink?.invalidate()
    fadeLink = nil
  }

  @objc private func fadeTick(_ link: CADisplayLink) {
    let now = clock()
    fresh = fresh.filter { now - $0.value < FoldView.fadeDuration }
    needsDisplay = true
    if fresh.isEmpty { stopFading() }
  }

  private func inkColor(for index: Int, palette: Palette, now: CFTimeInterval) -> NSColor {
    guard let stamp = fresh[index] else { return palette.ink }
    let t = (now - stamp) / FoldView.fadeDuration
    guard t < 1 else { return palette.ink }
    let eased = 1 - pow(1 - max(0, t), 3)
    return Palette.blend(palette.vermilion, palette.ink, CGFloat(eased))
  }

  override func draw(_ dirtyRect: NSRect) {
    guard let context = NSGraphicsContext.current?.cgContext else { return }
    let palette = Palette(appearance: effectiveAppearance)
    palette.paper.setFill()
    bounds.fill()
    switch model.state {
    case .empty:
      drawMessage("Drop a text here.", "or paste, or press \u{2318}O", color: isDropTargeted ? palette.vermilion : palette.ink, palette: palette)
    case .fetching(let host):
      drawMessage("Fetching\u{2026}", host, color: palette.ink, palette: palette)
    case .failed(let message, let suggestion):
      drawMessage(message, suggestion, color: palette.ink, palette: palette)
    case .reading:
      guard let layout = currentLayout() else { return }
      drawText(layout, in: context, palette: palette)
      drawFooter(layout, palette: palette)
    }
    if isDropTargeted, model.document != nil {
      palette.vermilion.setStroke()
      let path = NSBezierPath(roundedRect: bounds.insetBy(dx: 10, dy: 10), xRadius: 8, yRadius: 8)
      path.lineWidth = 1.5
      path.stroke()
    }
  }

  private func drawText(_ layout: FoldLayoutResult, in context: CGContext, palette: Palette) {
    let now = clock()
    context.saveGState()
    context.clip(to: layout.textArea.insetBy(dx: -3, dy: -3))
    context.textMatrix = CGAffineTransform(scaleX: 1, y: -1)
    for line in layout.lines {
      context.textPosition = line.origin
      for run in CTLineGetGlyphRuns(line.line) as! [CTRun] {
        let attributes = CTRunGetAttributes(run) as NSDictionary
        guard let index = attributes[NSAttributedString.Key.foldSentence.rawValue] as? Int else { continue }
        context.setFillColor(inkColor(for: index, palette: palette, now: now).cgColor)
        CTRunDraw(run, context, CFRange(location: 0, length: 0))
      }
    }
    context.restoreGState()

    let radius = max(1.7, layout.fontSize * 0.105)
    palette.vermilion.setFill()
    for (i, mark) in layout.marks.enumerated() {
      let r = i == hoverMark ? radius * 1.55 : radius
      NSBezierPath(ovalIn: NSRect(x: mark.center.x - r, y: mark.center.y - r, width: 2 * r, height: 2 * r)).fill()
    }
    if let focus = focusedMark, focus < layout.marks.count, window?.firstResponder === self {
      let ring = markHitRect(layout.marks[focus]).insetBy(dx: -1, dy: -1)
      palette.vermilion.setStroke()
      let path = NSBezierPath(roundedRect: ring, xRadius: 4, yRadius: 4)
      path.lineWidth = 1.5
      path.stroke()
    }
  }

  func markHitRect(_ mark: FoldLayoutMark) -> NSRect {
    NSRect(x: mark.center.x - 8, y: mark.center.y - 9, width: 16, height: 18)
  }

  private var messageArea: NSRect {
    let m = FoldLayoutMetrics.self
    return NSRect(x: m.margin, y: m.top, width: bounds.width - 2 * m.margin, height: bounds.height - m.top - m.footer)
  }

  private func drawMessage(_ display: String, _ chromeLine: String?, color: NSColor, palette: Palette) {
    let area = messageArea
    guard area.width >= 40, area.height >= 20 else { return }
    let center = NSMutableParagraphStyle()
    center.alignment = .center
    center.lineBreakMode = .byWordWrapping
    let chromeText = chromeLine.map {
      NSAttributedString(string: $0, attributes: Chrome.attributes(color: palette.chrome).merging([.paragraphStyle: center]) { $1 })
    }
    let options: NSString.DrawingOptions = [.usesLineFragmentOrigin, .usesFontLeading]
    let chromeHeight = chromeText.map { ceil($0.boundingRect(with: NSSize(width: area.width, height: .greatestFiniteMagnitude), options: options).height) } ?? 0
    let gap: CGFloat = chromeText == nil ? 0 : 14
    var size = min(FoldLayoutMetrics.maxDisplaySize - 12, max(18, area.width / 9))
    var title = NSAttributedString()
    var titleHeight: CGFloat = 0
    while true {
      title = NSAttributedString(string: display, attributes: [
        .font: Preferences.shared.layoutStyle.typeface.font(size: size, weight: .medium),
        .foregroundColor: color,
        .kern: FoldLayoutEngine.tracking(size),
        .paragraphStyle: center
      ])
      titleHeight = ceil(title.boundingRect(with: NSSize(width: area.width, height: .greatestFiniteMagnitude), options: options).height)
      if titleHeight + gap + chromeHeight <= area.height || size <= 14 { break }
      size -= 2
    }
    let total = min(area.height, titleHeight + gap + chromeHeight)
    let top = area.minY + max(0, (area.height - total) / 2) - (chromeText == nil ? 0 : 6)
    title.draw(with: NSRect(x: area.minX, y: top, width: area.width, height: titleHeight), options: options)
    chromeText?.draw(with: NSRect(x: area.minX, y: top + titleHeight + gap, width: area.width, height: chromeHeight), options: options)
  }

  func footerText(for layout: FoldLayoutResult) -> String {
    if let flashText { return flashText }
    if let hover = hoverMark, hover < layout.marks.count {
      let count = layout.marks[hover].run.count
      return "\(count) \(count == 1 ? "sentence" : "sentences") folded here \u{00B7} click to unfold"
    }
    let n = model.document?.sentences.count ?? 0
    var text: String
    if layout.k >= n {
      text = "everything \u{00B7} \(n) \(n == 1 ? "sentence" : "sentences")"
    } else {
      let percent = max(1, Int((Double(layout.k) / Double(max(1, n)) * 100).rounded()))
      text = "\(layout.k) of \(n) \u{00B7} \(percent)%"
    }
    if !model.rankingReady { text += " \u{00B7} reading\u{2026}" }
    return text
  }

  private func drawFooter(_ layout: FoldLayoutResult, palette: Palette) {
    let text = footerText(for: layout)
    let attributes = Chrome.attributes(color: hoverMark != nil ? palette.vermilion : palette.chrome)
    let label = NSAttributedString(string: text, attributes: attributes)
    let labelWidth = ceil(label.size().width)
    let margin = FoldLayoutMetrics.margin
    guard bounds.width > margin * 2 + 20 else { return }
    let maxLabel = bounds.width - 2 * margin
    withClip(NSRect(x: margin, y: bounds.height - FoldLayoutMetrics.footer, width: maxLabel, height: FoldLayoutMetrics.footer)) {
      label.draw(at: NSPoint(x: margin, y: bounds.height - 27))
    }
    drawGauge(layout, palette: palette, leftEdge: margin + labelWidth + 24)
  }

  private func withClip(_ clip: NSRect, _ body: () -> Void) {
    NSGraphicsContext.saveGraphicsState()
    clip.clip()
    body()
    NSGraphicsContext.restoreGraphicsState()
  }

  private func drawGauge(_ layout: FoldLayoutResult, palette: Palette, leftEdge: CGFloat) {
    let n = model.document?.sentences.count ?? 0
    guard n > 0 else { return }
    let right = bounds.width - FoldLayoutMetrics.margin
    let available = min(bounds.width * 0.45, right - leftEdge)
    guard available >= 12 else { return }
    let gap: CGFloat = 1.5
    let buckets = min(n, max(1, Int((available + gap) / (1.5 + gap))))
    let tickWidth = min(3, max(1.5, (available + gap) / CGFloat(buckets) - gap))
    let total = CGFloat(buckets) * (tickWidth + gap) - gap
    let visible = Set(layout.visible)
    let baseline = bounds.height - 17
    var x = right - total
    for bucket in 0..<buckets {
      let lower = bucket * n / buckets
      let upper = max(lower + 1, (bucket + 1) * n / buckets)
      var shown = false
      var isFresh = false
      for index in lower..<min(upper, n) {
        if visible.contains(index) { shown = true }
        if fresh[index] != nil { isFresh = true }
      }
      let height: CGFloat = shown ? 10 : 4
      (isFresh ? palette.vermilion : (shown ? palette.ink : palette.chrome)).setFill()
      NSRect(x: x, y: baseline - height, width: tickWidth, height: height).fill()
      x += tickWidth + gap
    }
  }

  func pngData(scale: CGFloat) -> Data? {
    let width = Int((bounds.width * scale).rounded())
    let height = Int((bounds.height * scale).rounded())
    guard width > 0, height > 0,
          let rep = NSBitmapImageRep(bitmapDataPlanes: nil, pixelsWide: width, pixelsHigh: height, bitsPerSample: 8, samplesPerPixel: 4,
                                     hasAlpha: true, isPlanar: false, colorSpaceName: .deviceRGB, bytesPerRow: 0, bitsPerPixel: 0)
    else { return nil }
    rep.size = bounds.size
    cacheDisplay(in: bounds, to: rep)
    return rep.representation(using: .png, properties: [:])
  }
}
