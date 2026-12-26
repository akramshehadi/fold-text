import Foundation
import FoldCore

enum PageFetcher {
  struct Failure: Error, Equatable {
    let message: String
    let suggestion: String
  }

  struct Address: Equatable {
    let url: URL
    let upgradedFromHTTP: Bool
  }

  static func looksLikeWebAddress(_ text: String) -> URL? {
    let trimmed = text.trimmingCharacters(in: .whitespacesAndNewlines)
    guard !trimmed.isEmpty, !trimmed.contains(where: \.isWhitespace),
          let url = URL(string: trimmed), let scheme = url.scheme?.lowercased(),
          scheme == "http" || scheme == "https", url.host != nil else { return nil }
    return url
  }

  /// What a person typed into Open Location: an explicit http or https address is kept as is, a bare address gets https.
  static func webURL(from text: String) -> URL? {
    let trimmed = text.trimmingCharacters(in: .whitespacesAndNewlines)
    if trimmed.contains("://") { return looksLikeWebAddress(trimmed) }
    guard !trimmed.isEmpty, !trimmed.contains(where: \.isWhitespace),
          let url = URL(string: "https://" + trimmed), let host = url.host, url.user == nil,
          host.contains("."), !host.hasPrefix("."), !host.hasSuffix(".") else { return nil }
    return url
  }

  /// Fold only loads over https, so an http address is rewritten to its https twin before anything is requested.
  static func secure(_ url: URL) -> Address {
    guard url.scheme?.lowercased() == "http", var components = URLComponents(url: url, resolvingAgainstBaseURL: false) else {
      return Address(url: url, upgradedFromHTTP: false)
    }
    components.scheme = "https"
    if components.port == 80 { components.port = nil }
    return Address(url: components.url ?? url, upgradedFromHTTP: true)
  }

  static func secureAddress(from text: String) -> Address? {
    webURL(from: text).map(secure)
  }

  static func fetch(_ address: Address, completion: @escaping (Result<Document, Failure>) -> Void) -> URLSessionTask {
    fetch(address.url, upgradedFromHTTP: address.upgradedFromHTTP, completion: completion)
  }

  private static func fetch(_ url: URL, upgradedFromHTTP: Bool, completion: @escaping (Result<Document, Failure>) -> Void) -> URLSessionTask {
    let configuration = URLSessionConfiguration.ephemeral
    configuration.httpCookieStorage = nil
    configuration.httpShouldSetCookies = false
    configuration.urlCache = nil
    configuration.timeoutIntervalForRequest = 15
    configuration.timeoutIntervalForResource = 15
    let session = URLSession(configuration: configuration)
    let host = url.host ?? url.absoluteString
    let task = session.dataTask(with: url) { data, response, error in
      session.finishTasksAndInvalidate()
      if let error {
        completion(.failure(describe(error, host: host, upgradedFromHTTP: upgradedFromHTTP)))
        return
      }
      if let http = response as? HTTPURLResponse, !(200..<300).contains(http.statusCode) {
        let message = http.statusCode == 404 ? "\(host) has no page at that address." : "\(host) answered with an error (\(http.statusCode))."
        completion(.failure(Failure(message: message, suggestion: "Check the address, or paste the text instead.")))
        return
      }
      guard let data, !data.isEmpty else {
        completion(.failure(Failure(message: "\(host) sent back an empty page.", suggestion: "Try again later, or paste the text instead.")))
        return
      }
      let mime = response?.mimeType?.lowercased() ?? ""
      if mime == "text/plain", let text = String(data: data, encoding: .utf8) {
        let document = TextImporter.document(fromPasted: text)
        completion(document.sentences.isEmpty ? .failure(noText(host)) : .success(document))
        return
      }
      if let document = TextImporter.document(fromHTML: data, baseURL: url), !document.sentences.isEmpty {
        completion(.success(document))
      } else {
        completion(.failure(noText(host)))
      }
    }
    task.resume()
    return task
  }

  private static func noText(_ host: String) -> Failure {
    Failure(message: "Fold couldn\u{2019}t find an article on \(host).", suggestion: "Select the text on the page, copy it, and paste it into Fold.")
  }

  private static let suggestsPlainHTTPOnly: Set<URLError.Code> = [.cannotConnectToHost, .networkConnectionLost, .secureConnectionFailed, .cannotLoadFromNetwork]

  static func secureOnly(_ host: String) -> Failure {
    Failure(message: "Fold only loads pages over a secure connection.",
            suggestion: "\(host) did not answer over https. Look for a secure address, or select the text on the page, copy it, and paste it into Fold.")
  }

  static func describe(_ error: Error, host: String, upgradedFromHTTP: Bool = false) -> Failure {
    let code = (error as? URLError)?.code
    switch code {
    case .appTransportSecurityRequiresSecureConnection:
      return secureOnly(host)
    case .some(let failed) where upgradedFromHTTP && PageFetcher.suggestsPlainHTTPOnly.contains(failed):
      return secureOnly(host)
    case .timedOut:
      return Failure(message: "\(host) took too long to answer.", suggestion: "Check the connection, or paste the text instead.")
    case .cancelled:
      return Failure(message: "The request was cancelled.", suggestion: "Try again, or paste the text instead.")
    case .secureConnectionFailed, .serverCertificateUntrusted, .serverCertificateHasBadDate:
      return Failure(message: "Could not make a secure connection to \(host).", suggestion: "Try the address with https, or paste the text instead.")
    default:
      return Failure(message: "Could not reach \(host).", suggestion: "Check the connection, or paste the text instead.")
    }
  }
}
