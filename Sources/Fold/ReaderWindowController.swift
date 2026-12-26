import AppKit
import FoldCore
import UniformTypeIdentifiers

protocol ReaderHost: AnyObject {
  func readerDidChange(_ controller: ReaderWindowController)
  func readerDidClose(_ controller: ReaderWindowController)
}

final class ReaderWindowController: NSWindowController, NSWindowDelegate, NSMenuItemValidation, FoldViewDelegate {
  static let welcomeTitle = "Stretchtext, at last"

  let model = ReaderModel()
  let foldView: FoldView
  weak var host: ReaderHost?

  private let history = UndoManager()
  private var spring: WindowSpring!
  private var fetchTask: URLSessionTask?
  private var loadToken = 0
  private let plannerEngine = FoldLayoutEngine()
  private var plannerDocumentID = -1
  private var sizeBeforeLiveResize: CGSize?

  init(contentSize: NSSize) {
    let window = NSWindow(contentRect: NSRect(origin: .zero, size: contentSize),
                          styleMask: [.titled, .closable, .miniaturizable, .resizable, .fullSizeContentView],
                          backing: .buffered, defer: true)
    window.titlebarAppearsTransparent = true
    window.titleVisibility = .hidden
    window.backgroundColor = Palette.dynamicPaper
    window.contentMinSize = FoldLayoutMetrics.minWindow
    window.isReleasedWhenClosed = false
    window.tabbingMode = .disallowed
    window.collectionBehavior = [.fullScreenPrimary]
    window.title = "Fold"
    foldView = FoldView(model: model, frame: NSRect(origin: .zero, size: contentSize))
    window.contentView = foldView
    super.init(window: window)
    window.delegate = self
    window.setFrameAutosaveName("")
    foldView.delegate = self
    spring = WindowSpring(window: window)
    model.onChange = { [weak self] in self?.modelChanged() }
    model.onProgress = { [weak self] in self?.foldView.needsDisplay = true }
    NotificationCenter.default.addObserver(forName: .foldPreferencesChanged, object: nil, queue: .main) { [weak self] _ in
      self?.foldView.needsDisplay = true
    }
  }

  @available(*, unavailable)
  required init?(coder: NSCoder) { fatalError("init(coder:) is not used") }

  deinit { NotificationCenter.default.removeObserver(self) }

  private var windowChrome: CGSize {
    guard let window else { return .zero }
    return CGSize(width: window.frame.width - foldView.bounds.width, height: window.frame.height - foldView.bounds.height)
  }

  var contentSize: CGSize { foldView.bounds.size }

  func setContentSize(_ size: CGSize) {
    guard let window else { return }
    let chrome = windowChrome
    var frame = window.frame
    let height = size.height + chrome.height
    frame.origin.y += frame.height - height
    frame.size = CGSize(width: size.width + chrome.width, height: height)
    window.setFrame(frame, display: false)
  }

  private func modelChanged() {
    window?.title = model.title ?? "Fold"
    if case .file(let url)? = model.source { window?.representedURL = url } else { window?.representedURL = nil }
    foldView.contentChanged()
    host?.readerDidChange(self)
  }

  // MARK: Loading

  func showEmpty() {
    cancelLoads()
    model.clear()
  }

  func openWelcome() {
    guard let url = Bundle.main.url(forResource: "Welcome", withExtension: "txt") else {
      model.fail(message: "The welcome text is missing.", suggestion: "Reinstall Fold to get it back.")
      return
    }
    loadFile(url, title: ReaderWindowController.welcomeTitle, source: .welcome, undoAs: nil)
  }

  func loadFile(_ url: URL, title: String? = nil, source: ReaderSource? = nil, undoAs actionName: String? = nil) {
    cancelLoads()
    let token = loadToken
    let previous = model.content
    let origin = source ?? .file(url)
    model.beginPending()
    DispatchQueue.global(qos: .userInitiated).async { [weak self] in
      let result = Result { try TextImporter.load(url: url) }
      DispatchQueue.main.async {
        guard let self else { return }
        defer { self.model.endPending() }
        guard token == self.loadToken else { return }
        switch result {
        case .success(let document):
          self.model.show(document, title: title, source: origin)
          if let actionName { self.commitUndo(previous, actionName: actionName) }
          if case .file = origin { NSDocumentController.shared.noteNewRecentDocumentURL(url) }
        case .failure(let error):
          self.model.fail(error, source: origin)
        }
      }
    }
  }

