import StoreKit
import SwiftUI
import WidgetKit

/// Scout Plus. Without it (the default) the summaries, the first stories of each list and the
/// look presets (for a minute) are free; the rest is locked. Bought through the App Store.
enum Plus {
    static let key = "plus.active"
    /// The look picked while setting up: yours without Scout Plus (as in Halo).
    static let freeStyleKey = "plus.freeStyle"
    static var freeStyle: String { UserDefaults.standard.string(forKey: freeStyleKey) ?? "scout" }
    static let sinceKey = "plus.since"
    /// "store" once bought through the App Store.
    static let sourceKey = "plus.source"
    static let termsURL = URL(string: "https://www.apple.com/legal/internet-services/itunes/dev/stdeula/")!
    static let privacyURL = URL(string: "https://halopro.xyz/scout/privacy/")!
    static let supportURL = URL(string: "https://halopro.xyz/scout/support/")!

    static var isActive: Bool { UserDefaults.standard.bool(forKey: key) }

    /// The Appetize preview build (archived with DEMO_UNLOCKED): everything open, no paywall.
    /// Never in a TestFlight or App Store build.
    #if DEMO_UNLOCKED
    static let demoUnlocked = true
    #else
    static let demoUnlocked = false
    #endif

    /// TestFlight only: act as if there's no Scout Plus, to try what's free and what's paid.
    static let testFreeKey = "plus.testAsFree"
    /// App Review tests with a sandbox receipt too, so the build sent for review (archived with
    /// APP_STORE) never shows the TestFlight tools, whatever the receipt says.
    #if APP_STORE
    static let isTestFlight = false
    #else
    static var isTestFlight: Bool { Bundle.main.appStoreReceiptURL?.lastPathComponent == "sandboxReceipt" }
    #endif

    /// The widgets can't read the app's own settings, so Plus is copied into the App Group.
    static let sharedKey = "plus.active"
    static func share() {
        Shared.defaults.set(isActive, forKey: sharedKey)
        WidgetCenter.shared.reloadTimelines(ofKind: ListenState.widgetKind)
    }

    /// Before the App Store answers: "£0.99" in the UK, "$0.99" elsewhere.
    static var price: String {
        Locale.current.currency?.identifier == "GBP" ? "£0.99" : "$0.99"
    }
}

/// The Scout Plus subscription through the App Store (StoreKit 2): the product, buying it with
/// Apple's own sheet, and keeping Plus on while the subscription is active. In TestFlight the
/// purchase happens in Apple's sandbox, so nothing is charged.
@MainActor
final class PlusStore: ObservableObject {
    static let shared = PlusStore()
    static let productID = "com.ralphgeb.scout.plus.monthly"

    @Published private(set) var product: Product?
    /// The free trial's length in days, when this Apple account can still have it (Apple gives
    /// each account one introductory offer); nil once it's been used, or before the App Store answers.
    @Published private(set) var trialDays: Int?
    private var updates: Task<Void, Never>?

    private init() {
        updates = Task { [weak self] in
            for await result in Transaction.updates {
                if case .verified(let t) = result { await t.finish() }
                await self?.refresh()
            }
        }
        Task { await load(); await refresh() }
    }

    /// The price in your own currency ("£0.99" in London). The App Store gives it in the currency of
    /// the account's store, which for a TestFlight sandbox account can be another country's; the
    /// UK and US prices are both 0.99, so there it's shown in your currency.
    var price: String {
        guard let product else { return Plus.price }
        // the App Store build always shows exactly what Apple will charge
        if Plus.isTestFlight, let local = Locale.current.currency?.identifier, ["GBP", "USD"].contains(local),
           product.priceFormatStyle.currencyCode != local {
            return product.price.formatted(.currency(code: local))
        }
        return product.displayPrice
    }

    func load() async {
        product = try? await Product.products(for: [Self.productID]).first
        await checkTrial()
    }

    /// Whether to offer the free trial: set up in App Store Connect as a free introductory offer,
    /// and this account hasn't had it yet.
    func checkTrial() async {
        #if DEBUG
        // simulator builds only: -scoutTrialDays 3 shows the trial screens without the App Store
        let preview = UserDefaults.standard.integer(forKey: "scoutTrialDays")
        if preview > 0 { trialDays = preview; return }
        #endif
        guard let sub = product?.subscription, let offer = sub.introductoryOffer, offer.paymentMode == .freeTrial,
              await sub.isEligibleForIntroOffer else { trialDays = nil; return }
        let n = offer.period.value * offer.periodCount
        switch offer.period.unit {
        case .day: trialDays = n
        case .week: trialDays = n * 7
        default: trialDays = nil   // a month or more: not what Scout offers, so say nothing rather than guess
        }
    }

