import AppKit
import CoreText
import Foundation

public enum Typeface: String, CaseIterable, Sendable {
  case newYork
  case sanFrancisco
  case charter

  public var title: String {
    switch self {
    case .newYork: return "New York"
    case .sanFrancisco: return "San Francisco"
    case .charter: return "Charter"
    }
  }

  public var isAvailable: Bool {
    self != .charter || NSFont(name: "Charter-Roman", size: 12) != nil
  }

  public static var available: [Typeface] { allCases.filter(\.isAvailable) }

  public func font(size: CGFloat, weight: NSFont.Weight) -> NSFont {
    let font = designed(size: size, weight: weight)
    // Symbols the face lacks (⌘, arrows) come from the system face, whose line metrics match, so they do not push lines apart.
    let fallback = NSFont.systemFont(ofSize: size, weight: weight).fontDescriptor
    let descriptor = font.fontDescriptor.addingAttributes([.cascadeList: [fallback]])
    return NSFont(descriptor: descriptor, size: size) ?? font
  }

  private func designed(size: CGFloat, weight: NSFont.Weight) -> NSFont {
    switch self {
    case .sanFrancisco:
      return NSFont.systemFont(ofSize: size, weight: weight)
    case .charter:
      let name = weight >= .semibold ? "Charter-Bold" : "Charter-Roman"
      if let font = NSFont(name: name, size: size) { return font }
      return Typeface.newYork.designed(size: size, weight: weight)
    case .newYork:
      let base = NSFont.systemFont(ofSize: size, weight: weight)
      if let descriptor = base.fontDescriptor.withDesign(.serif), let serif = NSFont(descriptor: descriptor, size: size) {
        return serif
      }
      return base
    }
  }
}

public enum FoldLayoutMetrics {
  public static let margin: CGFloat = 36
  public static let top: CGFloat = 40
  public static let footer: CGFloat = 40
  public static let measure: CGFloat = 360
  public static let gutter: CGFloat = 30
  public static let maxSingleColumn: CGFloat = 560
  public static let maxDisplaySize: CGFloat = 64
  public static let minTextSize: CGFloat = 11
  public static let minWindow = CGSize(width: 260, height: 150)

  public static let maxInsetScale: CGFloat = 3
  public static let maxChromeScale: CGFloat = 1.4

  /// Margins, top inset, gutter and footer band at a display scale (font size over body size). They grow with
  /// the type up to `maxInsetScale`; the footer text grows more gently, up to `maxChromeScale`.
  public struct Insets: Equatable, Sendable {
    public let margin: CGFloat
    public let top: CGFloat
    public let footer: CGFloat
    public let gutter: CGFloat
    public let chrome: CGFloat
    public let band: CGFloat

    public init(scale: CGFloat) {
      let s = scale.isFinite ? max(1, scale) : 1
      let band = min(s, FoldLayoutMetrics.maxInsetScale)
      self.band = band
      margin = FoldLayoutMetrics.margin * band
      top = FoldLayoutMetrics.top * band
      footer = FoldLayoutMetrics.footer * band
      gutter = FoldLayoutMetrics.gutter * band
      chrome = min(FoldLayoutMetrics.maxChromeScale, 1 + (s - 1) * 0.3)
    }
  }

  public static func insets(scale: CGFloat) -> Insets { Insets(scale: scale) }

  public static func width(forColumns count: Int, scale: CGFloat = 1) -> CGFloat {
    let n = CGFloat(max(1, count))
    return 2 * margin + n * measure * scale + (n - 1) * gutter
  }
}

public struct FoldLayoutStyle: Equatable, Sendable {
  public var bodySize: CGFloat
  public var typeface: Typeface
  public var maxColumns: Int

  public init(bodySize: CGFloat = 17, typeface: Typeface = .newYork, maxColumns: Int = 64) {
    self.bodySize = bodySize
    self.typeface = typeface
    self.maxColumns = max(1, maxColumns)
  }
}

