import AppKit
import FoldCore
import NaturalLanguage
import UniformTypeIdentifiers

final class AppDelegate: NSObject, NSApplicationDelegate, NSMenuDelegate, NSMenuItemValidation, ReaderHost {
  static let defaultContentSize = CGSize(width: 520, height: 330)

  private let options: LaunchOptions
  private var controllers: [ReaderWindowController] = []
  private var queuedURLs: [URL] = []
  private var didFinishLaunching = false
  private var settings: SettingsWindowController?
  private var snapshotRunner: SnapshotRunner?
  private let recentMenu = NSMenu(title: "Open Recent")
  private let servicesMenu = NSMenu(title: "Services")

  init(options: LaunchOptions) {
    self.options = options
    super.init()
  }

  // MARK: Lifecycle

  func applicationWillFinishLaunching(_ notification: Notification) {
    DispatchQueue.global(qos: .userInitiated).async { NLSentenceEmbedder.warmUp(language: .english) }
    recentMenu.delegate = self
    MainMenu.registerDefaults()
    let main = MainMenu.build(recent: recentMenu, services: servicesMenu)
    MainMenu.editMenu(of: main)?.delegate = self
    NSApp.mainMenu = main
    NSApp.servicesProvider = self
    if options.reduceMotion { Motion.override = true }
    if options.isAutomated { NSApp.setActivationPolicy(.accessory) }
  }

  func applicationDidFinishLaunching(_ notification: Notification) {
    didFinishLaunching = true
    pruneEditMenu()
    if options.isAutomated {
      snapshotRunner = SnapshotRunner(options: options)
      snapshotRunner?.run()
      return
    }
    if let name = options.appearance { NSApp.appearance = NSAppearance(named: name) }
    let defaults = UserDefaults.standard
    if options.reset {
      for key in ["bodySize", "haptics", "typeface", "didLaunch", "lastSource", "lastFrame"] { defaults.removeObject(forKey: key) }
    }
    Preferences.shared.attach(defaults)
    openInitialWindows()
    NSApp.activate()
    // macOS lists a new app's services at login; this makes it look again now.
    NSUpdateDynamicServices()
    DispatchQueue.main.asyncAfter(deadline: .now() + 0.5) { [weak self] in self?.pruneEditMenu() }
  }

  private func pruneEditMenu() {
    if let main = NSApp.mainMenu, let edit = MainMenu.editMenu(of: main) { MainMenu.pruneAutoFill(from: edit) }
  }

  func applicationSupportsSecureRestorableState(_ app: NSApplication) -> Bool { true }

  func applicationShouldTerminateAfterLastWindowClosed(_ sender: NSApplication) -> Bool { false }

  func applicationShouldHandleReopen(_ sender: NSApplication, hasVisibleWindows flag: Bool) -> Bool {
    if !flag { openLastOrEmptyWindow() }
    return false
  }

  func application(_ application: NSApplication, open urls: [URL]) {
    guard didFinishLaunching else {
      queuedURLs += urls
      return
    }
    open(urls)
  }

  func applicationWillTerminate(_ notification: Notification) {
    saveState()
  }

  private func openInitialWindows() {
    let defaults = UserDefaults.standard
    if let url = options.open {
      let controller = makeController(contentSize: options.size ?? AppDelegate.defaultContentSize)
      controller.loadFile(url)
    } else if !queuedURLs.isEmpty {
      let urls = queuedURLs
      queuedURLs = []
      open(urls)
    } else if options.empty {
      makeController(contentSize: options.size ?? AppDelegate.defaultContentSize).showEmpty()
    } else if options.welcome || !defaults.bool(forKey: "didLaunch") {
      defaults.set(true, forKey: "didLaunch")
      makeController(contentSize: options.size ?? AppDelegate.defaultContentSize).openWelcome()
    } else {
      openLastOrEmptyWindow()
    }
  }

  private func openLastOrEmptyWindow() {
    let defaults = UserDefaults.standard
    let frame = defaults.string(forKey: "lastFrame").map(NSRectFromString).flatMap { $0.isEmpty ? nil : $0 }
    let source = defaults.string(forKey: "lastSource") ?? "empty"
    let size = options.size ?? AppDelegate.defaultContentSize
    if source == "welcome" {
      makeController(contentSize: size, restoring: frame).openWelcome()
    } else if source.hasPrefix("file:"), FileManager.default.fileExists(atPath: String(source.dropFirst(5))) {
      makeController(contentSize: size, restoring: frame).loadFile(URL(fileURLWithPath: String(source.dropFirst(5))))
    } else {
      makeController(contentSize: size, restoring: frame).showEmpty()
    }
  }

  // MARK: Windows

