import AppKit

enum WindowRouting {
  struct Reader: Equatable {
    var isShowingWelcome: Bool
    var isEmpty: Bool
  }

  enum Destination: Equatable {
    case bringToFront(Int)
    case reuseEmpty(Int)
    case newWindow
  }

  static let cascadeStep: CGFloat = 26

  /// Where the welcome text goes. `readers` runs front to back, so a welcome window that is already open wins
  /// over an empty one, and the frontmost of either is chosen.
  static func welcomeDestination(readers: [Reader]) -> Destination {
    if let shown = readers.firstIndex(where: \.isShowingWelcome) { return .bringToFront(shown) }
    if let empty = readers.firstIndex(where: \.isEmpty) { return .reuseEmpty(empty) }
    return .newWindow
  }

  /// The top left corner for a window opened over `anchor`: down and to the right, so the two never coincide.
  static func cascadeTopLeft(after anchor: NSRect) -> NSPoint {
    NSPoint(x: anchor.minX + cascadeStep, y: anchor.maxY - cascadeStep)
  }
}