public extension NSAttributedString.Key {
  static let foldSentence = NSAttributedString.Key("lab.mia.fold.sentence")
  static let foldMark = NSAttributedString.Key("lab.mia.fold.mark")
}

public struct FoldLayoutLine {
  public let column: Int
  public let origin: CGPoint
  public let ascent: CGFloat
  public let descent: CGFloat
  public let width: CGFloat
  public let line: CTLine
  /// Added to the line's own string indices to reach `FoldLayoutResult.text`.
  public var stringOffset = 0

  public var rect: CGRect { CGRect(x: origin.x, y: origin.y - ascent, width: width, height: ascent + descent) }
}

public struct FoldLayoutMark {
  public let runIndex: Int
  public let run: HiddenRun
  public let rect: CGRect
  public let center: CGPoint
}

public struct FoldLayoutSentence {
  public let index: Int
  public let rect: CGRect
}

public struct FoldLayoutResult {
  public var k: Int
  public var visible: [Int]
  public var hiddenRuns: [HiddenRun]
  public var fontSize: CGFloat
  public var isDisplay: Bool
  public var truncated: Bool
  public var textArea: CGRect
  public var insets: FoldLayoutMetrics.Insets
  public var columnRects: [CGRect]
  public var lines: [FoldLayoutLine]
  public var marks: [FoldLayoutMark]
  public var sentences: [FoldLayoutSentence]
  /// The composed page text the lines index into, fold marks included.
  public var text = ""
  /// Where the fold marks sit in `text`; they are not the author's words.
  public var markRanges: [NSRange] = []

  public var columnCount: Int { Set(lines.map(\.column)).count }

  public static func empty(textArea: CGRect = .zero) -> FoldLayoutResult {
    FoldLayoutResult(k: 0, visible: [], hiddenRuns: [], fontSize: 0, isDisplay: false, truncated: false, textArea: textArea, insets: FoldLayoutMetrics.insets(scale: 1), columnRects: [], lines: [], marks: [], sentences: [])
  }
}

public enum FoldText {
  public static func plain(_ sentences: [Sentence], indices: [Int]) -> String {
    var out = ""
    var previous: Sentence?
    for index in indices where index >= 0 && index < sentences.count {
      let sentence = sentences[index]
      if let previous {
        out += previous.paragraph == sentence.paragraph ? " " : "\n\n"
      }
      out += sentence.text
      previous = sentence
    }
    return out
  }
}

public final class FoldLayoutEngine {
  private struct StyleKey: Hashable {
    let size4: Int
    let typeface: Typeface
    let display: Bool
  }

  private final class Kit {
    let size: CGFloat
    let bodyAttributes: [NSAttributedString.Key: Any]
    let headingAttributes: [NSAttributedString.Key: Any]
    var cache: [Int: NSAttributedString] = [:]

    init(size: CGFloat, typeface: Typeface, display: Bool) {
      self.size = size
      let lineSpacing = size * (display ? 0.10 : 0.235)
      let line = size * 1.2 + lineSpacing
      let tracking = FoldLayoutEngine.tracking(size)
      let fromContext = NSAttributedString.Key(kCTForegroundColorFromContextAttributeName as String)

      let bodyFont = typeface.font(size: size, weight: display ? .medium : .regular)
      let headingFont = typeface.font(size: size * 0.96, weight: .semibold)
      // Pinned so a fallback glyph (⌘, emoji, CJK) cannot make its line taller than its neighbours.
      let natural = { (font: CTFont) in CTFontGetAscent(font) + CTFontGetDescent(font) + CTFontGetLeading(font) }

      let body = NSMutableParagraphStyle()
      body.lineSpacing = lineSpacing
      body.minimumLineHeight = natural(bodyFont)
      body.maximumLineHeight = natural(bodyFont)
      body.paragraphSpacing = line * 0.7
      body.lineBreakMode = .byWordWrapping

      let heading = NSMutableParagraphStyle()
      heading.lineSpacing = lineSpacing
      heading.minimumLineHeight = natural(headingFont)
      heading.maximumLineHeight = natural(headingFont)
      heading.paragraphSpacing = line * 0.35
      heading.paragraphSpacingBefore = line * 0.6
      heading.lineBreakMode = .byWordWrapping

      bodyAttributes = [
        .font: bodyFont,
        .paragraphStyle: body,
        .kern: tracking,
        fromContext: true
      ]
      headingAttributes = [
        .font: headingFont,
        .paragraphStyle: heading,
        .kern: tracking,
        fromContext: true
      ]
    }

