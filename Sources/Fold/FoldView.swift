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
    var mode: ReadingMode
  }

  private struct PaginationKey: Equatable {
    var documentID: Int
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
  /// When each sentence last left the page. One that returns within `returnGrace` is not news.
  private var departed: [Int: CFTimeInterval] = [:]
  static let returnGrace: CFTimeInterval = 0.6
  private(set) var fresh: [Int: CFTimeInterval] = [:]
  private var fadeLink: CADisplayLink?
  private(set) var mode: ReadingMode = .folded
  private(set) var pageInfo: PageInfo?
  private var pagination: Pagination?
  private var paginationKey: PaginationKey?
  private var transition: PageTransition?
  var isCrossfading: Bool { transition != nil }
  var swipe = SwipeAccumulator()
  /// Moves the window by its background; tests replace it.
  lazy var dragWindow: (NSEvent) -> Void = { [weak self] event in self?.window?.performDrag(with: event) }
  var performHaptic: (NSHapticFeedbackManager.FeedbackPattern) -> Void = {
    NSHapticFeedbackManager.defaultPerformer.perform($0, performanceTime: .now)
  }

  var hoverMark: Int? { didSet { if hoverMark != oldValue { needsDisplay = true } } }
  var focusedMark: Int? { didSet { if focusedMark != oldValue { needsDisplay = true } } }
  var selection: TextSelection? { didSet { if selection != oldValue { needsDisplay = true } } }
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
    let center = NotificationCenter.default
    for name in [NSWindow.didBecomeKeyNotification, NSWindow.didResignKeyNotification] {
      center.removeObserver(self, name: name, object: nil)
      if let window { center.addObserver(self, selector: #selector(keyStateChanged(_:)), name: name, object: window) }
    }
  }

  @objc private func keyStateChanged(_ note: Notification) {
    if selection != nil { needsDisplay = true }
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
      pageInfo = nil
      return nil
    }
    if case .paged(let id, _) = mode, id != model.documentID { mode = .folded }
    var style = Preferences.shared.layoutStyle
    style.maxColumns = maxColumns
    let paged = mode.isPaged
    let key = LayoutKey(documentID: model.documentID, rankingRevision: paged ? 0 : model.rankingRevision,
                        pinned: paged ? [] : fold.pinned, size: bounds.size, style: style, mode: mode)
    if key == layoutKey, let layout { return layout }
    if engineDocumentID != model.documentID {
      engine.setDocument(document.sentences)
      engineDocumentID = model.documentID
    }
    let continuesDocument = layoutKey?.documentID == key.documentID
    let wasPaged = layoutKey?.mode.isPaged ?? false
    let start = DispatchTime.now().uptimeNanoseconds
    if case .paged(_, let anchor) = mode {
      guard let result = pagedLayout(anchor: anchor, style: style) else {
        leavePaging()
        return currentLayout()
      }
      lastLayoutMs = Double(DispatchTime.now().uptimeNanoseconds - start) / 1_000_000
      layoutKey = key
      layout = result
      selection = nil
      trackVisibility(result, isContinuation: false)
      if let focus = focusedMark, focus >= result.marks.count { focusedMark = nil }
      if let hover = hoverMark, hover >= result.marks.count { hoverMark = nil }
      window?.invalidateCursorRects(for: self)
      return result
    }
    pageInfo = nil
    let sameDocument = continuesDocument && !wasPaged && layoutKey?.rankingRevision == key.rankingRevision
    let previousK = layout?.k
    let result = engine.layout(fold: fold, size: bounds.size, style: style, hint: sameDocument ? previousK : nil)
    lastLayoutMs = Double(DispatchTime.now().uptimeNanoseconds - start) / 1_000_000
    let sizeChanged = layoutKey?.size != key.size
    layoutKey = key
    layout = result
    selection = nil
    trackVisibility(result, isContinuation: continuesDocument && !wasPaged)
    if sameDocument, let previousK, previousK != result.k, sizeChanged {
      kDidChange(to: result.k, total: fold.count)
    }
    if let focus = focusedMark, focus >= result.marks.count { focusedMark = nil }
    if let hover = hoverMark, hover >= result.marks.count { hoverMark = nil }
    window?.invalidateCursorRects(for: self)
    return result
  }

  /// The page holding `anchor`, or nil when the whole text fits on one page and paging has no purpose.
  private func pagedLayout(anchor: Int, style: FoldLayoutStyle) -> FoldLayoutResult? {
    let key = PaginationKey(documentID: model.documentID, size: bounds.size, style: style)
    if key != paginationKey || pagination == nil {
      pagination = engine.paginate(size: bounds.size, style: style)
      paginationKey = key
    }
    guard let pagination, pagination.pageCount > 1 else { return nil }
    let page = pagination.page(containing: anchor)
    pageInfo = PageInfo(index: page, count: pagination.pageCount)
    return engine.page(pagination.range(ofPage: page), size: bounds.size, style: style)
  }

  /// The page state once the layout is up to date; nil unless the text is being read a page at a time.
  var pageState: PageInfo? {
    _ = currentLayout()
    return mode.isPaged ? pageInfo : nil
  }

  func enterPaging() {
    guard model.document != nil, !mode.isPaged else { return }
    let anchor = layout?.visible.first ?? 0
    mode = .paged(documentID: model.documentID, firstSentence: anchor)
    transition = nil
    needsDisplay = true
  }

  func leavePaging() {
    guard mode.isPaged else { return }
    mode = .folded
    pageInfo = nil
    transition = nil
    needsDisplay = true
  }

  /// Shows page `number` (1-based, clamped) at once, as the headless snapshot needs.
  func showPage(number: Int) {
    enterPaging()
    guard let info = pageState, let pagination else { return }
    let page = min(max(1, number), info.count) - 1
    mode = .paged(documentID: model.documentID, firstSentence: pagination.range(ofPage: page).lowerBound)
    needsDisplay = true
  }

  @discardableResult
  func turnPage(_ turn: PageTurn) -> Bool {
    guard let info = pageState, let pagination, case .paged(let id, _) = mode, let outgoing = layout else { return false }
    let target = turn.target(from: info.index, pages: info.count)
    guard target != info.index else {
      if Preferences.shared.haptics { performHaptic(.generic) }
      return false
    }
    let now = clock()
    if let running = self.transition, !running.isFinished(at: now) {
      transition = PageTransition(outgoing: nil, start: now - PageTransition.duration / 2)
    } else if Motion.isReduced {
      transition = nil
    } else {
      transition = PageTransition(outgoing: outgoing, start: now)
    }
    mode = .paged(documentID: id, firstSentence: pagination.range(ofPage: target).lowerBound)
    focusedMark = nil
    needsDisplay = true
    startFadingIfNeeded()
    announce("page \(target + 1) of \(info.count)")
    return true
  }

  private func trackVisibility(_ result: FoldLayoutResult, isContinuation: Bool) {
    let now = Set(result.visible)
    defer { previousVisible = now }
    guard isContinuation else {
      fresh.removeAll()
      departed.removeAll()
      return
    }
    fresh = fresh.filter { now.contains($0.key) }
    let stamp = clock()
    departed = departed.filter { stamp - $0.value < FoldView.returnGrace }
    for index in previousVisible.subtracting(now) { departed[index] = stamp }
    guard !Motion.isReduced else { return }
    for index in now.subtracting(previousVisible) where departed[index] == nil { fresh[index] = stamp }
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
        performHaptic(.alignment)
      }
    }
    announce("\(k) of \(total) sentences")
  }

  private func announce(_ text: String) {
    announceItem?.cancel()
    let item = DispatchWorkItem { [weak self] in
      guard let self else { return }
      NSAccessibility.post(element: self, notification: .announcementRequested, userInfo: [
        .announcement: text,
        .priority: NSAccessibilityPriorityLevel.low.rawValue
      ])
    }
    announceItem = item
    DispatchQueue.main.asyncAfter(deadline: .now() + 0.6, execute: item)
  }

  private func startFadingIfNeeded() {
    guard !fresh.isEmpty || transition != nil, !usesInjectedClock, fadeLink == nil, window != nil else { return }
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
    if let running = transition, running.isFinished(at: now) { transition = nil }
    needsDisplay = true
    if fresh.isEmpty, transition == nil { stopFading() }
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
      var shown = layout
      var alpha: CGFloat = 1
      if let running = transition {
        let frame = running.frame(at: clock())
        if frame.showsOutgoing, let outgoing = running.outgoing { shown = outgoing }
        alpha = frame.alpha
      }
      if transition == nil { drawSelection(layout) }
      drawText(shown, in: context, palette: palette, alpha: alpha)
      drawFooter(layout, palette: palette)
    }
    if isDropTargeted, model.document != nil {
      palette.vermilion.setStroke()
      let path = NSBezierPath(roundedRect: bounds.insetBy(dx: 10, dy: 10), xRadius: 8, yRadius: 8)
      path.lineWidth = 1.5
      path.stroke()
    }
  }

  /// The author's words under the selection, or nil when nothing is selected.
  var selectedText: String? {
    guard let selection, !selection.isEmpty, let layout else { return nil }
    let text = layout.selectedText(selection.range)
    return text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty ? nil : text
  }

  private func drawSelection(_ layout: FoldLayoutResult) {
    guard let selection, !selection.isEmpty else { return }
    let isKey = window?.isKeyWindow ?? false
    (isKey ? NSColor.selectedTextBackgroundColor : NSColor.unemphasizedSelectedTextBackgroundColor).setFill()
    for rect in layout.selectionRects(for: selection.range) { rect.fill() }
  }

  private func drawText(_ layout: FoldLayoutResult, in context: CGContext, palette: Palette, alpha: CGFloat) {
    let now = clock()
    context.saveGState()
    context.setAlpha(alpha)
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
    let measure = min(area.width, 460)
    let chromeHeight = chromeText.map { text -> CGFloat in
      ceil(text.boundingRect(with: NSSize(width: Self.balancedWidth(of: text, within: measure), height: .greatestFiniteMagnitude), options: options).height)
    } ?? 0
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
    if let chromeText {
      let width = Self.balancedWidth(of: chromeText, within: measure)
      chromeText.draw(with: NSRect(x: area.midX - width / 2, y: top + titleHeight + gap, width: width, height: chromeHeight), options: options)
    }
  }

  /// The narrowest width that keeps the line count, so a wrapped line does not leave an orphan.
  static func balancedWidth(of text: NSAttributedString, within limit: CGFloat) -> CGFloat {
    let options: NSString.DrawingOptions = [.usesLineFragmentOrigin, .usesFontLeading]
    func height(_ width: CGFloat) -> CGFloat {
      ceil(text.boundingRect(with: NSSize(width: width, height: .greatestFiniteMagnitude), options: options).height)
    }
    let target = height(limit)
    var low = limit / 2, high = limit
    guard height(low) > target else { return limit }
    while high - low > 4 {
      let mid = (low + high) / 2
      if height(mid) > target { low = mid } else { high = mid }
    }
    return ceil(high)
  }

  func footerText(for layout: FoldLayoutResult) -> String {
    if let flashText { return flashText }
    if let hover = hoverMark, hover < layout.marks.count { return FooterText.folded(layout.marks[hover].run.count) }
    if mode.isPaged, let info = pageInfo { return FooterText.paged(page: info.number, of: info.count) }
    return FooterText.summary(shown: layout.k, of: model.document?.sentences.count ?? 0,
                              readingProgress: model.rankingReady ? nil : model.rankingProgress,
                              cutShort: layout.truncated)
  }

  private func drawFooter(_ layout: FoldLayoutResult, palette: Palette) {
    let text = footerText(for: layout)
    let insets = layout.insets
    let attributes = Chrome.attributes(color: hoverMark != nil ? palette.vermilion : palette.chrome, scale: insets.chrome)
    let label = NSAttributedString(string: text, attributes: attributes)
    let labelWidth = ceil(label.size().width)
    let margin = insets.margin
    guard bounds.width > margin * 2 + 20 else { return }
    let maxLabel = bounds.width - 2 * margin
    withClip(NSRect(x: margin, y: bounds.height - insets.footer, width: maxLabel, height: insets.footer)) {
      label.draw(at: NSPoint(x: margin, y: bounds.height - 15 * insets.band - 12 * insets.chrome))
    }
    drawGauge(layout, palette: palette, leftEdge: margin + labelWidth + 24 * insets.chrome)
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
    let insets = layout.insets
    let right = bounds.width - insets.margin
    let available = min(bounds.width * 0.45, right - leftEdge)
    guard available >= 12 * insets.chrome else { return }
    let gap = 1.5 * insets.chrome
    let buckets = min(n, max(1, Int((available + gap) / (1.5 * insets.chrome + gap))))
    let tickWidth = min(3 * insets.chrome, max(1.5 * insets.chrome, (available + gap) / CGFloat(buckets) - gap))
    let total = CGFloat(buckets) * (tickWidth + gap) - gap
    let visible = Set(layout.visible)
    let baseline = bounds.height - (15 * insets.band + 2 * insets.chrome)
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
      let height: CGFloat = (shown ? 10 : 4) * insets.chrome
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
