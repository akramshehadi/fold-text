import AppKit
import FoldCore

final class AppDelegate: NSObject, NSApplicationDelegate {
  private var window: NSWindow?

  func applicationDidFinishLaunching(_ notification: Notification) {
    installMenu()
    let size = NSSize(width: 720, height: 560)
    let window = NSWindow(
      contentRect: NSRect(origin: NSPoint(x: 200, y: 200), size: size),
      styleMask: [.titled, .closable, .resizable, .miniaturizable, .fullSizeContentView],
      backing: .buffered,
      defer: false
    )
    window.titlebarAppearsTransparent = true
    window.titleVisibility = .hidden
    window.title = "Fold"
    window.minSize = NSSize(width: 260, height: 150)
    window.isReleasedWhenClosed = false
    let view = FoldView(frame: window.contentLayoutRect)
    window.contentView = view
    view.load(Self.welcome())
    window.center()
    window.makeKeyAndOrderFront(nil)
    NSApp.activate(ignoringOtherApps: true)
    self.window = window
  }

  func applicationShouldTerminateAfterLastWindowClosed(_ sender: NSApplication) -> Bool { true }

  private static func welcome() -> Document {
    guard let url = Bundle.main.url(forResource: "Welcome", withExtension: "txt"),
          let document = try? TextImporter.load(url: url) else {
      return Document(text: "Fold could not find its welcome text.")
    }
    return document
  }

  private func installMenu() {
    let main = NSMenu()
    let appItem = NSMenuItem()
    main.addItem(appItem)
    let appMenu = NSMenu()
    appMenu.addItem(withTitle: "About Fold", action: #selector(NSApplication.orderFrontStandardAboutPanel(_:)), keyEquivalent: "")
    appMenu.addItem(.separator())
    appMenu.addItem(withTitle: "Hide Fold", action: #selector(NSApplication.hide(_:)), keyEquivalent: "h")
    appMenu.addItem(.separator())
    appMenu.addItem(withTitle: "Quit Fold", action: #selector(NSApplication.terminate(_:)), keyEquivalent: "q")
    appItem.submenu = appMenu
    NSApp.mainMenu = main
  }
}
