import AppKit
import XCTest

final class LaunchOptionsTests: XCTestCase {
  private func parse(_ arguments: String...) -> LaunchOptions {
    LaunchOptions(arguments: ["Fold"] + arguments)
  }

  func testDefaults() {
    let options = parse()
    XCTAssertNil(options.open)
    XCTAssertFalse(options.empty)
    XCTAssertFalse(options.welcome)
    XCTAssertNil(options.size)
    XCTAssertNil(options.appearance)
    XCTAssertFalse(options.reset)
    XCTAssertNil(options.snapshot)
    XCTAssertFalse(options.fresh)
    XCTAssertNil(options.framesDirectory)
    XCTAssertEqual(options.from, CGSize(width: 300, height: 180))
    XCTAssertEqual(options.to, CGSize(width: 1300, height: 820))
    XCTAssertEqual(options.count, 30)
    XCTAssertFalse(options.isAutomated)
  }

  func testFlags() {
    let options = parse("--empty", "--welcome", "--reset", "--fresh")
    XCTAssertTrue(options.empty)
    XCTAssertTrue(options.welcome)
    XCTAssertTrue(options.reset)
    XCTAssertTrue(options.fresh)
  }

  func testOpenAndSnapshotPaths() {
    let options = parse("--open", "/tmp/a b.txt", "--snapshot", "build/x.png")
    XCTAssertEqual(options.open?.path, "/tmp/a b.txt")
    XCTAssertEqual(options.snapshot?.lastPathComponent, "x.png")
    XCTAssertTrue(options.isAutomated)
  }

  func testTildeIsExpanded() {
    let options = parse("--open", "~/notes.txt")
    XCTAssertEqual(options.open?.path, NSHomeDirectory() + "/notes.txt")
  }

  func testSizeParsing() {
    XCTAssertEqual(parse("--size", "600x400").size, CGSize(width: 600, height: 400))
    XCTAssertEqual(parse("--size", "600X400.5").size, CGSize(width: 600, height: 400.5))
    XCTAssertNil(parse("--size", "600").size)
    XCTAssertNil(parse("--size", "axb").size)
    XCTAssertNil(parse("--size", "1x2x3").size)
  }

  func testAppearance() {
    XCTAssertEqual(parse("--appearance", "dark").appearance, .darkAqua)
    XCTAssertEqual(parse("--appearance", "light").appearance, .aqua)
    XCTAssertNil(parse("--appearance", "sepia").appearance)
  }

  func testFramesOptions() {
    let options = parse("--frames", "/tmp/frames", "--from", "320x200", "--to", "900x700", "--count", "12")
    XCTAssertEqual(options.framesDirectory?.path, "/tmp/frames")
    XCTAssertEqual(options.from, CGSize(width: 320, height: 200))
    XCTAssertEqual(options.to, CGSize(width: 900, height: 700))
    XCTAssertEqual(options.count, 12)
    XCTAssertTrue(options.isAutomated)
  }

  func testBadFromAndCountKeepDefaults() {
    let options = parse("--from", "nope", "--count", "many")
    XCTAssertEqual(options.from, CGSize(width: 300, height: 180))
    XCTAssertEqual(options.count, 30)
  }

  func testCountIsAtLeastOne() {
    XCTAssertEqual(parse("--count", "0").count, 1)
    XCTAssertEqual(parse("--count", "-4").count, 1)
  }

  func testUnknownArgumentsAndMissingValuesAreIgnored() {
    let options = parse("--bogus", "--size")
    XCTAssertNil(options.size)
    XCTAssertFalse(options.isAutomated)
    XCTAssertNil(parse("--open").open)
  }

  func testTheProgramNameIsNeverParsed() {
    let options = LaunchOptions(arguments: ["--welcome"])
    XCTAssertFalse(options.welcome)
  }

  func testDumpTakesACountAndIsAutomated() {
    let options = parse("--welcome", "--dump", "12")
    XCTAssertEqual(options.dump, 12)
    XCTAssertTrue(options.isAutomated)
    XCTAssertNil(parse().dump)
    XCTAssertNil(parse("--dump", "lots").dump)
    XCTAssertNil(parse("--dump").dump)
  }

  func testPageIsOneBasedAndClampedAndRendersASnapshot() {
    let options = parse("--open", "/tmp/a.txt", "--snapshot", "/tmp/a.png", "--page", "3")
    XCTAssertEqual(options.page, 3)
    XCTAssertEqual(parse("--page", "0").page, 1)
    XCTAssertEqual(parse("--page", "-2").page, 1)
    XCTAssertNil(parse("--page", "two").page)
    XCTAssertNil(parse().page)
  }
}