    func attributes(heading: Bool) -> [NSAttributedString.Key: Any] {
      heading ? headingAttributes : bodyAttributes
    }

    func sentence(_ s: Sentence) -> NSAttributedString {
      if let cached = cache[s.index] { return cached }
      var attributes = self.attributes(heading: s.isHeading)
      attributes[.foldSentence] = s.index
      let made = NSAttributedString(string: s.text, attributes: attributes)
      cache[s.index] = made
      return made
    }

    func spacer(_ text: String, heading: Bool, mark: Int? = nil) -> NSAttributedString {
      var attributes = self.attributes(heading: heading)
      if let mark { attributes[.foldMark] = mark }
      return NSAttributedString(string: text, attributes: attributes)
    }
  }

  private struct Geometry {
    let textArea: CGRect
    let insets: FoldLayoutMetrics.Insets
    let columns: [CGRect]

    init?(size: CGSize, scale: CGFloat, maxColumns: Int) {
      let m = FoldLayoutMetrics.self
      let i = FoldLayoutMetrics.insets(scale: scale)
      guard size.width.isFinite, size.height.isFinite else { return nil }
      let w = size.width - 2 * i.margin
      let h = size.height - i.top - i.footer
      guard w >= 40, h >= 20 else { return nil }
      let measure = m.measure * scale
      var n = max(1, Int(((w + i.gutter) / (measure + i.gutter)).rounded(.down)))
      n = min(n, maxColumns)
      var columnWidth = (w - CGFloat(n - 1) * i.gutter) / CGFloat(n)
      columnWidth = min(columnWidth, m.maxSingleColumn * scale)
      let block = columnWidth * CGFloat(n) + i.gutter * CGFloat(n - 1)
      let x0 = i.margin + (w - block) / 2
      insets = i
      textArea = CGRect(x: i.margin, y: i.top, width: w, height: h)
      columns = (0..<n).map { CGRect(x: x0 + CGFloat($0) * (columnWidth + i.gutter), y: i.top, width: columnWidth, height: h) }
    }
  }

  private struct Composition {
    var text = NSMutableAttributedString()
    var sentenceRanges: [(index: Int, range: NSRange)] = []
    var marks: [(run: Int, range: NSRange, dot: Int)] = []
    var visible: [Int] = []
    var runs: [HiddenRun] = []
  }

  private struct Attempt {
    var composition: Composition
    var frames: [CTFrame]
    var consumed: Int
    var geometry: Geometry
    var kit: Kit
    var fits: Bool
  }

  private var sentences: [Sentence] = []
  private var averageLength: Double = 80
  private var kits: [StyleKey: Kit] = [:]

  public init() {}

  public func setDocument(_ sentences: [Sentence]) {
    self.sentences = sentences
    kits.removeAll()
    let total = sentences.reduce(0) { $0 + $1.text.utf16.count }
    averageLength = sentences.isEmpty ? 80 : max(20, Double(total) / Double(sentences.count))
  }

  public static func tracking(_ size: CGFloat) -> CGFloat {
    let t = min(1, max(0, (size - 20) / 20))
    return -0.012 * size * t
  }

  private func kit(size: CGFloat, style: FoldLayoutStyle, display: Bool) -> Kit {
    let key = StyleKey(size4: Int((size * 4).rounded()), typeface: style.typeface, display: display)
    if let kit = kits[key] { return kit }
    if kits.count > 24 { kits.removeAll() }
    let made = Kit(size: CGFloat(key.size4) / 4, typeface: style.typeface, display: display)
    kits[key] = made
    return made
  }

