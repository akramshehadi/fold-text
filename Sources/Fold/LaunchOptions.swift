import AppKit

struct LaunchOptions {
  var open: URL?
  var empty = false
  var welcome = false
  var size: CGSize?
  var appearance: NSAppearance.Name?
  var reset = false
  var snapshot: URL?
  var fresh = false
  var framesDirectory: URL?
  var from = CGSize(width: 300, height: 180)
  var to = CGSize(width: 1300, height: 820)
  var count = 30
  var dump: Int?
  var page: Int?
  var reduceMotion = false

  var isAutomated: Bool { snapshot != nil || framesDirectory != nil || dump != nil }

  init(arguments: [String]) {
    var i = 1
    func value() -> String? {
      i += 1
      return i < arguments.count ? arguments[i] : nil
    }
    func size(_ text: String?) -> CGSize? {
      guard let parts = text?.lowercased().split(separator: "x"), parts.count == 2,
            let w = Double(parts[0]), let h = Double(parts[1]) else { return nil }
      return CGSize(width: w, height: h)
    }
    func url(_ text: String?) -> URL? {
      guard let text else { return nil }
      return URL(fileURLWithPath: (text as NSString).expandingTildeInPath)
    }
    while i < arguments.count {
      switch arguments[i] {
      case "--open": open = url(value())
      case "--empty": empty = true
      case "--welcome": welcome = true
      case "--size": self.size = size(value())
      case "--appearance":
        switch value() {
        case "dark": appearance = .darkAqua
        case "light": appearance = .aqua
        default: break
        }
      case "--reset": reset = true
      case "--reduce-motion": reduceMotion = true
      case "--snapshot": snapshot = url(value())
      case "--fresh": fresh = true
      case "--frames": framesDirectory = url(value())
      case "--from": from = size(value()) ?? from
      case "--to": to = size(value()) ?? to
      case "--count": count = max(1, Int(value() ?? "") ?? count)
      case "--dump": dump = Int(value() ?? "").map { max(1, $0) }
      case "--page": page = Int(value() ?? "").map { max(1, $0) }
      default: break
      }
      i += 1
    }
  }
}
