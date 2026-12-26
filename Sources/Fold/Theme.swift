import AppKit
import FoldCore

struct Palette {
  let isDark: Bool
  let paper: NSColor
  let ink: NSColor
  let chrome: NSColor
  let vermilion: NSColor

  init(appearance: NSAppearance) {
    isDark = Palette.isDark(appearance)
    paper = Palette.paperColor(dark: isDark)
    ink = Palette.hex(isDark ? 0xEDE6D6 : 0x1E1A15)
    vermilion = Palette.hex(isDark ? 0xF0603F : 0xD4432A)
    let contrast = NSWorkspace.shared.accessibilityDisplayShouldIncreaseContrast
    chrome = ink.withAlphaComponent(contrast ? 0.70 : 0.42)
  }

  static func isDark(_ appearance: NSAppearance) -> Bool {
    appearance.bestMatch(from: [.aqua, .darkAqua]) == .darkAqua
  }

  static func hex(_ value: UInt32) -> NSColor {
    NSColor(srgbRed: CGFloat((value >> 16) & 255) / 255, green: CGFloat((value >> 8) & 255) / 255, blue: CGFloat(value & 255) / 255, alpha: 1)
  }

  static func paperColor(dark: Bool) -> NSColor { hex(dark ? 0x1A1714 : 0xF3EDE0) }

  static let dynamicPaper = NSColor(name: nil) { appearance in paperColor(dark: isDark(appearance)) }

  static func blend(_ from: NSColor, _ to: NSColor, _ t: CGFloat) -> NSColor {
    let a = from.usingColorSpace(.sRGB) ?? from
    let b = to.usingColorSpace(.sRGB) ?? to
    let u = max(0, min(1, t))
    return NSColor(srgbRed: a.redComponent + (b.redComponent - a.redComponent) * u,
                   green: a.greenComponent + (b.greenComponent - a.greenComponent) * u,
                   blue: a.blueComponent + (b.blueComponent - a.blueComponent) * u, alpha: 1)
  }
}

enum Chrome {
  static let baseSize: CGFloat = 10
  static let tracking: CGFloat = 0.8

  static func attributes(color: NSColor, scale: CGFloat = 1) -> [NSAttributedString.Key: Any] {
    [.font: NSFont.monospacedSystemFont(ofSize: baseSize * scale, weight: .medium), .foregroundColor: color, .kern: tracking * scale]
  }
}
