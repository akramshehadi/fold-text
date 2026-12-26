import Foundation

enum HTMLExtractor {
  static let minimumProse = 200

  private static let removedTags: Set<String> = [
    "script", "style", "nav", "aside", "form", "noscript", "svg", "figcaption", "footer", "template", "iframe",
    "button", "select", "textarea", "input", "canvas", "object", "embed", "audio", "video", "head", "dialog"
  ]
  private static let removedRoles: Set<String> = ["navigation", "banner", "contentinfo", "complementary", "search"]
  private static let boilerplateName = NSRegularExpression.make(
    "(^|[-_ ])(sidebar|cookies?|adverts?|ads?|breadcrumbs?|newsletter|share|sharing|social|related|promo|popup|modal|comments?|menu|nav|navbar|masthead)([-_ ]|$)",
    options: .caseInsensitive
  )
  private static let blockTags: Set<String> = [
    "p", "div", "ul", "ol", "li", "blockquote", "h1", "h2", "h3", "h4", "h5", "h6", "table", "tr", "td", "th",
    "pre", "section", "article", "main", "dl", "dd", "dt", "hr", "figure", "address", "header", "body", "html",
    "tbody", "thead", "tfoot", "fieldset", "details", "summary"
  ]
  private static let textBlockTags: Set<String> = ["p", "li", "blockquote", "dd", "dt", "pre"]
  private static let headingTags: Set<String> = ["h1", "h2", "h3", "h4", "h5", "h6"]
  private static let noiseClasses: Set<String> = [
    "mw-editsection", "reflist", "references", "reference-text", "navbox", "infobox", "hatnote", "toc", "vector-toc",
    "catlinks", "sidebar", "metadata", "thumb", "gallery", "printfooter", "mw-jump-link", "shortdescription"
  ]
  private static let citationClasses: Set<String> = ["reference", "mw-ref", "noprint", "template-fact"]
  private static let bracketedMark = NSRegularExpression.make("^\\[[^\\]]{1,20}\\]$")
  private static let apparatusHeadings: Set<String> = [
    "references", "notes", "footnotes", "citations", "sources", "bibliography", "further reading", "external links",
    "see also", "works cited"
  ]
  private static let citationBody = "\\[\\s*(?:\\d{1,4}(?:\\s*[,\u{2013}\\-]\\s*\\d{1,4})*|(?-i:[a-z])"
    + "|(?:citation|clarification|dubious|page|verification|original research) needed|note\\s*\\d{1,3})\\s*\\]"
  private static let trailingCitation = NSRegularExpression.make("\\s*" + citationBody + "(?=[\\s\\p{P}]|$)", options: .caseInsensitive)
  private static let embeddedCitation = NSRegularExpression.make(citationBody, options: .caseInsensitive)
  private static let charset = NSRegularExpression.make("charset\\s*=\\s*[\"']?([A-Za-z0-9_\\-]+)", options: .caseInsensitive)

  static func document(from data: Data, encodingName: String?, baseURL: URL?, minimumProse: Int) -> Document? {
    let html = decode(data, encodingName: encodingName)
    let root = HTMLParser.parse(html)
    var title = pageTitle(root)
    prune(root, insideArticle: false)
    measure(root)
    if dropDataTables(root) { measure(root) }

    var blocks: [TextBlock] = []
    if let container = bestContainer(root) {
      blocks = dropApparatus(collect(container, permissive: false))
    }
    if prose(blocks) < minimumProse {
      let fallback = root.firstDescendant { $0.name == "body" } ?? root
      blocks = dropApparatus(collect(fallback, permissive: true))
    }
    guard prose(blocks) >= minimumProse, prose(blocks) > 0 else { return nil }

    if title == nil { title = blocks.first(where: { $0.isHeading })?.text }
    if title == nil, let baseURL { title = baseURL.deletingPathExtension().lastPathComponent }
    return Document(blocks: blocks, title: title)
  }