  private static func runs(for visible: [Int], count: Int) -> [HiddenRun] {
    var runs: [HiddenRun] = []
    var cursor = 0
    var previous: Int?
    for index in visible {
      if index > cursor { runs.append(HiddenRun(range: cursor..<index, afterVisible: previous)) }
      cursor = index + 1
      previous = index
    }
    if cursor < count { runs.append(HiddenRun(range: cursor..<count, afterVisible: previous)) }
    return runs
  }

  private func compose(visible: [Int], kit: Kit, marks showsMarks: Bool = true) -> Composition {
    var c = Composition()
    c.visible = visible
    c.runs = showsMarks ? FoldLayoutEngine.runs(for: visible, count: sentences.count) : []
    var runByAfter: [Int: Int] = [:]
    var leadingRun: Int?
    for (i, run) in c.runs.enumerated() {
      if let after = run.afterVisible { runByAfter[after] = i } else { leadingRun = i }
    }
    func appendMark(_ text: String, run: Int, heading: Bool, dotAtEnd: Bool) {
      let start = c.text.length
      let piece = kit.spacer(text, heading: heading, mark: run)
      c.text.append(piece)
      c.marks.append((run, NSRange(location: start, length: piece.length), dotAtEnd ? start + piece.length - 1 : start))
    }

    for (position, index) in visible.enumerated() {
      let sentence = sentences[index]
      if position == 0 {
        if let leadingRun {
          appendMark("\u{00B7}", run: leadingRun, heading: sentence.isHeading, dotAtEnd: false)
          c.text.append(kit.spacer(" ", heading: sentence.isHeading))
        }
      } else {
        let previousIndex = visible[position - 1]
        let previous = sentences[previousIndex]
        let gap = index != previousIndex + 1
        if previous.paragraph == sentence.paragraph {
          if gap, let run = runByAfter[previousIndex] {
            appendMark("\u{00A0}\u{00B7}", run: run, heading: previous.isHeading, dotAtEnd: true)
            c.text.append(kit.spacer(" ", heading: previous.isHeading))
          } else {
            c.text.append(kit.spacer(" ", heading: previous.isHeading))
          }
        } else {
          if gap, let run = runByAfter[previousIndex] {
            appendMark("\u{00A0}\u{00B7}", run: run, heading: previous.isHeading, dotAtEnd: true)
          }
          c.text.append(kit.spacer("\n", heading: previous.isHeading))
        }
      }
      let piece = kit.sentence(sentence)
      c.sentenceRanges.append((index, NSRange(location: c.text.length, length: piece.length)))
      c.text.append(piece)
    }
    if let last = visible.last, let run = runByAfter[last] {
      appendMark("\u{00A0}\u{00B7}", run: run, heading: sentences[last].isHeading, dotAtEnd: true)
    }
    return c
  }

  private func attempt(visible: [Int], kit: Kit, geometry: Geometry, marks: Bool = true) -> Attempt {
    let composition = compose(visible: visible, kit: kit, marks: marks)
    let length = composition.text.length
    var frames: [CTFrame] = []
    var consumed = 0
    if length > 0 {
      let setter = CTFramesetterCreateWithAttributedString(composition.text as CFAttributedString)
      for column in geometry.columns {
        let path = CGPath(rect: CGRect(x: 0, y: 0, width: column.width, height: column.height), transform: nil)
        var frame = CTFramesetterCreateFrame(setter, CFRange(location: consumed, length: 0), path, nil)
        let natural = consumed + CTFrameGetVisibleStringRange(frame).length
        let kept = Self.endKeepingHeadingsWithTheirText(composition.text, from: consumed, to: natural, kit: kit)
        if kept < natural {
          frame = CTFramesetterCreateFrame(setter, CFRange(location: consumed, length: kept - consumed), path, nil)
        }
        frames.append(frame)
        consumed += CTFrameGetVisibleStringRange(frame).length
        if consumed >= length { break }
      }
    }
    return Attempt(composition: composition, frames: frames, consumed: consumed, geometry: geometry, kit: kit, fits: consumed >= length)
  }

