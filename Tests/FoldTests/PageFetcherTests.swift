import XCTest

final class PageFetcherTests: XCTestCase {
  func testLooksLikeWebAddressNeedsAnHTTPSchemeAndHost() {
    XCTAssertEqual(PageFetcher.looksLikeWebAddress("https://example.com/a")?.absoluteString, "https://example.com/a")
    XCTAssertEqual(PageFetcher.looksLikeWebAddress("  http://example.com \n")?.absoluteString, "http://example.com")
    XCTAssertEqual(PageFetcher.looksLikeWebAddress("HTTPS://Example.com/x")?.host, "Example.com")
    XCTAssertNil(PageFetcher.looksLikeWebAddress("example.com"))
    XCTAssertNil(PageFetcher.looksLikeWebAddress("ftp://example.com/file"))
    XCTAssertNil(PageFetcher.looksLikeWebAddress("file:///tmp/a.txt"))
    XCTAssertNil(PageFetcher.looksLikeWebAddress("https://"))
    XCTAssertNil(PageFetcher.looksLikeWebAddress(""))
    XCTAssertNil(PageFetcher.looksLikeWebAddress("   "))
    XCTAssertNil(PageFetcher.looksLikeWebAddress("https://example.com is a site"))
    XCTAssertNil(PageFetcher.looksLikeWebAddress("Read this: https://example.com"))
  }

  func testBareAddressGetsHTTPS() {
    XCTAssertEqual(PageFetcher.webURL(from: "example.com/article")?.absoluteString, "https://example.com/article")
    XCTAssertEqual(PageFetcher.webURL(from: "www.example.com")?.absoluteString, "https://www.example.com")
    XCTAssertEqual(PageFetcher.webURL(from: "  example.com:8443/x?y=1  ")?.absoluteString, "https://example.com:8443/x?y=1")
  }

  func testExplicitSchemesAreKeptByWebURL() {
    XCTAssertEqual(PageFetcher.webURL(from: "http://example.com/a")?.scheme, "http")
    XCTAssertEqual(PageFetcher.webURL(from: "https://example.com/a")?.scheme, "https")
  }

  func testWebURLRejectsWhatIsNotAnAddress() {
    for text in ["", "   ", "hello", "two words.com", "mailto:someone@example.com", "ftp://example.com", "/Users/me/a.txt", ".com", "example."] {
      XCTAssertNil(PageFetcher.webURL(from: text), text)
    }
  }

  func testHTTPIsUpgradedToHTTPS() {
    let address = PageFetcher.secure(URL(string: "http://example.com/a/b?q=1#top")!)
    XCTAssertEqual(address.url.absoluteString, "https://example.com/a/b?q=1#top")
    XCTAssertTrue(address.upgradedFromHTTP)
  }

  func testUpgradeDropsThePlainHTTPPortButKeepsOthers() {
    XCTAssertEqual(PageFetcher.secure(URL(string: "http://example.com:80/a")!).url.absoluteString, "https://example.com/a")
    XCTAssertEqual(PageFetcher.secure(URL(string: "http://example.com:8080/a")!).url.absoluteString, "https://example.com:8080/a")
  }

  func testHTTPSAddressesAreLeftAlone() {
    let url = URL(string: "https://example.com/a")!
    XCTAssertEqual(PageFetcher.secure(url), PageFetcher.Address(url: url, upgradedFromHTTP: false))
  }

  func testSecureAddressNormalisesWhatWasTyped() {
    XCTAssertEqual(PageFetcher.secureAddress(from: "example.com")?.url.absoluteString, "https://example.com")
    XCTAssertEqual(PageFetcher.secureAddress(from: "example.com")?.upgradedFromHTTP, false)
    XCTAssertEqual(PageFetcher.secureAddress(from: "http://example.com/x")?.url.absoluteString, "https://example.com/x")
    XCTAssertEqual(PageFetcher.secureAddress(from: "http://example.com/x")?.upgradedFromHTTP, true)
    XCTAssertNil(PageFetcher.secureAddress(from: "not an address"))
  }

  func testSecurityFailuresSayFoldOnlyLoadsSecurePages() {
    let blocked = PageFetcher.describe(URLError(.appTransportSecurityRequiresSecureConnection), host: "example.com")
    XCTAssertEqual(blocked.message, "Fold only loads pages over a secure connection.")
    let unreachable = PageFetcher.describe(URLError(.cannotConnectToHost), host: "example.com", upgradedFromHTTP: true)
    XCTAssertEqual(unreachable, PageFetcher.secureOnly("example.com"))
  }

  func testUnreachableHTTPSSiteTheUserTypedPlainlyIsNotBlamedOnSecurity() {
    let failure = PageFetcher.describe(URLError(.cannotConnectToHost), host: "example.com", upgradedFromHTTP: false)
    XCTAssertEqual(failure.message, "Could not reach example.com.")
  }

  func testOtherFailuresKeepTheirOwnMessages() {
    XCTAssertEqual(PageFetcher.describe(URLError(.timedOut), host: "h").message, "h took too long to answer.")
    XCTAssertEqual(PageFetcher.describe(URLError(.serverCertificateUntrusted), host: "h").message, "Could not make a secure connection to h.")
    XCTAssertEqual(PageFetcher.describe(URLError(.notConnectedToInternet), host: "h", upgradedFromHTTP: true).message, "Could not reach h.")
  }
}