    /// Plus is on while an App Store subscription is active.
    func refresh() async {
        var active = false
        for await result in Transaction.currentEntitlements {
            if case .verified(let t) = result, t.productID == Self.productID, t.revocationDate == nil { active = true }
        }
        await checkTrial()   // a trial taken (or a subscription bought) ends the offer
        let d = UserDefaults.standard
        if Plus.isTestFlight, d.bool(forKey: Plus.testFreeKey) { active = false }
        if Plus.demoUnlocked { active = true }
        defer { Plus.share() }
        if active {
            if !d.bool(forKey: Plus.key) { d.set(Date.now.timeIntervalSince1970, forKey: Plus.sinceKey) }
            d.set(true, forKey: Plus.key)
            d.set("store", forKey: Plus.sourceKey)
        } else {
            d.set(false, forKey: Plus.key)
        }
    }

    /// Restore purchases: asks the App Store for this Apple account's subscriptions.
    func restore() async {
        try? await AppStore.sync()
        await refresh()
    }

    /// What happened when someone tapped Subscribe.
    enum Outcome: Equatable { case bought, cancelled, pending, failed(String) }

    /// Apple's payment sheet, through SwiftUI's purchase action so it attaches to the window on
    /// screen (on an iPad running the iPhone app too). Every outcome is reported, never silence.
    func purchase(with buy: PurchaseAction) async -> Outcome {
        if product == nil { await load() }
        guard let product else {
            return .failed("Scout Plus couldn't be loaded from the App Store. Check your connection and try again.")
        }
        do {
            switch try await buy(product) {
            case .success(let verification):
                guard case .verified(let t) = verification else {
                    return .failed("The App Store couldn't confirm this purchase. Please try again.")
                }
                await t.finish()
                Usage.count("bought")
                UserDefaults.standard.set(false, forKey: Plus.testFreeKey)   // buying ends a free-user test
                UserDefaults.standard.set("store", forKey: Plus.sourceKey)
                await refresh()
                return .bought
            case .userCancelled:
                return .cancelled
            case .pending:
                return .pending
            @unknown default:
                return .failed("Something went wrong with the App Store. Please try again.")
            }
        } catch {
            return .failed("The App Store couldn't complete the purchase (\(error.localizedDescription)). Please try again.")
        }
    }
}


/// A light veil over a whole card, so the text and pictures still show through, with one lock in
/// the middle; tapping it opens Scout Plus.
struct Locked: ViewModifier {
    let locked: Bool
    @State private var showPlus = false

    func body(content: Content) -> some View {
        content
            .blur(radius: locked ? 2.2 : 0)
            .allowsHitTesting(!locked)
            .overlay {
                if locked {
                    ZStack {
                        Theme.background.opacity(0.38)
                        LockBadge()
                    }
                    .contentShape(Rectangle())
                    .onTapGesture { showPlus = true }
                    .accessibilityElement(children: .ignore)
                    .accessibilityLabel("Locked. Scout Plus")
                    .accessibilityAddTraits(.isButton)
                    .transition(.opacity)
                }
            }
            .sheet(isPresented: $showPlus) { PlusSheet() }
    }
}

extension View {
    func locked(_ locked: Bool) -> some View { modifier(Locked(locked: locked)) }
}

/// Just the padlock: soft white, with a shadow so it reads on light and dark cards.
struct LockBadge: View {
    var body: some View {
        Image(systemName: "lock.fill")
            .font(.system(size: 30, weight: .medium))
            .foregroundStyle(.white.opacity(0.92))
            .shadow(color: .black.opacity(0.35), radius: 10, y: 3)
            .shadow(color: .black.opacity(0.15), radius: 2, y: 1)
    }
}

/// What Scout Plus includes and its price; Subscribe opens Apple's payment sheet, then a welcome.
struct PlusSheet: View {
    /// Why it opened, shown under the title ("Adding stocks is part of Scout Plus").
    var reason: String? = nil
    @Environment(\.dismiss) private var dismiss
    @AppStorage(Plus.key) private var hasPlus = false
    @AppStorage(Plus.sinceKey) private var since = 0.0
    @State private var step = Step.offer
    @ObservedObject private var plus = PlusStore.shared
    @Environment(\.purchase) private var buy

    enum Step { case offer, paying, done }

    /// The sheet is as tall as what's in it, measured as it draws.
    @State private var height: CGFloat = 430
    @State private var problem: String?
    @State private var restoreNote: String?

    var body: some View {
        VStack(spacing: 14) {
            ScoutLogo(animated: false).frame(width: 56, height: 56)
            if step == .done {
                welcome.transition(.opacity.combined(with: .scale(scale: 0.96)))
            } else {
                offer.transition(.opacity)
            }
        }
        .padding(.horizontal, 24)
        .padding(.top, 30)
        .padding(.bottom, 18)
        .frame(maxWidth: .infinity)
        .fixedSize(horizontal: false, vertical: true)
        .background(GeometryReader { g in Color.clear.preference(key: SheetHeightKey.self, value: g.size.height) })
        .onPreferenceChange(SheetHeightKey.self) { h in if h > 0 { height = h } }
        .frame(maxHeight: .infinity, alignment: .top)
        .background(Theme.background.ignoresSafeArea())
        .presentationDetents([.height(height)])
        .presentationDragIndicator(.visible)
        .animation(.smooth(duration: 0.35), value: step)
        .sensoryFeedback(.success, trigger: step == .done)
        .interactiveDismissDisabled(step == .paying)
        .onAppear { Usage.count("offer") }
    }