  /// A heading left at the foot of a column, with its text at the head of the next, moves over with it.
  private static func endKeepingHeadingsWithTheirText(_ text: NSAttributedString, from start: Int, to end: Int, kit: Kit) -> Int {
    guard end < text.length, end > start, let headingFont = kit.headingAttributes[.font] as? NSFont else { return end }
    let string = text.string as NSString
    var cut = end
    while cut > start {
      let paragraph = string.paragraphRange(for: NSRange(location: cut - 1, length: 0))
      guard paragraph.location > start,
            (text.attribute(.font, at: paragraph.location, effectiveRange: nil) as? NSFont) == headingFont else { break }
      cut = paragraph.location
    }
    return cut
  }

  private func estimate(geometry: Geometry, size: CGFloat) -> Int {
    let area = geometry.columns.reduce(CGFloat(0)) { $0 + $1.width * $1.height }
    let chars = Double(area) / Double(0.47 * size * size * 1.45) * 0.92
    return max(1, Int(chars / averageLength))
  }

  private static func largestFit(lo: Int, hi: Int, guess: Int, fits: (Int) -> Bool) -> Int {
    guard lo < hi else { return lo }
    var good = lo
    var bad = hi + 1
    let probe = min(max(guess, lo + 1), hi)
    var step = max(1, probe / 6)
    if fits(probe) {
      good = probe
      while good < hi {
        let next = min(hi, good + step)
        if fits(next) {
          good = next
          step *= 2
        } else {
          bad = next
          break
        }
      }
    } else {
      bad = probe
      while bad > lo + 1 {
        let next = max(lo + 1, bad - step)
        if fits(next) {
          good = next
          break
        }
        bad = next
        step *= 2
      }
    }
    while bad - good > 1 {
      let mid = (good + bad) / 2
      if fits(mid) { good = mid } else { bad = mid }
    }
    return good
  }

  public func layout(fold: Fold, size: CGSize, style: FoldLayoutStyle, hint: Int? = nil, allowDisplay: Bool = true) -> FoldLayoutResult {
    let n = sentences.count
    guard n > 0, fold.count == n, let bodyGeometry = Geometry(size: size, scale: 1, maxColumns: style.maxColumns) else {
      return .empty()
    }
    let body = max(FoldLayoutMetrics.minTextSize, style.bodySize)
    let bodyKit = kit(size: body, style: style, display: false)

    var work = fold
    var pinCount = work.pinned.filter { $0 >= 0 && $0 < n }.count
    if pinCount > 0 {
      let pinsOnly = attempt(visible: work.visible(pinCount), kit: bodyKit, geometry: bodyGeometry)
      if !pinsOnly.fits {
        work.pinned = []
        pinCount = 0
      }
    }

    var memo: [Int: Attempt] = [:]
    func bodyAttempt(_ k: Int) -> Attempt {
      if let known = memo[k] { return known }
      let made = attempt(visible: work.visible(k), kit: bodyKit, geometry: bodyGeometry)
      memo[k] = made
      return made
    }
    let guess = hint.map { max($0, 1) } ?? estimate(geometry: bodyGeometry, size: body)
    let kBody = FoldLayoutEngine.largestFit(lo: pinCount, hi: n, guess: guess) { k in
      k == 0 ? true : bodyAttempt(k).fits
    }

    if kBody == 0 {
      return shrunk(work: work, geometry: bodyGeometry, style: style, body: body)
    }

    let visible = work.visible(kBody)
    var chosen = bodyAttempt(kBody)
    var fontSize = body
    var display = false
    if allowDisplay && (kBody <= 3 || kBody == n) && n <= 400 {
      let low = (body * 1.12 * 4).rounded(.up) / 4
      if let found = displayAttempt(visible: visible, style: style, size: size, low: low) {
        chosen = found.attempt
        fontSize = found.size
        display = true
      }
    }
    return assemble(chosen, fontSize: fontSize, display: display, truncated: false)
  }