  @discardableResult
  private func makeController(contentSize: CGSize, restoring frame: NSRect? = nil) -> ReaderWindowController {
    let controller = ReaderWindowController(contentSize: contentSize)
    controller.host = self
    controllers.append(controller)
    guard let window = controller.window else { return controller }
    if let frame, NSScreen.screens.contains(where: { $0.visibleFrame.intersects(frame) }), frame.width >= 100, frame.height >= 100 {
      window.setFrame(frame, display: false)
    } else if let anchor = frontmostReader(excluding: controller)?.window {
      window.cascadeTopLeft(from: WindowRouting.cascadeTopLeft(after: anchor.frame))
    } else {
      window.center()
    }
    controller.showWindow(nil)
    return controller
  }

  private var readersFrontToBack: [ReaderWindowController] {
    var ordered: [ReaderWindowController] = []
    for window in NSApp.orderedWindows {
      if let reader = window.windowController as? ReaderWindowController, !ordered.contains(where: { $0 === reader }) { ordered.append(reader) }
    }
    for controller in controllers where !ordered.contains(where: { $0 === controller }) { ordered.append(controller) }
    return ordered
  }

  private func frontmostReader(excluding other: ReaderWindowController) -> ReaderWindowController? {
    readersFrontToBack.first { $0 !== other && $0.window?.isVisible == true }
  }

  private var activeController: ReaderWindowController? {
    if let current = NSApp.keyWindow?.windowController as? ReaderWindowController { return current }
    for window in NSApp.orderedWindows {
      if let reader = window.windowController as? ReaderWindowController { return reader }
    }
    return controllers.last
  }

  private func controllerForOpening() -> ReaderWindowController {
    if let current = activeController, current.model.isEmpty { return current }
    if let reusable = controllers.last(where: { $0.model.isEmpty }) { return reusable }
    return makeController(contentSize: AppDelegate.defaultContentSize)
  }

  func open(_ urls: [URL]) {
    for url in urls {
      let controller = controllerForOpening()
      if url.isFileURL {
        controller.loadFile(url)
      } else if let web = PageFetcher.looksLikeWebAddress(url.absoluteString) {
        controller.loadWeb(web)
      } else {
        continue
      }
      controller.window?.makeKeyAndOrderFront(nil)
    }
  }

  func readerDidChange(_ controller: ReaderWindowController) {
    if controller.window?.isKeyWindow == true || controllers.count == 1 { saveState(from: controller) }
  }

  func readerDidClose(_ controller: ReaderWindowController) {
    saveState(from: controller)
    controllers.removeAll { $0 === controller }
  }

  private func saveState(from controller: ReaderWindowController? = nil) {
    guard didFinishLaunching, !options.isAutomated, let controller = controller ?? activeController, let frame = controller.frameForRestoring else { return }
    let defaults = UserDefaults.standard
    switch controller.model.source {
    case .welcome?: defaults.set("welcome", forKey: "lastSource")
    case .file(let url)?: defaults.set("file:" + url.path, forKey: "lastSource")
    default: defaults.set("empty", forKey: "lastSource")
    }
    defaults.set(NSStringFromRect(frame), forKey: "lastFrame")
  }

  // MARK: File menu

  @objc func newWindow(_ sender: Any?) {
    makeController(contentSize: AppDelegate.defaultContentSize).showEmpty()
  }

  @objc func openWelcome(_ sender: Any?) {
    let readers = readersFrontToBack
    let destination = WindowRouting.welcomeDestination(readers: readers.map {
      WindowRouting.Reader(isShowingWelcome: $0.model.source == .welcome, isEmpty: $0.model.isEmpty)
    })
    let controller: ReaderWindowController
    switch destination {
    case .bringToFront(let index):
      controller = readers[index]
    case .reuseEmpty(let index):
      controller = readers[index]
      controller.openWelcome()
    case .newWindow:
      controller = makeController(contentSize: AppDelegate.defaultContentSize)
      controller.openWelcome()
    }
    if controller.window?.isMiniaturized == true { controller.window?.deminiaturize(nil) }
    controller.window?.makeKeyAndOrderFront(nil)
  }

  @objc func openDocument(_ sender: Any?) {
    let panel = NSOpenPanel()
    panel.allowsMultipleSelection = true
    panel.canChooseDirectories = false
    panel.allowedContentTypes = AppDelegate.supportedTypes
    panel.begin { [weak self] response in
      guard response == .OK else { return }
      self?.open(panel.urls)
    }
  }

  private static var supportedTypes: [UTType] {
    var types: [UTType] = [.plainText, .rtf, .rtfd, .html, .pdf, .webArchive]
    for identifier in ["net.daringfireball.markdown", "org.openxmlformats.wordprocessingml.document"] {
      if let type = UTType(identifier) { types.append(type) }
    }
    return types
  }

