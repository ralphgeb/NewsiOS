import XCTest

/// A walk through the app, one screenshot per screen, in Arabic and in English (for reviewing the
/// look, not for asserting it). Run with: xcodebuild test … -only-testing:ScoutUITests/TourTests
final class TourTests: XCTestCase {
    private func shot(_ name: String) {
        sleep(1)
        let a = XCTAttachment(screenshot: XCUIScreen.main.screenshot())
        a.name = name; a.lifetime = .keepAlways; add(a)
    }

    private func tour(_ lang: String) {
        let app = XCUIApplication()
        app.launchArguments = ["-onboarded", "YES", "-scoutLanguage", lang, "-AppleLanguages", "(\(lang))",
                               "-AppleLocale", lang == "ar" ? "ar_SA@calendar=gregorian;numbers=latn" : "en_GB"]
        app.launch()
        sleep(6)
        shot("\(lang)-1-today")
        let tabs = app.tabBars.firstMatch.buttons
        if tabs.count >= 4 {
            tabs.element(boundBy: 2).tap(); sleep(4); shot("\(lang)-3-stocks")
            tabs.element(boundBy: 3).tap(); sleep(2); shot("\(lang)-4-history")
            tabs.element(boundBy: 0).tap(); sleep(1)
        }
        app.buttons[lang == "ar" ? "الإعدادات" : "Settings"].firstMatch.tap()
        sleep(2); shot("\(lang)-5-settings")
        app.swipeUp(); shot("\(lang)-6-settings-more")
        app.swipeUp(); shot("\(lang)-7-settings-end")
        app.swipeDown(); app.swipeDown(); app.swipeDown()
        app.buttons.matching(NSPredicate(format: "label CONTAINS %@", "iCloud")).firstMatch.tap()
        sleep(2); shot("\(lang)-8-profile")
        app.swipeUp()
        let delete = app.buttons[lang == "ar" ? "حذف بياناتي" : "Delete my data"].firstMatch
        if delete.waitForExistence(timeout: 3) { delete.tap(); sleep(1); shot("\(lang)-9-delete-confirm") }
    }

    func testTourArabic() { tour("ar") }
    func testTourEnglish() { tour("en") }
}