    private var offer: some View {
        VStack(spacing: 14) {
            VStack(spacing: 4) {
                Text("Scout Plus").font(Theme.title(22, weight: .semibold)).tracking(Theme.tracking(-0.3)).foregroundStyle(Theme.text)
                Text(verbatim: L(reason ?? "Every story, every briefing, every region."))
                    .font(.system(size: 14)).foregroundStyle(Theme.secondary)
                    .multilineTextAlignment(.center)
            }
            VStack(alignment: .leading, spacing: 8) {
                perk("Listen to every briefing and story")
                perk("Access to all news summaries")
                perk("Access to all stock insights")
                perk("Your own colours, themes and app icons")
            }
            .padding(.horizontal, 8)
            if step == .offer || step == .paying {
                VStack(spacing: 8) {
                    Button { subscribe() } label: {
                        ZStack {
                            if step == .paying {
                                ProgressView().tint(Theme.background)
                            } else {
                                if let days = plus.trialDays {
                                    Text(verbatim: F("Try %d days free", days))
                                } else {
                                    Text("Subscribe · \(plus.price) a month")
                                }
                            }
                        }
                            .font(.system(size: 16, weight: .semibold))
                            .frame(maxWidth: .infinity).frame(height: 52)
                            .background(Theme.ink, in: RoundedRectangle(cornerRadius: 14, style: .continuous))
                            .foregroundStyle(Theme.background)
                    }
                    .buttonStyle(PressStyle())
                    .disabled(step == .paying)
                    if let problem {
                        Text(L(problem))
                            .font(.system(size: 12)).foregroundStyle(Theme.accent)
                            .multilineTextAlignment(.center)
                    }
                    // what Apple asks every subscription screen to say
                    Group {
                        if let days = plus.trialDays {
                            Text(verbatim: F("%d days free, then %@ a month, renewing automatically until you cancel. Cancel before the trial ends in Settings › your name › Subscriptions and you won't be charged.", days, plus.price))
                        } else {
                            Text("\(plus.price) a month, renews automatically until you cancel. Cancel any time in Settings › your name › Subscriptions.")
                        }
                    }
                        .font(.system(size: 11)).foregroundStyle(Theme.tertiary)
                        .multilineTextAlignment(.center)
                    HStack(spacing: 14) {
                        Button("Restore purchases") {
                            Task {
                                await plus.restore()
                                if Plus.isActive { dismiss() } else { restoreNote = "No active Scout Plus subscription was found for this Apple account." }
                            }
                        }
                        Link("Terms", destination: Plus.termsURL)
                        Link("Privacy", destination: Plus.privacyURL)
                    }
                    .font(.system(size: 12, weight: .medium))
                    .foregroundStyle(Theme.secondary)
                    if let restoreNote {
                        Text(L(restoreNote)).font(.system(size: 12)).foregroundStyle(Theme.accent)
                            .multilineTextAlignment(.center)
                    }
                }
                .padding(.top, 14)   // a little air between the perks and the button
                .transition(.opacity)
            }
        }
    }

    private var welcome: some View {
        VStack(spacing: 10) {
            Image(systemName: "checkmark.circle.fill")
                .font(.system(size: 44, weight: .regular))
                .foregroundStyle(Theme.accent)
                .symbolEffect(.bounce, value: step == .done)
            Text("Welcome to Scout Plus").font(Theme.title(24, weight: .semibold)).tracking(Theme.tracking(-0.3)).foregroundStyle(Theme.text)
            Text("Everything is unlocked.").font(.system(size: 15)).foregroundStyle(Theme.secondary)
        }
        .padding(.vertical, 20)
    }

    /// Apple's own payment sheet.
    private func subscribe() {
        problem = nil
        step = .paying
        Task {
            switch await plus.purchase(with: buy) {
            case .bought:
                step = .done
                try? await Task.sleep(for: .milliseconds(1800))
                dismiss()
            case .cancelled:
                withAnimation(.smooth) { step = .offer }
            case .pending:
                problem = "Your purchase is waiting for approval. Scout Plus will unlock as soon as it's approved."
                withAnimation(.smooth) { step = .offer }
            case .failed(let message):
                problem = message
                withAnimation(.smooth) { step = .offer }
            }
        }
    }

    private func perk(_ text: String) -> some View {
        HStack(alignment: .top, spacing: 12) {
            Image(systemName: "checkmark").font(.system(size: 13, weight: .bold)).foregroundStyle(Theme.accent)
                .frame(width: 18).padding(.top, 2)
            Text(L(text)).font(.system(size: 14)).foregroundStyle(Theme.text)
            Spacer(minLength: 0)
        }
    }
}

private struct SheetHeightKey: PreferenceKey {
    static var defaultValue: CGFloat = 0
    static func reduce(value: inout CGFloat, nextValue: () -> CGFloat) { value = max(value, nextValue()) }
}
