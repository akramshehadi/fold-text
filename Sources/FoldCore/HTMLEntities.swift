import Foundation

enum HTMLEntities {
  private static let latin1: [String] = [
    "nbsp", "iexcl", "cent", "pound", "curren", "yen", "brvbar", "sect", "uml", "copy", "ordf", "laquo", "not", "shy",
    "reg", "macr", "deg", "plusmn", "sup2", "sup3", "acute", "micro", "para", "middot", "cedil", "sup1", "ordm",
    "raquo", "frac14", "frac12", "frac34", "iquest", "Agrave", "Aacute", "Acirc", "Atilde", "Auml", "Aring", "AElig",
    "Ccedil", "Egrave", "Eacute", "Ecirc", "Euml", "Igrave", "Iacute", "Icirc", "Iuml", "ETH", "Ntilde", "Ograve",
    "Oacute", "Ocirc", "Otilde", "Ouml", "times", "Oslash", "Ugrave", "Uacute", "Ucirc", "Uuml", "Yacute", "THORN",
    "szlig", "agrave", "aacute", "acirc", "atilde", "auml", "aring", "aelig", "ccedil", "egrave", "eacute", "ecirc",
    "euml", "igrave", "iacute", "icirc", "iuml", "eth", "ntilde", "ograve", "oacute", "ocirc", "otilde", "ouml",
    "divide", "oslash", "ugrave", "uacute", "ucirc", "uuml", "yacute", "thorn", "yuml"
  ]

  private static let named: [String: UInt32] = {
    var table: [String: UInt32] = [
      "amp": 38, "lt": 60, "gt": 62, "quot": 34, "apos": 39, "ndash": 8211, "mdash": 8212, "lsquo": 8216,
      "rsquo": 8217, "sbquo": 8218, "ldquo": 8220, "rdquo": 8221, "bdquo": 8222, "dagger": 8224, "Dagger": 8225,
      "bull": 8226, "hellip": 8230, "permil": 8240, "prime": 8242, "Prime": 8243, "lsaquo": 8249, "rsaquo": 8250,
      "euro": 8364, "trade": 8482, "larr": 8592, "uarr": 8593, "rarr": 8594, "darr": 8595, "harr": 8596,
      "minus": 8722, "ne": 8800, "le": 8804, "ge": 8805, "infin": 8734, "ensp": 8194, "emsp": 8195, "thinsp": 8201,
      "zwnj": 8204, "zwj": 8205, "OElig": 338, "oelig": 339, "Scaron": 352, "scaron": 353, "Yuml": 376,
      "circ": 710, "tilde": 732, "hearts": 9829
    ]
    for (offset, name) in latin1.enumerated() { table[name] = UInt32(160 + offset) }
    return table
  }()

  static func decode(_ s: String) -> String {
    guard s.contains("&") else { return s }
    var out = ""
    out.reserveCapacity(s.utf8.count)
    var i = s.startIndex
    while i < s.endIndex {
      let c = s[i]
      if c == "&", let semicolon = s[i...].prefix(12).firstIndex(of: ";"),
         let scalar = resolve(s[s.index(after: i)..<semicolon]) {
        out.unicodeScalars.append(scalar)
        i = s.index(after: semicolon)
        continue
      }
      out.append(c)
      i = s.index(after: i)
    }
    return out
  }

  private static func resolve(_ body: Substring) -> Unicode.Scalar? {
    if body.hasPrefix("#") {
      let digits = body.dropFirst()
      let value: UInt32?
      if digits.hasPrefix("x") || digits.hasPrefix("X") {
        value = UInt32(digits.dropFirst(), radix: 16)
      } else {
        value = UInt32(digits)
      }
      guard let value, value != 0 else { return nil }
      return Unicode.Scalar(value)
    }
    guard let value = named[String(body)] else { return nil }
    return Unicode.Scalar(value)
  }
}
