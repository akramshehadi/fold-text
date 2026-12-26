import XCTest

final class WindowRoutingTests: XCTestCase {
  private typealias Reader = WindowRouting.Reader

  func testAnOpenWelcomeWindowIsBroughtToFrontInsteadOfOpeningAnother() {
    let readers = [Reader(isShowingWelcome: false, isEmpty: false), Reader(isShowingWelcome: true, isEmpty: false)]
    XCTAssertEqual(WindowRouting.welcomeDestination(readers: readers), .bringToFront(1))
  }

  func testTheFrontmostWelcomeWindowWins() {
    let readers = [Reader(isShowingWelcome: true, isEmpty: false), Reader(isShowingWelcome: true, isEmpty: false)]
    XCTAssertEqual(WindowRouting.welcomeDestination(readers: readers), .bringToFront(0))
  }

  func testAWelcomeWindowBeatsAnEmptyOneInFrontOfIt() {
    let readers = [Reader(isShowingWelcome: false, isEmpty: true), Reader(isShowingWelcome: true, isEmpty: false)]
    XCTAssertEqual(WindowRouting.welcomeDestination(readers: readers), .bringToFront(1))
  }

  func testAnEmptyWindowIsReusedWhenNoWelcomeIsOpen() {
    let readers = [Reader(isShowingWelcome: false, isEmpty: false), Reader(isShowingWelcome: false, isEmpty: true)]
    XCTAssertEqual(WindowRouting.welcomeDestination(readers: readers), .reuseEmpty(1))
  }

  func testANewWindowOpensWhenEveryReaderIsBusyOrThereAreNone() {
    XCTAssertEqual(WindowRouting.welcomeDestination(readers: []), .newWindow)
    XCTAssertEqual(WindowRouting.welcomeDestination(readers: [Reader(isShowingWelcome: false, isEmpty: false)]), .newWindow)
  }

  func testCascadeMovesDownAndRightOfTheAnchor() {
    let anchor = NSRect(x: 300, y: 200, width: 520, height: 330)
    let point = WindowRouting.cascadeTopLeft(after: anchor)
    XCTAssertGreaterThan(point.x, anchor.minX)
    XCTAssertLessThan(point.y, anchor.maxY)
    XCTAssertEqual(point.x - anchor.minX, anchor.maxY - point.y)
  }
}

final class EditMenuTests: XCTestCase {
  private func menu(withAutoFill: Bool) -> NSMenu {
    let menu = NSMenu(title: "Edit")
    menu.addItem(NSMenuItem(title: "Copy", action: nil, keyEquivalent: ""))
    menu.addItem(NSMenuItem(title: "Paste", action: nil, keyEquivalent: ""))
    if withAutoFill {
      menu.addItem(.separator())
      let item = NSMenuItem(title: "AutoFill", action: nil, keyEquivalent: "")
      item.identifier = MainMenu.autoFillIdentifier
      menu.addItem(item)
    }
    return menu
  }

  func testAutoFillAndItsSeparatorAreRemoved() {
    let edit = menu(withAutoFill: true)
    MainMenu.pruneAutoFill(from: edit)
    XCTAssertEqual(edit.items.map(\.title), ["Copy", "Paste"])
  }

  func testAMenuWithoutAutoFillIsLeftAlone() {
    let edit = menu(withAutoFill: false)
    edit.addItem(.separator())
    MainMenu.pruneAutoFill(from: edit)
    XCTAssertEqual(edit.items.count, 3)
  }

  func testDictationAndCharacterPaletteAreDisabledByDefault() {
    MainMenu.registerDefaults()
    XCTAssertTrue(UserDefaults.standard.bool(forKey: "NSDisabledDictationMenuItem"))
    XCTAssertTrue(UserDefaults.standard.bool(forKey: "NSDisabledCharacterPaletteMenuItem"))
  }
}