  func loadWeb(_ requested: URL, undoAs actionName: String? = nil) {
    cancelLoads()
    let address = PageFetcher.secure(requested)
    let url = address.url
    let token = loadToken
    let previous = model.content
    let host = url.host ?? url.absoluteString
    model.beginPending()
    model.fetching(host: host, source: .web(url))
    fetchTask = PageFetcher.fetch(address) { [weak self] result in
      DispatchQueue.main.async {
        guard let self else { return }
        defer { self.model.endPending() }
        guard token == self.loadToken else { return }
        self.fetchTask = nil
        switch result {
        case .success(let document):
          self.model.show(document, title: document.title ?? host, source: .web(url))
          if let actionName { self.commitUndo(previous, actionName: actionName) }
        case .failure(let failure):
          self.model.fail(message: failure.message, suggestion: failure.suggestion, source: .web(url))
        }
      }
    }
  }

  func showText(_ text: String, undoAs actionName: String?) {
    let document = TextImporter.document(fromPasted: text)
    guard !document.sentences.isEmpty else { return }
    cancelLoads()
    let previous = model.content
    model.show(document, title: document.title, source: .text)
    if let actionName { commitUndo(previous, actionName: actionName) }
  }

  private func cancelLoads() {
    loadToken += 1
    fetchTask?.cancel()
    fetchTask = nil
  }

