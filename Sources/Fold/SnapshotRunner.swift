import AppKit
import FoldCore

final class SnapshotRunner {
  private let options: LaunchOptions
  private let model = ReaderModel()
  private let view: FoldView
  private let window: NSWindow
  private var clockTime: CFTimeInterval = 1

  init(options: LaunchOptions) {
    self.options = options
    let size = options.size ?? options.from
    view = FoldView(model: model, frame: NSRect(origin: .zero, size: size))
    window = NSWindow(contentRect: NSRect(origin: .zero, size: size), styleMask: [.borderless], backing: .buffered, defer: true)
    window.isReleasedWhenClosed = false
    window.contentView = view
    view.appearance = NSAppearance(named: options.appearance ?? .aqua)
    view.usesInjectedClock = true
    view.clock = { [unowned self] in clockTime }
  }

  func run() {
    resize(options.framesDirectory == nil ? (options.size ?? CGSize(width: 620, height: 560)) : options.from)
    model.onSettled = { [weak self] in self?.settledOnce() }
    load()
    DispatchQueue.main.asyncAfter(deadline: .now() + 45) { [weak self] in
      guard let self, !self.scheduled else { return }
      self.scheduled = true
      self.finish()
    }
  }

  private func finish() {
    if options.dump != nil {
      dumpRanking()
    } else if options.framesDirectory != nil {
      renderFrames()
    } else {
      renderSnapshot()
    }
  }

  private func load() {
    if let url = options.open {
      do {
        let document = try TextImporter.load(url: url)
        model.show(document, title: nil, source: .file(url))
      } catch {
        model.fail(error, source: .file(url))
      }
    } else if options.empty {
      model.clear()
    } else if let url = Bundle.main.url(forResource: "Welcome", withExtension: "txt"), let document = try? TextImporter.load(url: url) {
      model.show(document, title: ReaderWindowController.welcomeTitle, source: .welcome)
    } else {
      model.fail(message: "The welcome text is missing.", suggestion: "Reinstall Fold to get it back.")
    }
    if model.isSettled { settledOnce() }
  }

  private var scheduled = false

  private func settledOnce() {
    guard model.isSettled, !scheduled else { return }
    scheduled = true
    DispatchQueue.main.async { [self] in finish() }
  }

  private func resize(_ size: CGSize) {
    window.setContentSize(size)
    window.setFrame(NSRect(origin: .zero, size: window.frameRect(forContentRect: NSRect(origin: .zero, size: size)).size), display: false)
    view.layoutSubtreeIfNeeded()
    if view.bounds.size != size {
      window.contentView = NSView()
      view.setFrameSize(size)
    }
  }

  private var stateName: String {
    switch model.state {
    case .empty: return "empty"
    case .fetching: return "fetching"
    case .reading: return "reading"
    case .failed: return "failed"
    }
  }

  private func write(_ data: Data?, to url: URL) {
    guard let data else {
      FileHandle.standardError.write(Data("could not render a PNG\n".utf8))
      exit(1)
    }
    do {
      try FileManager.default.createDirectory(at: url.deletingLastPathComponent(), withIntermediateDirectories: true)
      try data.write(to: url)
    } catch {
      FileHandle.standardError.write(Data("could not write \(url.path): \(error.localizedDescription)\n".utf8))
      exit(1)
    }
  }

  private func dumpRanking() {
    guard let k = options.dump, let document = model.document, let fold = model.fold else {
      FileHandle.standardError.write(Data("nothing to dump: no text was loaded\n".utf8))
      exit(1)
    }
    let ranks = Dictionary(uniqueKeysWithValues: fold.ranking.order.enumerated().map { ($1, $0 + 1) })
    var lines = ""
    for index in fold.visible(k) {
      lines += "\(ranks[index] ?? 0)\t\(document.sentences[index].text)\n"
    }
    FileHandle.standardOutput.write(Data(lines.utf8))
    exit(0)
  }

  private func renderSnapshot() {
    guard let output = options.snapshot else { return }
    if let page = options.page { view.showPage(number: page) }
    _ = view.currentLayout()
    if options.fresh, let layout = view.layout, let fold = model.fold {
      let visible = Set(layout.visible)
      let ranked = fold.ranking.order.filter { visible.contains($0) }
      view.markFresh(Array(ranked.prefix(max(1, ranked.count / 3))), at: clockTime - 0.2)
    }
    write(view.pngData(scale: 2), to: output)
    let layout = view.layout
    let json = String(format: "{\"k\":%d,\"n\":%d,\"columns\":%d,\"fontSize\":%.1f,\"layoutMs\":%.2f,\"state\":\"%@\",\"rankingReady\":%@,\"page\":%d,\"pages\":%d}",
                      layout?.k ?? 0, model.document?.sentences.count ?? 0, layout?.columnCount ?? 0,
                      Double(layout?.fontSize ?? 0), view.lastLayoutMs, stateName, model.rankingReady ? "true" : "false",
                      view.pageState?.number ?? 0, view.pageState?.count ?? 0)
    print(json)
    exit(0)
  }

  private func renderFrames() {
    guard let directory = options.framesDirectory else { return }
    let count = options.count
    for i in 0..<count {
      let t = count == 1 ? 1 : CGFloat(i) / CGFloat(count - 1)
      let size = CGSize(width: (options.from.width + (options.to.width - options.from.width) * t).rounded(),
                        height: (options.from.height + (options.to.height - options.from.height) * t).rounded())
      resize(size)
      clockTime += 1.0 / 60
      let start = DispatchTime.now().uptimeNanoseconds
      _ = view.currentLayout()
      let ms = Double(DispatchTime.now().uptimeNanoseconds - start) / 1_000_000
      let name = String(format: "frame_%03d.png", i)
      write(view.pngData(scale: 1), to: directory.appendingPathComponent(name))
      print(String(format: "{\"frame\":%d,\"width\":%.0f,\"height\":%.0f,\"k\":%d,\"layoutMs\":%.2f}", i, size.width, size.height, view.layout?.k ?? 0, ms))
    }
    exit(0)
  }
}
