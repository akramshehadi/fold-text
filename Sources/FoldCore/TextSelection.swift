import AppKit
import CoreText

/// A stretch of the page text, in UTF-16 offsets into `FoldLayoutResult.text`.
public struct TextSelection: Equatable {
  public var anchor: Int
  public var head: Int

  public init(anchor: Int, head: Int) {
    self.anchor = anchor
    self.head = head
  }

  public init(_ range: NSRange) {
    self.init(anchor: range.location, head: range.location + range.length)
  }

  public var range: NSRange { NSRange(location: min(anchor, head), length: abs(head - anchor)) }
  public var isEmpty: Bool { anchor == head }
}

extension FoldLayoutResult {
  private var length: Int { (text as NSString).length }

  private func stringRange(of line: FoldLayoutLine) -> NSRange {
    let own = CTLineGetStringRange(line.line)
    let start = min(own.location + line.stringOffset, length)
    return NSRange(location: start, length: min(own.length, length - start))
  }

  /// The text offset nearest to `point`; a point outside the columns snaps to the closest line.
  public func characterIndex(at point: CGPoint) -> Int? {
    guard !lines.isEmpty else { return nil }
    func distance(_ column: Int) -> CGFloat {
      guard columnRects.indices.contains(column) else { return .greatestFiniteMagnitude }
      let rect = columnRects[column]
      return max(rect.minX - point.x, 0, point.x - rect.maxX)
    }
    guard let column = Set(lines.map(\.column)).min(by: { distance($0) < distance($1) }) else { return nil }
    let inColumn = lines.filter { $0.column == column }
    guard let first = inColumn.first, let last = inColumn.last else { return nil }
    if point.y < first.rect.minY { return stringRange(of: first).location }
    if point.y > last.rect.maxY { return NSMaxRange(stringRange(of: last)) }
    let line = inColumn.first { $0.rect.maxY >= point.y } ?? last
    let range = stringRange(of: line)
    let found = CTLineGetStringIndexForPosition(line.line, CGPoint(x: point.x - line.origin.x, y: 0))
    guard found != kCFNotFound else { return range.location }
    return min(max(found + line.stringOffset, range.location), NSMaxRange(range))
  }

  /// One highlight rectangle per line the range touches, joined down to the next line of a paragraph.
  public func selectionRects(for range: NSRange) -> [CGRect] {
    guard range.length > 0 else { return [] }
    var rects: [CGRect] = []
    for (i, line) in lines.enumerated() {
      let lineRange = stringRange(of: line)
      let covered = NSIntersectionRange(lineRange, range)
      guard covered.length > 0 else { continue }
      let x0 = CTLineGetOffsetForStringIndex(line.line, covered.location - line.stringOffset, nil)
      let x1 = min(CTLineGetOffsetForStringIndex(line.line, NSMaxRange(covered) - line.stringOffset, nil), line.width)
      guard x1 > x0 else { continue }
      var bottom = line.rect.maxY
      if i + 1 < lines.count, lines[i + 1].column == line.column {
        let nextTop = lines[i + 1].rect.minY
        if nextTop > bottom, nextTop - bottom < line.rect.height * 0.6 { bottom = nextTop }
      }
      rects.append(CGRect(x: line.origin.x + x0, y: line.rect.minY, width: x1 - x0, height: bottom - line.rect.minY))
    }
    return rects
  }

  /// The author's words inside the range: fold marks are left out and paragraphs are a blank line apart.
  public func selectedText(_ range: NSRange) -> String {
    let source = text as NSString
    let clamped = NSIntersectionRange(range, NSRange(location: 0, length: source.length))
    var out = ""
    var cursor = clamped.location
    let end = NSMaxRange(clamped)
    for mark in markRanges.sorted(by: { $0.location < $1.location }) where NSMaxRange(mark) > cursor && mark.location < end {
      if mark.location > cursor { out += source.substring(with: NSRange(location: cursor, length: mark.location - cursor)) }
      cursor = min(end, NSMaxRange(mark))
    }
    if cursor < end { out += source.substring(with: NSRange(location: cursor, length: end - cursor)) }
    return out.replacingOccurrences(of: "\n", with: "\n\n")
  }

  private func isMark(_ index: Int) -> Bool {
    markRanges.contains { NSLocationInRange(index, $0) }
  }

  /// The word a double click at `index` picks, or nil on a fold mark or past the text.
  public func wordRange(at index: Int) -> NSRange? {
    guard index >= 0, index < length, !isMark(index) else { return nil }
    return NSAttributedString(string: text).doubleClick(at: index)
  }

  /// The paragraph a triple click at `index` picks, without its line break.
  public func paragraphRange(at index: Int) -> NSRange? {
    guard index >= 0, index <= length, length > 0 else { return nil }
    let source = text as NSString
    var range = source.paragraphRange(for: NSRange(location: min(index, length - 1), length: 0))
    while range.length > 0, source.character(at: NSMaxRange(range) - 1) == 10 { range.length -= 1 }
    return range
  }

  public var wholeTextRange: NSRange { NSRange(location: 0, length: length) }
}