  /// Lays out the whole text as consecutive pages and returns where each begins. A page holds as many whole
  /// sentences as fit, and never ends on a heading unless the text does.
  public func paginate(size: CGSize, style: FoldLayoutStyle) -> Pagination {
    let n = sentences.count
    guard n > 0, let geometry = Geometry(size: size, scale: 1, maxColumns: style.maxColumns) else {
      return Pagination(starts: n > 0 ? [0] : [], sentenceCount: n)
    }
    let kit = kit(size: max(FoldLayoutMetrics.minTextSize, style.bodySize), style: style, display: false)
    var starts: [Int] = []
    var start = 0
    var hint: Int?
    while start < n {
      starts.append(start)
      let end = pageEnd(from: start, kit: kit, geometry: geometry, style: style, hint: hint)
      hint = end - start
      start = end
    }
    return Pagination(starts: starts, sentenceCount: n)
  }

  /// One page of a pagination: the sentences in `range`, contiguous and without fold marks. A single sentence
  /// taller than the page is cut with an ellipsis rather than dropped.
  public func page(_ range: Range<Int>, size: CGSize, style: FoldLayoutStyle) -> FoldLayoutResult {
    guard !range.isEmpty, range.lowerBound >= 0, range.upperBound <= sentences.count,
          let geometry = Geometry(size: size, scale: 1, maxColumns: style.maxColumns) else {
      return .empty()
    }
    let body = max(FoldLayoutMetrics.minTextSize, style.bodySize)
    let made = attempt(visible: Array(range), kit: kit(size: body, style: style, display: false), geometry: geometry, marks: false)
    return assemble(made, fontSize: body, display: false, truncated: !made.fits)
  }

  private func pageEnd(from start: Int, kit: Kit, geometry: Geometry, style: FoldLayoutStyle, hint: Int?) -> Int {
    let n = sentences.count
    func fits(_ count: Int) -> Bool {
      attempt(visible: Array(start..<(start + count)), kit: kit, geometry: geometry, marks: false).fits
    }
    let guess = hint.map { max($0, 1) } ?? estimate(geometry: geometry, size: kit.size)
    var end = start + FoldLayoutEngine.largestFit(lo: 1, hi: n - start, guess: guess, fits: fits)
    while end < n, end - 1 > start, sentences[end - 1].isHeading { end -= 1 }
    return end
  }

  private func displayAttempt(visible: [Int], style: FoldLayoutStyle, size: CGSize, low: CGFloat) -> (attempt: Attempt, size: CGFloat)? {
    let body = max(FoldLayoutMetrics.minTextSize, style.bodySize)
    var memo: [Int: Attempt?] = [:]
    func at(_ size4: Int) -> Attempt? {
      if let known = memo[size4] { return known }
      let s = CGFloat(size4) / 4
      var result: Attempt?
      if let geometry = Geometry(size: size, scale: max(1, s / body), maxColumns: style.maxColumns) {
        let made = attempt(visible: visible, kit: kit(size: s, style: style, display: true), geometry: geometry)
        if made.fits { result = made }
      }
      memo[size4] = .some(result)
      return result
    }
    let lo4 = Int((low * 4).rounded(.up))
    let hi4 = Int((FoldLayoutMetrics.maxDisplaySize * 4).rounded(.down))
    guard lo4 <= hi4, at(lo4) != nil else { return nil }
    var good = lo4
    var bad = hi4 + 1
    if at(hi4) != nil { good = hi4 } else {
      while bad - good > 1 {
        let mid = (good + bad) / 2
        if at(mid) != nil { good = mid } else { bad = mid }
      }
    }
    guard let found = at(good) else { return nil }
    return (found, CGFloat(good) / 4)
  }

