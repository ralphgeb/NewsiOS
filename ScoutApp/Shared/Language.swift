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

    /// Countries where Scout opens in Arabic on first launch (the Arab League, by region code).
    static let arabicRegions: Set<String> = ["SA", "AE", "KW", "QA", "BH", "OM", "YE", "IQ", "JO", "LB", "SY", "PS",
                                             "EG", "LY", "TN", "DZ", "MA", "SD", "MR", "SO", "DJ", "KM"]

    static var current: AppLanguage {
        if let raw = Shared.defaults.string(forKey: key), let l = AppLanguage(rawValue: raw) { return l }
        // first launch: decided once, then kept (the reader can change it in Settings)
        let l = guess()
        Shared.defaults.set(l.rawValue, forKey: key)
        UserDefaults.standard.set([l.rawValue], forKey: "AppleLanguages")
        return l
    }

    static func guess() -> AppLanguage {
        if Locale.preferredLanguages.first?.hasPrefix("ar") == true { return .arabic }
        if let region = Locale.current.region?.identifier, arabicRegions.contains(region) { return .arabic }
        return .english
    }

    static func set(_ l: AppLanguage) {
        Shared.defaults.set(l.rawValue, forKey: key)
        // system parts (share sheets, permission alerts, date pickers) follow from the next launch
        UserDefaults.standard.set([l.rawValue], forKey: "AppleLanguages")
        LanguageBundle.apply(l)
    }

    var isArabic: Bool { self == .arabic }
    /// Arabic words, Western digits (as most Saudi news and finance apps show prices).
    var locale: Locale { isArabic ? Locale(identifier: "ar@numbers=latn") : Locale(identifier: "en_GB") }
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

/// When the day's news is ready: 4:00 London time, shown on the reader's own clock ("7:00" in Riyadh).
enum BriefingTime {
    static var local: String {
        var london = Calendar(identifier: .gregorian)
        london.timeZone = TimeZone(identifier: "Europe/London")!
        let next = london.nextDate(after: .now, matching: DateComponents(hour: 4, minute: 0), matchingPolicy: .nextTime) ?? .now
        return next.formatted(Date.FormatStyle(date: .omitted, time: .shortened).locale(AppLanguage.current.locale))
    }
    /// Before today's update has come in (4:00 London has not passed yet today, London time).
    static var stillToday: Bool {
        var london = Calendar(identifier: .gregorian)
        london.timeZone = TimeZone(identifier: "Europe/London")!
        return london.component(.hour, from: .now) < 4
    }
}