  @objc func openLocation(_ sender: Any?) {
    let field = NSTextField(frame: NSRect(x: 0, y: 0, width: 340, height: 24))
    field.placeholderString = "https://example.com/article"
    if let string = NSPasteboard.general.string(forType: .string), PageFetcher.looksLikeWebAddress(string) != nil {
      field.stringValue = string.trimmingCharacters(in: .whitespacesAndNewlines)
    }
    let alert = NSAlert()
    alert.messageText = "Open Location"
    alert.informativeText = "Enter the address of a web page to read."
    alert.accessoryView = field
    alert.addButton(withTitle: "Open")
    alert.addButton(withTitle: "Cancel")
    alert.window.initialFirstResponder = field
    guard alert.runModal() == .alertFirstButtonReturn else { return }
    let text = field.stringValue.trimmingCharacters(in: .whitespacesAndNewlines)
    guard !text.isEmpty else { return }
    guard let url = PageFetcher.webURL(from: text) else {
      let failure = NSAlert()
      failure.messageText = "That does not look like a web address."
      failure.informativeText = "Try something like example.com/article."
      failure.runModal()
      return
    }
    open([url])
  }

  @objc func openRecent(_ sender: NSMenuItem) {
    guard let url = sender.representedObject as? URL else { return }
    open([url])
  }

  @objc func clearRecents(_ sender: Any?) {
    NSDocumentController.shared.clearRecentDocuments(nil)
  }

  func menuNeedsUpdate(_ menu: NSMenu) {
    if menu.title == "Edit" {
      MainMenu.pruneAutoFill(from: menu)
      return
    }
    guard menu === recentMenu else { return }
    menu.removeAllItems()
    let urls = NSDocumentController.shared.recentDocumentURLs
    for url in urls {
      let item = NSMenuItem(title: url.lastPathComponent, action: #selector(openRecent(_:)), keyEquivalent: "")
      item.target = self
      item.representedObject = url
      item.toolTip = url.path
      menu.addItem(item)
    }
    if !urls.isEmpty { menu.addItem(.separator()) }
    let clear = NSMenuItem(title: "Clear Menu", action: #selector(clearRecents(_:)), keyEquivalent: "")
    clear.target = self
    clear.isEnabled = !urls.isEmpty
    menu.addItem(clear)
  }

  // MARK: App menu and View menu

  @objc func showAbout(_ sender: Any?) {
    let credits = NSAttributedString(string: "A reader whose window size is its level of detail.", attributes: [
      .font: NSFont.systemFont(ofSize: 11),
      .foregroundColor: NSColor.secondaryLabelColor
    ])
    NSApp.orderFrontStandardAboutPanel(options: [.credits: credits])
  }

  @objc func showSettings(_ sender: Any?) {
    if settings == nil { settings = SettingsWindowController() }
    settings?.present()
  }

  @objc func biggerText(_ sender: Any?) { Preferences.shared.biggerText() }
  @objc func smallerText(_ sender: Any?) { Preferences.shared.smallerText() }
  @objc func actualSize(_ sender: Any?) { Preferences.shared.actualSize() }

  func validateMenuItem(_ item: NSMenuItem) -> Bool {
    switch item.action {
    case #selector(biggerText(_:)): return Preferences.shared.bodySize < Preferences.sizeRange.upperBound
    case #selector(smallerText(_:)): return Preferences.shared.bodySize > Preferences.sizeRange.lowerBound
    case #selector(actualSize(_:)): return Preferences.shared.bodySize != Preferences.defaultSize
    default:
      if let action = item.action, let reader = activeController, reader.responds(to: action) {
        return reader.validateMenuItem(item)
      }
      return true
    }
  }

  // Menu commands still reach a reader when Fold is in the background and has no main window.
  override func responds(to selector: Selector!) -> Bool {
    if super.responds(to: selector) { return true }
    guard let selector, AppDelegate.readerCommands.contains(selector) else { return false }
    return activeController != nil
  }

  override func forwardingTarget(for selector: Selector!) -> Any? {
    if let selector, AppDelegate.readerCommands.contains(selector) { return activeController }
    return super.forwardingTarget(for: selector)
  }

  static let readerCommands: Set<Selector> = [
    #selector(ReaderWindowController.undo(_:)), #selector(ReaderWindowController.redo(_:)),
    #selector(ReaderWindowController.refoldEverything(_:)), #selector(ReaderWindowController.unfoldStep(_:)),
    #selector(ReaderWindowController.foldStep(_:)), #selector(ReaderWindowController.showOneSentence(_:)),
    #selector(ReaderWindowController.showGist(_:)), #selector(ReaderWindowController.showEverything(_:)),
    #selector(ReaderWindowController.copy(_:)), #selector(ReaderWindowController.copyEverything(_:)),
    #selector(ReaderWindowController.paste(_:)), #selector(ReaderWindowController.exportVisibleText(_:)),
    #selector(ReaderWindowController.nextPage(_:)), #selector(ReaderWindowController.previousPage(_:)),
  ]

  // MARK: Services

  @objc func foldSelection(_ pasteboard: NSPasteboard, userData: String, error: AutoreleasingUnsafeMutablePointer<NSString>) {
    guard let text = pasteboard.string(forType: .string), !text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else {
      error.pointee = "Fold needs some selected text to read."
      return
    }
    let controller = makeController(contentSize: AppDelegate.defaultContentSize)
    controller.showText(text, undoAs: nil)
    controller.window?.makeKeyAndOrderFront(nil)
    NSApp.activate()
  }
}
