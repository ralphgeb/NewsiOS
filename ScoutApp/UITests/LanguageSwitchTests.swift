import XCTest

/// Settings › Language: the whole app turns at once, and Settings turns while it stays open.
final class LanguageSwitchTests: XCTestCase {
    private func pick(_ app: XCUIApplication, label: String, choice: String) {
        app.buttons.matching(NSPredicate(format: "label BEGINSWITH %@", label)).firstMatch.tap()
        app.buttons[choice].firstMatch.tap()
    }

    private func shot(_ name: String) {
        let a = XCTAttachment(screenshot: XCUIScreen.main.screenshot())
        a.name = name; a.lifetime = .keepAlways; add(a)
    }

    func testLanguageSwitchesAtOnce() {
        let app = XCUIApplication()
        app.launchArguments = ["-onboarded", "YES", "-scoutLanguage", "en", "-AppleLanguages", "(en)"]
        app.launch()
        app.buttons["Settings"].firstMatch.tap()
        XCTAssertTrue(app.navigationBars["Settings"].waitForExistence(timeout: 8), "Settings opens in English")

        pick(app, label: "Language", choice: "العربية")
        XCTAssertTrue(app.navigationBars["الإعدادات"].waitForExistence(timeout: 5), "Settings turns Arabic while open")
        shot("settings-ar")

        pick(app, label: "اللغة", choice: "English")
        XCTAssertTrue(app.navigationBars["Settings"].waitForExistence(timeout: 5), "and back to English")

        pick(app, label: "Language", choice: "العربية")
        XCTAssertTrue(app.navigationBars["الإعدادات"].waitForExistence(timeout: 5))
        app.buttons["تم"].firstMatch.tap()                      // Done
        XCTAssertTrue(app.staticTexts["اليوم"].firstMatch.waitForExistence(timeout: 5), "the pages behind are Arabic too")
        shot("today-ar")
    }
}