  private func shrunk(work: Fold, geometry: Geometry, style: FoldLayoutStyle, body: CGFloat) -> FoldLayoutResult {
    let visible = work.visible(1)
    var memo: [Int: Attempt] = [:]
    func at(_ size4: Int) -> Attempt {
      if let known = memo[size4] { return known }
      let made = attempt(visible: visible, kit: kit(size: CGFloat(size4) / 4, style: style, display: false), geometry: geometry)
      memo[size4] = made
      return made
    }
    let floor4 = Int((FoldLayoutMetrics.minTextSize * 4).rounded())
    var good = floor4
    var bad = Int((body * 4).rounded())
    guard at(floor4).fits else {
      return assemble(at(floor4), fontSize: CGFloat(floor4) / 4, display: false, truncated: true)
    }
    while bad - good > 1 {
      let mid = (good + bad) / 2
      if at(mid).fits { good = mid } else { bad = mid }
    }
    return assemble(at(good), fontSize: CGFloat(good) / 4, display: false, truncated: false)
  }

  /// `text` cut after its last whole word that leaves room for the ellipsis in `width`. Nil when not even
  /// one word fits with it, so the caller falls back to cutting inside the word.
  private static func truncatedAtWord(_ text: NSAttributedString, token: NSAttributedString, width: CGFloat) -> CTLine? {
    let string = text.string as NSString
    func isBreak(_ i: Int) -> Bool {
      let c = string.character(at: i)
      return c == 0x20 || c == 0x0A || c == 0x09
    }
    func lineWidth(_ line: CTLine) -> CGFloat { CGFloat(CTLineGetTypographicBounds(line, nil, nil, nil)) }
    let tokenWidth = lineWidth(CTLineCreateWithAttributedString(token))
    let full = CTLineCreateWithAttributedString(text)
    var end = CTLineGetStringIndexForPosition(full, CGPoint(x: max(0, Double(width - tokenWidth)), y: 0))
    if end == kCFNotFound { end = string.length }
    end = min(max(0, end), string.length)
    while end > 0 {
      while end > 0, !(end < string.length && isBreak(end)) { end -= 1 }
      var cut = end
      while cut > 0, isBreak(cut - 1) { cut -= 1 }
      guard cut > 0 else { return nil }
      let candidate = NSMutableAttributedString(attributedString: text.attributedSubstring(from: NSRange(location: 0, length: cut)))
      candidate.append(token)
      let line = CTLineCreateWithAttributedString(candidate)
      if lineWidth(line) - CGFloat(CTLineGetTrailingWhitespaceWidth(line)) <= width { return line }
      end = cut - 1
    }
    return nil
  }