  /// Cuts reference lists and link farms at the end of a page, but never the only prose a page has.
  private static func dropApparatus(_ blocks: [TextBlock]) -> [TextBlock] {
    var kept: [TextBlock] = []
    var cutLevel: Int?
    for block in blocks {
      if block.isHeading {
        if let level = cutLevel, block.level > level { continue }
        cutLevel = nil
        if apparatusHeadings.contains(block.text.collapsedWhitespace.lowercased()) {
          cutLevel = block.level
          continue
        }
      } else if cutLevel != nil {
        continue
      }
      kept.append(block)
    }
    return prose(kept) >= minimumProse ? kept : blocks
  }

  static func strippingCitations(_ text: String) -> String {
    guard text.contains("[") else { return text }
    let trimmed = trailingCitation.replacing(in: text, with: "")
    return embeddedCitation.replacing(in: trimmed, with: " ")
  }

  private static func classTokens(_ node: HTMLNode) -> [String] {
    node.attrs["class"]?.lowercased().split(whereSeparator: { $0.isWhitespace }).map(String.init) ?? []
  }

  private static func isCitationMark(_ node: HTMLNode) -> Bool {
    guard node.name == "sup" else { return false }
    if classTokens(node).contains(where: { citationClasses.contains($0) }) { return true }
    return bracketedMark.matches(node.plainText())
  }

  private static func prose(_ blocks: [TextBlock]) -> Int {
    blocks.reduce(0) { $0 + ($1.isHeading ? 0 : $1.text.count) }
  }

  private static func decode(_ data: Data, encodingName: String?) -> String {
    if data.starts(with: [0xFF, 0xFE]) || data.starts(with: [0xFE, 0xFF]), let s = String(data: data, encoding: .utf16) { return s }
    if let s = String(data: data, encoding: .utf8) { return s }
    let declared = encodingName ?? charset.firstCapture(in: String(data.prefix(2048).map { Character(UnicodeScalar($0)) }))
    if let declared {
      let cf = CFStringConvertIANACharSetNameToEncoding(declared as CFString)
      if cf != kCFStringEncodingInvalidId {
        let encoding = String.Encoding(rawValue: CFStringConvertEncodingToNSStringEncoding(cf))
        if let s = String(data: data, encoding: encoding) { return s }
      }
    }
    return String(data: data, encoding: .windowsCP1252) ?? String(data: data, encoding: .isoLatin1) ?? String(decoding: data, as: UTF8.self)
  }

  private static func pageTitle(_ root: HTMLNode) -> String? {
    let meta = root.firstDescendant { node in
      guard node.name == "meta", let content = node.attrs["content"], !content.collapsedWhitespace.isEmpty else { return false }
      return node.attrs["property"]?.lowercased() == "og:title" || node.attrs["name"]?.lowercased() == "og:title"
    }
    if let value = meta?.attrs["content"]?.collapsedWhitespace, !value.isEmpty { return value }
    if let titleNode = root.firstDescendant(where: { $0.name == "title" }) {
      let value = titleNode.plainText()
      if !value.isEmpty { return value }
    }
    if let h1 = root.firstDescendant(where: { $0.name == "h1" }) {
      let value = h1.plainText()
      if !value.isEmpty { return value }
    }
    return nil
  }

  @discardableResult
  private static func prune(_ node: HTMLNode, insideArticle: Bool) -> Bool {
    let inside = insideArticle || node.name == "article" || node.name == "main"
    var holdsArticle = node.name == "article" || node.name == "main"
    node.children = node.children.filter { child in
      guard !child.isText else { return true }
      if removedTags.contains(child.name) { return false }
      if child.name == "header" && !inside { return false }
      if child.attrs["hidden"] != nil || child.attrs["aria-hidden"]?.lowercased() == "true" { return false }
      if let role = child.attrs["role"]?.lowercased(), removedRoles.contains(role) { return false }
      if isCitationMark(child) { return false }
      let childHoldsArticle = prune(child, insideArticle: inside)
      holdsArticle = holdsArticle || childHoldsArticle
      if childHoldsArticle || ["body", "html", "article", "main"].contains(child.name) { return true }
      if classTokens(child).contains(where: { noiseClasses.contains($0) }) { return false }
      let marks = [child.attrs["class"], child.attrs["id"]].compactMap { $0 }
      return !marks.contains { boilerplateName.matches($0) }
    }
    return holdsArticle
  }

