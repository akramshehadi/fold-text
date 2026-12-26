import Foundation
import FoldCore
import NaturalLanguage

enum ReaderSource: Equatable {
  case file(URL)
  case web(URL)
  case welcome
  case text
}

final class ReaderModel {
  enum State {
    case empty
    case fetching(host: String)
    case reading(Document, Fold, rankingReady: Bool)
    case failed(message: String, suggestion: String)
  }

  struct Content {
    fileprivate let state: State
    let title: String?
    let source: ReaderSource?
  }

  private(set) var state: State = .empty
  private(set) var title: String?
  private(set) var source: ReaderSource?
  private(set) var documentID = 0
  private(set) var rankingRevision = 0
  private(set) var pending = 0
  private(set) var rankingProgress = 0.0

  var onChange: (() -> Void)?
  var onProgress: (() -> Void)?
  var onSettled: (() -> Void)?

  typealias RankingJob = (Document, @escaping (Double) -> Void) -> Ranking

  private let rankingJob: RankingJob
  private var rankingGeneration = 0

  init(rankingJob: @escaping RankingJob = ReaderModel.deviceRanking) {
    self.rankingJob = rankingJob
  }

  static func deviceRanking(_ document: Document, progress: @escaping (Double) -> Void) -> Ranking {
    Ranker.rank(document, embedder: NLSentenceEmbedder(language: document.language ?? .english), progress: progress)
  }

  var document: Document? {
    if case .reading(let document, _, _) = state { return document }
    return nil
  }

  var fold: Fold? {
    if case .reading(_, let fold, _) = state { return fold }
    return nil
  }

  var rankingReady: Bool {
    if case .reading(_, _, let ready) = state { return ready }
    return true
  }

  var isEmpty: Bool {
    if case .empty = state, pending == 0 { return true }
    return false
  }

  var isSettled: Bool {
    if pending > 0 { return false }
    switch state {
    case .fetching: return false
    case .reading(_, _, let ready): return ready
    default: return true
    }
  }

  var pinned: Set<Int> {
    get { fold?.pinned ?? [] }
    set {
      guard case .reading(let document, var fold, let ready) = state, fold.pinned != newValue else { return }
      fold.pinned = newValue
      state = .reading(document, fold, rankingReady: ready)
      changed()
    }
  }

  var content: Content { Content(state: state, title: title, source: source) }

  func beginPending() { pending += 1 }

  func endPending() {
    pending = max(0, pending - 1)
    settleIfNeeded()
  }

  func show(_ document: Document, title: String?, source: ReaderSource) {
    documentID += 1
    self.title = title ?? document.title
    self.source = source
    let fold = Fold(count: document.sentences.count, ranking: Ranker.leadRanking(document))
    state = .reading(document, fold, rankingReady: false)
    startRanking(document)
    changed()
  }

  func fetching(host: String, source: ReaderSource) {
    documentID += 1
    rankingGeneration += 1
    title = nil
    self.source = source
    state = .fetching(host: host)
    changed()
  }

  func fail(message: String, suggestion: String, source: ReaderSource? = nil) {
    documentID += 1
    rankingGeneration += 1
    title = nil
    self.source = source
    state = .failed(message: message, suggestion: suggestion)
    changed()
  }

  func fail(_ error: Error, source: ReaderSource?) {
    let described = error as? LocalizedError
    fail(message: described?.errorDescription ?? error.localizedDescription,
         suggestion: described?.recoverySuggestion ?? "Try another file, or paste the text into Fold.",
         source: source)
  }

  func clear() {
    documentID += 1
    rankingGeneration += 1
    title = nil
    source = nil
    state = .empty
    changed()
  }

  func restore(_ content: Content) {
    documentID += 1
    rankingGeneration += 1
    title = content.title
    source = content.source
    state = content.state
    if case .reading(let document, _, false) = content.state { startRanking(document) }
    changed()
  }

  func refoldAll() { pinned = [] }

  private func startRanking(_ document: Document) {
    rankingGeneration += 1
    let generation = rankingGeneration
    rankingProgress = 0
    let job = rankingJob
    DispatchQueue.global(qos: .userInitiated).async {
      let ranking = job(document) { value in
        DispatchQueue.main.async { [weak self] in
          guard let self, self.rankingGeneration == generation, !self.rankingReady else { return }
          let published = min(1, max(0, value))
          guard Int(published * 100) > Int(self.rankingProgress * 100) else { return }
          self.rankingProgress = published
          self.onProgress?()
        }
      }
      DispatchQueue.main.async { [weak self] in
        guard let self, self.rankingGeneration == generation,
              case .reading(let current, var fold, _) = self.state else { return }
        self.rankingProgress = 1
        let pins = fold.pinned
        fold = Fold(count: current.sentences.count, ranking: ranking)
        fold.pinned = pins
        self.state = .reading(current, fold, rankingReady: true)
        self.rankingRevision += 1
        self.changed()
      }
    }
  }

  private func changed() {
    onChange?()
    settleIfNeeded()
  }

  private func settleIfNeeded() {
    if isSettled { onSettled?() }
  }
}
