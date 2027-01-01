import XCTest

/// Drives the real keyboard extension in the simulator.
/// The keyboard must already be enabled there: run tools/enable-sim-keyboard.sh first.
final class KeyboardUITests: XCTestCase {
    let app = XCUIApplication()

    override func setUp() {
        continueAfterFailure = false
        app.launchArguments = ["-focusTryIt"]
        app.launch()
        // If Apple's keyboard comes up first, its globe key switches to ours.
        // Only our keyboard has a key called "Numbers".
        let ours = app.keys["Numbers"]
        let globe = app.buttons["Next keyboard"]
        if !ours.waitForExistence(timeout: 4), globe.waitForExistence(timeout: 5) { globe.tap() }
        XCTAssertTrue(ours.waitForExistence(timeout: 10), "Kannada Swipe keyboard did not appear")
    }

    var typed: String { app.textFields.firstMatch.value as? String ?? "" }

    func center(_ key: String) -> XCUICoordinate {
        app.keys[key].coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.5))
    }

    func keep(_ name: String) {
        let shot = XCTAttachment(screenshot: XCUIScreen.main.screenshot())
        shot.name = name
        shot.lifetime = .keepAlways
        add(shot)
    }

    func testTapSwipeAndDelete() {
        // Tapped letters show as English, then become Kannada on space.
        for letter in ["m", "a", "n", "e"] { app.keys[letter].tap() }
        XCTAssertEqual(typed, "mane")
        keep("1-tapped")
        app.keys["Space"].tap()
        XCTAssertEqual(typed, "ಮನೆ ")

        // A swipe puts the best guess in at once.
        center("b").press(forDuration: 0.05, thenDragTo: center("a"))
        print("AFTER-SWIPE [\(typed)]")
        XCTAssertEqual(typed, "ಮನೆ ಬಾ ")
        keep("2-swiped")

        // Delete right after a swipe removes the whole word.
        app.keys["Delete"].tap()
        XCTAssertEqual(typed, "ಮನೆ ")

        // Punctuation hugs the word, and the numbers page works.
        center("b").press(forDuration: 0.05, thenDragTo: center("a"))
        app.keys[","].tap()
        XCTAssertEqual(typed, "ಮನೆ ಬಾ, ")
        app.keys["Numbers"].tap()
        app.keys["5"].tap()
        keep("3-numbers")
        XCTAssertEqual(typed, "ಮನೆ ಬಾ, 5")
        app.keys["Letters"].tap()
        XCTAssertTrue(app.keys["q"].exists)

        // A word that is only in the large list, so this also proves that list loaded.
        app.keys["Space"].tap()
        for letter in ["a", "n", "a", "n", "d", "a"] { app.keys[letter].tap() }
        app.keys["Space"].tap()
        XCTAssertEqual(typed, "ಮನೆ ಬಾ, 5 ಆನಂದ ")

        // A word started with shift stays English.
        app.keys["Shift"].tap()
        for letter in ["r", "a", "v", "i"] { app.keys[letter].tap() }
        app.keys["Space"].tap()
        XCTAssertEqual(typed, "ಮನೆ ಬಾ, 5 ಆನಂದ Ravi ")

        // Switched to English, tapped letters stay as they are.
        app.keys["Switch to English"].tap()
        for letter in ["m", "a", "n", "e"] { app.keys[letter].tap() }
        app.keys["Space"].tap()
        keep("4-english")
        XCTAssertEqual(typed, "ಮನೆ ಬಾ, 5 ಆನಂದ Ravi mane ")
        app.keys["Switch to Kannada"].tap()
    }
}