  private static func measure(_ node: HTMLNode) {
    if node.isText {
      let trimmed = node.text.trimmingCharacters(in: .whitespacesAndNewlines)
      node.totalLength = trimmed.isEmpty ? 0 : node.text.collapsedWhitespace.count
      return
    }
    var total = 0
    var prose = 0
    for child in node.children {
      measure(child)
      total += child.totalLength
      prose += child.proseLength
    }
    node.totalLength = total
    node.proseLength = node.name == "p" ? total : prose
  }

  /// Tables are data, link grids or navigation unless the page is laid out with them, so only a table holding most of the text stays.
  private static func dropDataTables(_ root: HTMLNode) -> Bool {
    let threshold = root.totalLength / 2
    var dropped = false
    func visit(_ node: HTMLNode) {
      node.children = node.children.filter { child in
        guard !child.isText else { return true }
        if child.name == "table", child.totalLength < threshold {
          dropped = true
          return false
        }
        visit(child)
        return true
      }
    }
    visit(root)
    return dropped
  }

  private static func bestContainer(_ root: HTMLNode) -> HTMLNode? {
    var preferred: [HTMLNode] = []
    func walk(_ node: HTMLNode) {
      for child in node.children where !child.isText {
        if child.name == "article" || child.name == "main" { preferred.append(child) }
        walk(child)
      }
    }
    walk(root)

    if let top = preferred.max(by: { $0.proseLength < $1.proseLength }), top.proseLength >= minimumProse {
      var best = top
      for candidate in preferred where candidate !== best && candidate.isDescendant(of: best)
        && Double(candidate.proseLength) >= 0.7 * Double(best.proseLength) {
        best = candidate
      }
      return best
    }

    func density(_ node: HTMLNode) -> Double {
      Double(node.proseLength) * Double(node.proseLength) / Double(max(1, node.totalLength))
    }
    var winner: HTMLNode?
    var winnerScore = 0.0
    func visit(_ node: HTMLNode) {
      for child in node.children where !child.isText {
        visit(child)
        let score = density(child)
        if child.proseLength > 0, score > winnerScore * (1 + 1e-9) {
          winner = child
          winnerScore = score
        }
      }
    }
    visit(root)
    guard var container = winner else { return nil }
    while let parent = container.parent, parent.name != "body", parent.name != "html", parent.name != "#root",
          Double(parent.proseLength) >= 0.95 * Double(container.proseLength),
          Double(parent.proseLength) >= 0.6 * Double(max(1, parent.totalLength)) {
      container = parent
    }
    return container
  }

  private static func collect(_ container: HTMLNode, permissive: Bool) -> [TextBlock] {
    var blocks: [TextBlock] = []
    var buffer = ""
    var linkLength = 0

    func flush() {
      defer {
        buffer = ""
        linkLength = 0
      }
      let text = strippingCitations(buffer.collapsedWhitespace)
      guard text.count >= 3, text.hasContent else { return }
      if text.count < 80, linkLength * 10 >= text.count * 7 { return }
      blocks.append(TextBlock(text: text))
    }

    func walk(_ node: HTMLNode, collecting: Bool, inLink: Bool) {
      for child in node.children {
        if child.isText {
          if collecting {
            buffer += child.text
            if inLink { linkLength += child.text.count }
          }
          continue
        }
        let name = child.name
        if name == "br" {
          if collecting { buffer += " " }
        } else if headingTags.contains(name) {
          flush()
          let text = strippingCitations(child.plainText())
          if text.hasContent { blocks.append(TextBlock(text: text, isHeading: true, level: Int(name.dropFirst()) ?? 0)) }
        } else if blockTags.contains(name) {
          flush()
          walk(child, collecting: permissive || textBlockTags.contains(name), inLink: false)
          flush()
        } else {
          walk(child, collecting: collecting, inLink: inLink || name == "a")
        }
      }
    }

    walk(container, collecting: permissive || textBlockTags.contains(container.name), inLink: false)
    flush()
    return blocks
  }
}
