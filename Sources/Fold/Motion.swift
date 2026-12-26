import AppKit

/// The one place that answers whether animation is wanted, so a launch option and tests can stand in for the system switch.
enum Motion {
  static var override: Bool?
  static var isReduced: Bool { override ?? NSWorkspace.shared.accessibilityDisplayShouldReduceMotion }
}