  func ingest(_ pasteboard: NSPasteboard, undoAs actionName: String?) -> Bool {
    let fileOnly: [NSPasteboard.ReadingOptionKey: Any] = [.urlReadingFileURLsOnly: true]
    if let files = pasteboard.readObjects(forClasses: [NSURL.self], options: fileOnly) as? [URL], let file = files.first {
      loadFile(file, undoAs: actionName)
      return true
    }
    let string = pasteboard.string(forType: .string)
    if let string, let web = PageFetcher.looksLikeWebAddress(string) {
      loadWeb(web, undoAs: actionName)
      return true
    }
    if let links = pasteboard.readObjects(forClasses: [NSURL.self], options: nil) as? [URL],
       let link = links.first(where: { !$0.isFileURL && ($0.scheme == "http" || $0.scheme == "https") }) {
      loadWeb(link, undoAs: actionName)
      return true
    }
    if let string, !string.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
      showText(string, undoAs: actionName)
      return model.document != nil
    }
    return false
  }

  static func canIngest(_ pasteboard: NSPasteboard) -> Bool {
    pasteboard.canReadObject(forClasses: [NSURL.self, NSString.self], options: nil)
  }

  // MARK: Undo

  private func commitUndo(_ previous: ReaderModel.Content, actionName: String) {
    history.registerUndo(withTarget: self) { $0.swapContent(to: previous, actionName: actionName) }
    history.setActionName(actionName)
  }

  private func swapContent(to content: ReaderModel.Content, actionName: String) {
    let current = model.content
    history.registerUndo(withTarget: self) { $0.swapContent(to: current, actionName: actionName) }
    history.setActionName(actionName)
    cancelLoads()
    model.restore(content)
  }

  private func setPinned(_ pins: Set<Int>, actionName: String, restoring frame: NSRect? = nil) {
    let previous = model.pinned
    guard previous != pins else { return }
    let frameBefore = spring.isActive ? spring.targetFrame : window?.frame
    history.registerUndo(withTarget: self) { $0.setPinned(previous, actionName: actionName, restoring: frameBefore) }
    history.setActionName(actionName)
    model.pinned = pins
    if let frame, window?.styleMask.contains(.fullScreen) == false { spring.animate(to: frame) }
  }

  func windowWillReturnUndoManager(_ window: NSWindow) -> UndoManager? { history }

  @objc func undo(_ sender: Any?) { history.undo() }
  @objc func redo(_ sender: Any?) { history.redo() }

  // MARK: Folding

  func foldView(_ view: FoldView, unfold run: HiddenRun) {
    guard let before = view.currentLayout()?.k else { return }
    setPinned(model.pinned.union(run.range), actionName: "Unfold")
    growWindow(toShow: before + run.count)
  }

  func foldView(_ view: FoldView, canAcceptDrop pasteboard: NSPasteboard) -> Bool {
    ReaderWindowController.canIngest(pasteboard)
  }

  func foldView(_ view: FoldView, acceptDrop pasteboard: NSPasteboard) -> Bool {
    ingest(pasteboard, undoAs: "Drop")
  }

  @objc func refoldEverything(_ sender: Any?) {
    foldView.leavePaging()
    setPinned([], actionName: "Fold Everything Back")
  }

  private func planner() -> WindowPlanner? {
    guard let document = model.document, let fold = model.fold, let window else { return nil }
    if plannerDocumentID != model.documentID {
      plannerEngine.setDocument(document.sentences)
      plannerDocumentID = model.documentID
    }
    var style = Preferences.shared.layoutStyle
    style.maxColumns = foldView.maxColumns
    let visible = (window.screen ?? NSScreen.main)?.visibleFrame.size ?? CGSize(width: 1440, height: 900)
    let chrome = windowChrome
    let bounds = window.styleMask.contains(.fullScreen)
      ? contentSize
      : CGSize(width: visible.width - chrome.width, height: visible.height - chrome.height)
    return WindowPlanner(engine: plannerEngine, fold: fold, style: style, bounds: bounds)
  }

  private func present(_ plan: WindowPlanner.Everything) {
    switch plan {
    case .fits(let size):
      foldView.leavePaging()
      move(toContent: size)
    case .pages(let size):
      move(toContent: size)
      foldView.enterPaging()
    }
  }

  private func move(toContent size: CGSize) {
    guard let window else { return }
    if window.styleMask.contains(.fullScreen) { return }
    let visible = (window.screen ?? NSScreen.main)?.visibleFrame ?? NSRect(x: 0, y: 0, width: 1440, height: 900)
    let chrome = windowChrome
    let base = spring.isActive ? spring.targetFrame : window.frame
    let total = CGSize(width: size.width + chrome.width, height: size.height + chrome.height)
    let frame = WindowGeometry.frame(contentSize: total, anchoredTopLeftOf: base, within: visible)
    spring.animate(to: frame)
  }

  private func growWindow(toShow target: Int) {
    guard let planner = planner() else { return }
    let size = spring.isActive ? CGSize(width: spring.targetFrame.width - windowChrome.width, height: spring.targetFrame.height - windowChrome.height) : contentSize
    let grown = planner.growing(to: target, from: size)
    move(toContent: CGSize(width: max(size.width, grown.width), height: max(size.height, grown.height)))
  }

  private var currentK: Int { foldView.currentLayout()?.k ?? 0 }

  @objc func unfoldStep(_ sender: Any?) {
    guard let n = model.document?.sentences.count, let planner = planner(), foldView.pageState == nil else { return }
    let k = currentK
    let target = min(n, max(k + 1, Int((Double(k) * 1.5).rounded(.up))))
    if target >= n {
      present(planner.everything(startingAt: contentSize.width, atLeast: contentSize.height))
    } else {
      move(toContent: planner.growing(to: target, from: contentSize))
    }
  }

  @objc func foldStep(_ sender: Any?) {
    foldView.leavePaging()
    guard let planner = planner() else { return }
    let k = currentK
    let target = max(1, min(k - 1, Int((Double(k) / 1.5).rounded(.down))))
    move(toContent: planner.shrinking(to: target, from: contentSize))
  }

  @objc func showOneSentence(_ sender: Any?) {
    foldView.leavePaging()
    guard let planner = planner() else { return }
    move(toContent: planner.oneSentence())
  }

  @objc func showGist(_ sender: Any?) {
    foldView.leavePaging()
    guard let n = model.document?.sentences.count, let planner = planner() else { return }
    let target = min(n, max(3, min(12, Int((Double(n) * 0.12).rounded()))))
    move(toContent: planner.exactly(target, startingAt: 620))
  }

  @objc func showEverything(_ sender: Any?) {
    guard let planner = planner() else { return }
    present(planner.everything(startingAt: contentSize.width, atLeast: FoldLayoutMetrics.minWindow.height))
  }

  @objc func nextPage(_ sender: Any?) { foldView.turnPage(.next) }
  @objc func previousPage(_ sender: Any?) { foldView.turnPage(.previous) }

  // MARK: Output

  @objc func copy(_ sender: Any?) {
    guard let document = model.document, let layout = foldView.currentLayout() else { return }
    if let selected = foldView.selectedText {
      NSPasteboard.general.clearContents()
      NSPasteboard.general.setString(selected, forType: .string)
      foldView.flash("copied the selection")
      return
    }
    write(FoldText.plain(document.sentences, indices: layout.visible), count: layout.visible.count)
  }

  @objc func copyEverything(_ sender: Any?) {
    guard let document = model.document else { return }
    let all = Array(0..<document.sentences.count)
    write(FoldText.plain(document.sentences, indices: all), count: all.count)
  }

  private func write(_ text: String, count: Int) {
    let pasteboard = NSPasteboard.general
    pasteboard.clearContents()
    pasteboard.setString(text, forType: .string)
    foldView.flash("copied \(count) \(count == 1 ? "sentence" : "sentences")")
  }

  @objc func paste(_ sender: Any?) {
    _ = ingest(NSPasteboard.general, undoAs: "Paste")
  }

  @objc func exportVisibleText(_ sender: Any?) {
    guard let window, let document = model.document, let layout = foldView.currentLayout() else { return }
    let text = FoldText.plain(document.sentences, indices: layout.visible) + "\n"
    let panel = NSSavePanel()
    panel.allowedContentTypes = [.plainText]
    panel.canCreateDirectories = true
    let name = (model.title ?? "Fold").replacingOccurrences(of: "/", with: "-").replacingOccurrences(of: ":", with: "-")
    panel.nameFieldStringValue = name + ".txt"
    panel.beginSheetModal(for: window) { response in
      guard response == .OK, let url = panel.url else { return }
      do {
        try text.write(to: url, atomically: true, encoding: .utf8)
      } catch {
        let alert = NSAlert(error: error)
        alert.beginSheetModal(for: window)
      }
    }
  }

  // MARK: Validation

  func validateMenuItem(_ item: NSMenuItem) -> Bool {
    let hasDocument = model.document != nil
    switch item.action {
    case #selector(copy(_:)), #selector(copyEverything(_:)), #selector(exportVisibleText(_:)),
         #selector(showOneSentence(_:)), #selector(showGist(_:)), #selector(showEverything(_:)):
      return hasDocument
    case #selector(unfoldStep(_:)):
      guard let n = model.document?.sentences.count else { return false }
      return foldView.pageState == nil && currentK < n
    case #selector(foldStep(_:)):
      return hasDocument && (foldView.pageState != nil || currentK > 1)
    case #selector(refoldEverything(_:)):
      return !model.pinned.isEmpty || foldView.pageState != nil
    case #selector(nextPage(_:)), #selector(previousPage(_:)):
      return foldView.pageState != nil
    case #selector(paste(_:)):
      return ReaderWindowController.canIngest(NSPasteboard.general)
    case #selector(undo(_:)):
      item.title = history.canUndo ? "Undo \(history.undoActionName)" : "Undo"
      return history.canUndo
    case #selector(redo(_:)):
      item.title = history.canRedo ? "Redo \(history.redoActionName)" : "Redo"
      return history.canRedo
    default:
      return true
    }
  }

  // MARK: Window delegate

  func windowWillStartLiveResize(_ notification: Notification) {
    spring.cancel()
    sizeBeforeLiveResize = contentSize
  }

  func windowWillMove(_ notification: Notification) {
    spring.cancel()
  }

  func windowDidMove(_ notification: Notification) {
    host?.readerDidChange(self)
  }

  func windowDidEndLiveResize(_ notification: Notification) {
    if let before = sizeBeforeLiveResize, contentSize.width < before.width - 0.5 || contentSize.height < before.height - 0.5 {
      foldView.leavePaging()
    }
    sizeBeforeLiveResize = nil
    host?.readerDidChange(self)
  }

  /// The frame to come back to on the next launch. A full screen window remembers the frame it left.
  var frameForRestoring: NSRect? {
    guard let window else { return nil }
    return WindowGeometry.frameToRemember(current: window.frame, isFullScreen: window.styleMask.contains(.fullScreen), beforeFullScreen: frameBeforeFullScreen)
  }
  private var frameBeforeFullScreen: NSRect?

  func windowWillEnterFullScreen(_ notification: Notification) {
    frameBeforeFullScreen = spring.isActive ? spring.targetFrame : window?.frame
  }
  func windowDidEnterFullScreen(_ notification: Notification) { foldView.needsDisplay = true }
  func windowDidExitFullScreen(_ notification: Notification) {
    frameBeforeFullScreen = nil
    foldView.needsDisplay = true
  }

  func windowWillClose(_ notification: Notification) {
    spring.cancel()
    cancelLoads()
    model.onChange = nil
    model.onProgress = nil
    host?.readerDidClose(self)
  }
}
