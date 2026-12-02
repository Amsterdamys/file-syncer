import XCTest

/// Does in the simulator what a finger does, to the app that is already
/// running there, so that the Swift part can be checked by running the
/// app (`docs/lessons.md`, "Try the iPhone and iPad app in the simulator").
/// It finds things by the words on them: Flutter's screens and the
/// system's own pickers both answer.
///
/// Steps come in STEPS, separated by "|":
///   tap=<part of a label>   tapx=<a whole label>   tapat=x,y
///   type=<text>   key=<return|delete>   swipe=<up|down>
///   wait=<seconds>   has=<part of a label>   rotate=<left|up>
///   home   activate   shot=<name>   dump=<name>
/// `shot` writes a picture and `dump` the list of everything on the
/// screen (with labels and places) into the folder OUT.
final class Drive: XCTestCase {
  func testSteps() throws {
    let env = ProcessInfo.processInfo.environment
    let out = env["OUT"] ?? NSTemporaryDirectory()
    let app = XCUIApplication(bundleIdentifier: env["APP"] ?? "dev.screensync.ios")
    continueAfterFailure = true
    for step in (env["STEPS"] ?? "").components(separatedBy: "|") where !step.isEmpty {
      let parts = step.split(separator: "=", maxSplits: 1).map(String.init)
      let verb = parts[0]
      let value = parts.count > 1 ? parts[1] : ""
      switch verb {
      case "activate":
        app.activate()
      case "home":
        XCUIDevice.shared.press(.home)
      case "wait":
        Thread.sleep(forTimeInterval: Double(value) ?? 1)
      case "tap":
        let found = element(app, value)
        if found.waitForExistence(timeout: 8) {
          found.tap()
        } else {
          print("STEP-FAILED tap=\(value): not found")
        }
      case "tapx":
        let found = app.descendants(matching: .any)
          .matching(NSPredicate(format: "label ==[c] %@", value)).firstMatch
        if found.waitForExistence(timeout: 8) {
          found.tap()
        } else {
          print("STEP-FAILED tapx=\(value): not found")
        }
      case "has":
        print("HAS \(value): \(element(app, value).waitForExistence(timeout: 5))")
      case "tapat":
        let xy = value.split(separator: ",").compactMap { Double($0) }
        app.coordinate(withNormalizedOffset: .zero)
          .withOffset(CGVector(dx: xy[0], dy: xy[1])).tap()
      case "type":
        app.typeText(value)
      case "key":
        app.typeText(value == "delete" ? XCUIKeyboardKey.delete.rawValue : "\n")
      case "swipe":
        if value == "up" { app.swipeUp() } else { app.swipeDown() }
      case "rotate":
        XCUIDevice.shared.orientation = value == "left" ? .landscapeLeft : .portrait
      case "shot":
        let png = XCUIScreen.main.screenshot().pngRepresentation
        try png.write(to: URL(fileURLWithPath: "\(out)/\(value).png"))
      case "dump":
        try app.debugDescription.write(
          toFile: "\(out)/\(value).txt", atomically: true, encoding: .utf8)
      default:
        print("STEP-FAILED unknown step \(step)")
      }
    }
  }

  private func element(_ app: XCUIApplication, _ text: String) -> XCUIElement {
    app.descendants(matching: .any)
      .matching(NSPredicate(format: "label CONTAINS[c] %@ OR value CONTAINS[c] %@", text, text))
      .firstMatch
  }
}
