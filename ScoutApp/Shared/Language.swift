import Foundation
import ObjectiveC
import SwiftUI

/// English or Arabic, chosen in Settings (and Arabic from the first launch on a phone set to Arabic or
/// in an Arabic-speaking country). Arabic turns the whole app right to left, translates every label
/// (ar.lproj/Localizable.strings) and shows the Arabic copy of each story and briefing (`ar` in the
/// news files, written by the ScoutAI updater).
enum AppLanguage: String, CaseIterable, Identifiable {
    case english = "en", arabic = "ar"

    var id: String { rawValue }
    static let key = "scout.language"

    /// The Arab League's countries, by region code: where the welcome asks English or Arabic.
    static let arabicRegions: Set<String> = ["SA", "AE", "KW", "QA", "BH", "OM", "YE", "IQ", "JO", "LB", "SY", "PS",
                                             "EG", "LY", "TN", "DZ", "MA", "SD", "MR", "SO", "DJ", "KM"]

    static var current: AppLanguage {
        if let raw = Shared.defaults.string(forKey: key), let l = AppLanguage(rawValue: raw) { return l }
        // first launch: decided once, then kept (the reader can change it in Settings)
        let l = guess()
        Shared.defaults.set(l.rawValue, forKey: key)
        UserDefaults.standard.set([l.rawValue], forKey: "AppleLanguages")
        l.applyRegion()
        return l
    }

    /// First launch: Arabic when the phone is in Arabic, wherever it is; otherwise English, and in the
    /// Arab world the welcome asks (see asksOnWelcome), so an expat in Dubai isn't put into Arabic.
    static func guess() -> AppLanguage {
        phoneIsArabic ? .arabic : .english
    }

    static var phoneIsArabic: Bool { Locale.preferredLanguages.first?.hasPrefix("ar") == true }

    /// The same countries by the App Store's three-letter codes.
    static let arabicStorefronts: Set<String> = ["SAU", "ARE", "KWT", "QAT", "BHR", "OMN", "YEM", "IRQ", "JOR", "LBN", "SYR", "PSE",
                                                 "EGY", "LBY", "TUN", "DZA", "MAR", "SDN", "MRT", "SOM", "DJI", "COM"]

    /// Whether the welcome offers English or Arabic: a phone in English, from an Arab country's App
    /// Store (or, if that isn't known, set to an Arab country).
    static func asksOnWelcome(storefront: String?) -> Bool {
        if phoneIsArabic { return false }
        if let storefront { return arabicStorefronts.contains(storefront.uppercased()) }
        return Locale.current.region.map { arabicRegions.contains($0.identifier) } ?? false
    }

    static func set(_ l: AppLanguage) {
        Shared.defaults.set(l.rawValue, forKey: key)
        defer { LanguageState.shared.code = l.rawValue }   // views redraw once everything below is in place
        // system parts (share sheets, permission alerts, date pickers) follow from the next launch
        UserDefaults.standard.set([l.rawValue], forKey: "AppleLanguages")
        l.applyRegion()
        LanguageBundle.apply(l)
    }

    /// Dates and numbers in Arabic: the Gregorian calendar and Western digits, as in the news itself
    /// (the phone's region stays as it is otherwise). Takes effect from the next launch.
    func applyRegion() {
        let region = Locale.current.region?.identifier ?? "SA"
        if isArabic { UserDefaults.standard.set("ar_\(region)@calendar=gregorian;numbers=latn", forKey: "AppleLocale") }
        else if (UserDefaults.standard.string(forKey: "AppleLocale") ?? "").hasPrefix("ar_") { UserDefaults.standard.removeObject(forKey: "AppleLocale") }
    }

    var isArabic: Bool { self == .arabic }
    /// The language on show, kept in memory: read on every draw (fonts, letter-spacing).
    nonisolated(unsafe) static var isArabicNow = AppLanguage.current.isArabic
    /// Arabic words, Western digits (as most Saudi news and finance apps show prices).
    var locale: Locale { isArabic ? Locale(identifier: "ar_SA@calendar=gregorian;numbers=latn") : Locale(identifier: "en_GB") }
    var direction: LayoutDirection { isArabic ? .rightToLeft : .leftToRight }
    /// The name of each language in itself, for the Settings picker.
    var nativeName: String { isArabic ? "العربية" : "English" }
}

/// Looks up the app's own translation of an English phrase ("Today" -> "اليوم"); the English itself when
/// there's none or the app is in English.
func L(_ english: String) -> String {
    Bundle.main.localizedString(forKey: english, value: english, table: nil)
}

/// Points Bundle.main's translations at the chosen language, so SwiftUI's Text("…") and L("…") switch
/// at once, without waiting for the next launch.
final class LanguageBundle: Bundle, @unchecked Sendable {
    nonisolated(unsafe) private static var chosen: Bundle?
    nonisolated(unsafe) private static var english = false

    static func apply(_ l: AppLanguage) {
        AppLanguage.isArabicNow = l.isArabic
        if object_getClass(Bundle.main) != LanguageBundle.self { object_setClass(Bundle.main, LanguageBundle.self) }
        // English is the text in the code itself; Arabic comes from ar.lproj
        english = !l.isArabic
        chosen = l.isArabic ? Bundle.main.path(forResource: "ar", ofType: "lproj").flatMap(Bundle.init(path:)) : nil
    }

    override func localizedString(forKey key: String, value: String?, table tableName: String?) -> String {
        if Self.english, tableName == nil || tableName == "Localizable" { return (value?.isEmpty == false ? value : nil) ?? key }
        if let chosen = Self.chosen { return chosen.localizedString(forKey: key, value: value, table: tableName) }
        return super.localizedString(forKey: key, value: value, table: tableName)
    }
}

/// A translated sentence with values in it: F("%d stories", n) -> "12 stories" / "12 خبرًا".
/// The English format is the key in ar.lproj/Localizable.strings.
func F(_ format: String, _ args: CVarArg...) -> String {
    String(format: L(format), locale: AppLanguage.current.locale, arguments: args)
}

/// When the day's news is ready: 7:00 in Riyadh (4:00 UTC, so 4:00 in London in winter, 5:00 in summer),
/// shown on the reader's own clock.
enum BriefingTime {
    private static var riyadh: Calendar {
        var c = Calendar(identifier: .gregorian)
        c.timeZone = TimeZone(identifier: "Asia/Riyadh") ?? TimeZone(secondsFromGMT: 3 * 3600)!
        return c
    }
    static var local: String {
        let next = riyadh.nextDate(after: .now, matching: DateComponents(hour: 7, minute: 0), matchingPolicy: .nextTime) ?? .now
        return next.formatted(Date.FormatStyle(date: .omitted, time: .shortened).locale(AppLanguage.current.locale))
    }
    /// Today's briefing hasn't come in yet (before 7:00 in Riyadh).
    static var stillToday: Bool { riyadh.component(.hour, from: .now) < 7 }
}

/// The language on show, for views to watch. (@AppStorage can't be used: the saved key has a dot
/// in it, "scout.language", and the change notices it relies on read dots as paths, so views never
/// heard about a switch.)
final class LanguageState: ObservableObject {
    static let shared = LanguageState()
    @Published var code: String = AppLanguage.current.rawValue
}

extension View {
    /// The app's language for a view drawn outside the app's own window (the widgets): right to left
    /// and Arabic dates in Arabic, and the reverse in English, whatever the phone's own language is.
    func scoutLanguage() -> some View {
        environment(\.layoutDirection, AppLanguage.current.direction)
            .environment(\.locale, AppLanguage.current.locale)
    }
}
