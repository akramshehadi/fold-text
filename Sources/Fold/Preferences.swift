import AppKit
import FoldCore

extension Notification.Name {
  static let foldPreferencesChanged = Notification.Name("lab.mia.fold.preferencesChanged")
}

final class Preferences: ObservableObject {
  static let shared = Preferences()
  static let sizeRange = 13...28
  static let defaultSize = 17

  private var store: UserDefaults?
  private var loading = false

  @Published var bodySize: Int = Preferences.defaultSize {
    didSet { changed(oldValue != bodySize, key: "bodySize", value: bodySize) }
  }
  @Published var haptics: Bool = true {
    didSet { changed(oldValue != haptics, key: "haptics", value: haptics) }
  }
  @Published var typeface: Typeface = .newYork {
    didSet { changed(oldValue != typeface, key: "typeface", value: typeface.rawValue) }
  }

  func attach(_ defaults: UserDefaults) {
    loading = true
    store = defaults
    if let size = defaults.object(forKey: "bodySize") as? Int, Preferences.sizeRange.contains(size) { bodySize = size }
    if let value = defaults.object(forKey: "haptics") as? Bool { haptics = value }
    if let raw = defaults.string(forKey: "typeface"), let face = Typeface(rawValue: raw), face.isAvailable { typeface = face }
    loading = false
  }

  var layoutStyle: FoldLayoutStyle {
    FoldLayoutStyle(bodySize: CGFloat(bodySize), typeface: typeface.isAvailable ? typeface : .newYork)
  }

  func biggerText() { bodySize = min(Preferences.sizeRange.upperBound, bodySize + 1) }
  func smallerText() { bodySize = max(Preferences.sizeRange.lowerBound, bodySize - 1) }
  func actualSize() { bodySize = Preferences.defaultSize }

  private func changed(_ didChange: Bool, key: String, value: Any) {
    guard didChange, !loading else { return }
    store?.set(value, forKey: key)
    NotificationCenter.default.post(name: .foldPreferencesChanged, object: self)
  }
}
