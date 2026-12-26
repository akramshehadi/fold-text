import AppKit
import FoldCore
import SwiftUI

private struct SettingsView: View {
  @ObservedObject var preferences: Preferences

  var body: some View {
    Form {
      Toggle("Trackpad ticks while resizing", isOn: $preferences.haptics)
      Stepper("Text size: \(preferences.bodySize) pt", value: $preferences.bodySize, in: Preferences.sizeRange)
      Picker("Typeface", selection: $preferences.typeface) {
        ForEach(Typeface.available, id: \.self) { face in
          Text(face.title).tag(face)
        }
      }
    }
    .formStyle(.grouped)
    .frame(width: 380)
    .fixedSize(horizontal: false, vertical: true)
  }
}

final class SettingsWindowController: NSWindowController {
  convenience init() {
    let host = NSHostingController(rootView: SettingsView(preferences: .shared))
    let window = NSWindow(contentViewController: host)
    window.title = "Settings"
    window.styleMask = [.titled, .closable]
    window.isReleasedWhenClosed = false
    self.init(window: window)
  }

  func present() {
    if window?.isVisible != true { window?.center() }
    showWindow(nil)
    window?.makeKeyAndOrderFront(nil)
  }
}
