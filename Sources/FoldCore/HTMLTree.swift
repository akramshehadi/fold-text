import Foundation

final class HTMLNode {
  let name: String
  var text: String
  var attrs: [String: String]
  var children: [HTMLNode] = []
  weak var parent: HTMLNode?
  var proseLength = 0
  var totalLength = 0

  init(name: String, text: String = "", attrs: [String: String] = [:]) {
    self.name = name
    self.text = text
    self.attrs = attrs
  }

  var isText: Bool { name == "#text" }

  func append(_ child: HTMLNode) {
    child.parent = self
    children.append(child)
  }

  func isDescendant(of ancestor: HTMLNode) -> Bool {
    var node = parent
    while let n = node {
      if n === ancestor { return true }
      node = n.parent
    }
    return false
  }

  func firstDescendant(where predicate: (HTMLNode) -> Bool) -> HTMLNode? {
    for child in children {
      if predicate(child) { return child }
      if let found = child.firstDescendant(where: predicate) { return found }
    }
    return nil
  }

  func plainText() -> String {
    var out = ""
    gather(into: &out)
    return out.collapsedWhitespace
  }

  func gather(into out: inout String) {
    if isText {
      out += text
    } else if name == "br" {
      out += " "
    } else {
      for child in children { child.gather(into: &out) }
    }
  }
}

enum HTMLParser {
  static let maxDepth = 256
  private static let voidElements: Set<String> = [
    "area", "base", "br", "col", "embed", "hr", "img", "input", "link", "meta", "param", "source", "track", "wbr"
  ]
  private static let closesParagraph: Set<String> = [
    "address", "article", "aside", "blockquote", "div", "dl", "fieldset", "figure", "footer", "form", "h1", "h2",
    "h3", "h4", "h5", "h6", "header", "hr", "main", "nav", "ol", "pre", "section", "table", "ul"
  ]
  private static let rawText: Set<String> = ["script", "style"]

  static func parse(_ html: String) -> HTMLNode {
    let bytes = Array(html.utf8)
    let n = bytes.count
    let root = HTMLNode(name: "#root")
    var stack: [HTMLNode] = [root]
    var i = 0

    func isSpace(_ b: UInt8) -> Bool { b == 32 || b == 9 || b == 10 || b == 13 || b == 12 }
    func isAlpha(_ b: UInt8) -> Bool { (b >= 65 && b <= 90) || (b >= 97 && b <= 122) }
    func lower(_ b: UInt8) -> UInt8 { b >= 65 && b <= 90 ? b + 32 : b }
    func string(_ from: Int, _ to: Int) -> String { String(decoding: bytes[from..<to], as: UTF8.self) }
    func matches(_ at: Int, _ literal: String) -> Bool {
      let l = Array(literal.utf8)
      guard at + l.count <= n else { return false }
      for k in 0..<l.count where lower(bytes[at + k]) != l[k] { return false }
      return true
    }
    func find(_ literal: String, from: Int) -> Int? {
      var k = from
      while k < n {
        if bytes[k] == literal.utf8.first!, matches(k, literal) { return k }
        k += 1
      }
      return nil
    }
    func addText(_ s: String) {
      guard !s.isEmpty else { return }
      stack[stack.count - 1].append(HTMLNode(name: "#text", text: HTMLEntities.decode(s)))
    }

    func open(_ name: String, _ attrs: [String: String], selfClosing: Bool) -> Bool {
      if name == "p" || closesParagraph.contains(name), stack.last?.name == "p" { stack.removeLast() }
      if name == "li" {
        var k = stack.count - 1
        while k > 0 {
          let candidate = stack[k].name
          if candidate == "li" {
            stack.removeSubrange(k...)
            break
          }
          if candidate == "ul" || candidate == "ol" { break }
          k -= 1
        }
      }
      if name == "td" || name == "th", let top = stack.last?.name, top == "td" || top == "th" { stack.removeLast() }
      if name == "tr", let top = stack.last?.name, top == "td" || top == "th" { stack.removeLast() }
      if name == "tr", stack.last?.name == "tr" { stack.removeLast() }
      let node = HTMLNode(name: name, attrs: attrs)
      stack[stack.count - 1].append(node)
      if !voidElements.contains(name) && !selfClosing {
        if stack.count >= maxDepth { return false }
        stack.append(node)
      }
      return true
    }

    func close(_ name: String) {
      var k = stack.count - 1
      while k > 0 {
        if stack[k].name == name {
          stack.removeSubrange(k...)
          return
        }
        k -= 1
      }
    }

    while i < n {
      if bytes[i] != 60 {
        var j = i
        while j < n, bytes[j] != 60 { j += 1 }
        addText(string(i, j))
        i = j
        continue
      }
      if matches(i, "<!--") {
        i = (find("-->", from: i + 4) ?? (n - 3)) + 3
        continue
      }
      if matches(i, "<![cdata[") {
        let end = find("]]>", from: i + 9) ?? n
        addText(string(i + 9, end))
        i = min(n, end + 3)
        continue
      }
      guard i + 1 < n else {
        addText("<")
        break
      }
      let next = bytes[i + 1]
      if next == 33 || next == 63 {
        i = (find(">", from: i + 2) ?? (n - 1)) + 1
        continue
      }
      if next == 47 {
        var j = i + 2
        while j < n, !isSpace(bytes[j]), bytes[j] != 62 { j += 1 }
        let name = String(decoding: bytes[(i + 2)..<j].map(lower), as: UTF8.self)
        i = (find(">", from: j) ?? (n - 1)) + 1
        if !name.isEmpty { close(name) }
        continue
      }
      guard isAlpha(next) else {
        addText("<")
        i += 1
        continue
      }
      var j = i + 1
      while j < n, !isSpace(bytes[j]), bytes[j] != 62, bytes[j] != 47 { j += 1 }
      let name = String(decoding: bytes[(i + 1)..<j].map(lower), as: UTF8.self)
      var attrs: [String: String] = [:]
      var selfClosing = false
      attributes: while j < n {
        while j < n, isSpace(bytes[j]) { j += 1 }
        guard j < n else { break }
        if bytes[j] == 62 {
          j += 1
          break
        }
        if bytes[j] == 47 {
          if j + 1 < n, bytes[j + 1] == 62 { selfClosing = true }
          j += 1
          continue
        }
        let keyStart = j
        while j < n, !isSpace(bytes[j]), bytes[j] != 61, bytes[j] != 62, bytes[j] != 47 { j += 1 }
        let key = String(decoding: bytes[keyStart..<j].map(lower), as: UTF8.self)
        while j < n, isSpace(bytes[j]) { j += 1 }
        var value = ""
        if j < n, bytes[j] == 61 {
          j += 1
          while j < n, isSpace(bytes[j]) { j += 1 }
          if j < n, bytes[j] == 34 || bytes[j] == 39 {
            let quote = bytes[j]
            let start = j + 1
            j = start
            while j < n, bytes[j] != quote { j += 1 }
            value = string(start, min(j, n))
            j = min(n, j + 1)
          } else {
            let start = j
            while j < n, !isSpace(bytes[j]), bytes[j] != 62 { j += 1 }
            value = string(start, j)
          }
        }
        if !key.isEmpty { attrs[key] = HTMLEntities.decode(value) }
        if j >= n { break attributes }
      }
      i = j
      guard open(name, attrs, selfClosing: selfClosing) else { break }
      if rawText.contains(name), !selfClosing {
        let end = find("</" + name, from: i) ?? n
        i = end
      }
    }
    return root
  }
}