  private func assemble(_ a: Attempt, fontSize: CGFloat, display: Bool, truncated: Bool) -> FoldLayoutResult {
    var lines: [FoldLayoutLine] = []
    for (columnIndex, frame) in a.frames.enumerated() {
      let column = a.geometry.columns[columnIndex]
      let ctLines = CTFrameGetLines(frame) as! [CTLine]
      guard !ctLines.isEmpty else { continue }
      var origins = [CGPoint](repeating: .zero, count: ctLines.count)
      CTFrameGetLineOrigins(frame, CFRange(location: 0, length: 0), &origins)
      for (i, line) in ctLines.enumerated() {
        var ascent: CGFloat = 0
        var descent: CGFloat = 0
        var leading: CGFloat = 0
        let width = CGFloat(CTLineGetTypographicBounds(line, &ascent, &descent, &leading) - CTLineGetTrailingWhitespaceWidth(line))
        lines.append(FoldLayoutLine(
          column: columnIndex,
          origin: CGPoint(x: column.minX + origins[i].x, y: column.minY + column.height - origins[i].y),
          ascent: ascent, descent: descent, width: width, line: line))
      }
    }

    var marks: [FoldLayoutMark] = []
    var sentenceRects: [FoldLayoutSentence] = []
    let composition = a.composition

    if truncated, let last = lines.last, let first = composition.sentenceRanges.first {
      let column = a.geometry.columns[last.column]
      let start = CTLineGetStringRange(last.line).location
      let rest = composition.text.attributedSubstring(from: NSRange(location: start, length: composition.text.length - start))
      var ellipsisAttributes = composition.text.attributes(at: start, effectiveRange: nil)
      ellipsisAttributes[.foldMark] = nil
      let tokenText = NSAttributedString(string: "\u{2026}", attributes: ellipsisAttributes)
      let token = CTLineCreateWithAttributedString(tokenText)
      let full = CTLineCreateWithAttributedString(rest)
      let cutLine = FoldLayoutEngine.truncatedAtWord(rest, token: tokenText, width: column.width)
        ?? CTLineCreateTruncatedLine(full, Double(column.width), .end, token)
      if let cut = cutLine {
        var ascent: CGFloat = 0
        var descent: CGFloat = 0
        var leading: CGFloat = 0
        let width = CGFloat(CTLineGetTypographicBounds(cut, &ascent, &descent, &leading) - CTLineGetTrailingWhitespaceWidth(cut))
        lines[lines.count - 1] = FoldLayoutLine(column: last.column, origin: last.origin, ascent: ascent, descent: descent, width: width, line: cut, stringOffset: start)
      }
      if let firstLine = lines.first { sentenceRects.append(FoldLayoutSentence(index: first.index, rect: firstLine.rect)) }
    } else if !lines.isEmpty {
      let starts = lines.map { CTLineGetStringRange($0.line).location }
      func lineIndex(containing location: Int) -> Int? {
        var lo = 0
        var hi = starts.count - 1
        var found: Int?
        while lo <= hi {
          let mid = (lo + hi) / 2
          if starts[mid] <= location {
            found = mid
            lo = mid + 1
          } else {
            hi = mid - 1
          }
        }
        guard let found else { return nil }
        let range = CTLineGetStringRange(lines[found].line)
        return location < range.location + range.length ? found : nil
      }
      for entry in composition.sentenceRanges {
        guard let i = lineIndex(containing: entry.range.location) else { continue }
        let line = lines[i]
        let lineRange = CTLineGetStringRange(line.line)
        let x0 = CTLineGetOffsetForStringIndex(line.line, entry.range.location, nil)
        let end = min(entry.range.location + entry.range.length, lineRange.location + lineRange.length)
        let x1 = min(CTLineGetOffsetForStringIndex(line.line, end, nil), line.width)
        let rect = CGRect(x: line.origin.x + x0, y: line.origin.y - line.ascent, width: max(1, x1 - x0), height: line.ascent + line.descent)
        sentenceRects.append(FoldLayoutSentence(index: entry.index, rect: rect))
      }
      for mark in composition.marks {
        guard let i = lineIndex(containing: mark.dot) else { continue }
        let line = lines[i]
        let x0 = CTLineGetOffsetForStringIndex(line.line, mark.dot, nil)
        let x1 = CTLineGetOffsetForStringIndex(line.line, mark.dot + 1, nil)
        let rect = CGRect(x: line.origin.x + x0, y: line.origin.y - line.ascent, width: max(1, x1 - x0), height: line.ascent + line.descent)
        let center = CGPoint(x: line.origin.x + (x0 + x1) / 2, y: line.origin.y - fontSize * 0.3)
        marks.append(FoldLayoutMark(runIndex: mark.run, run: composition.runs[mark.run], rect: rect, center: center))
      }
    }

    return FoldLayoutResult(
      k: composition.visible.count, visible: composition.visible, hiddenRuns: composition.runs,
      fontSize: fontSize, isDisplay: display, truncated: truncated, textArea: a.geometry.textArea,
      insets: a.geometry.insets, columnRects: a.geometry.columns, lines: lines, marks: marks, sentences: sentenceRects,
      text: composition.text.string,
      markRanges: composition.marks.map { $0.dot == $0.range.location ? NSRange(location: $0.range.location, length: $0.range.length + 1) : $0.range })
  }
}
