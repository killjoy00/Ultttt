import SwiftUI

/// Enabled for the next 1.0.1 build using the existing non-consumable.
/// Public release requires the first IAP to be reviewed with the app version.
enum AppFeatureFlags {
    static let removeAdsAvailable = true
}

@main
struct UltimateTTTApp: App {
    @StateObject private var session = GameSession()
    @StateObject private var gameCenter = GameCenterManager()
    @StateObject private var purchases = PurchaseManager()
    @StateObject private var ads = AdManager()
    @StateObject private var statistics = GameStatisticsStore()
    @StateObject private var engagement = EngagementStore()
    @StateObject private var puzzles = DailyPuzzleStore()
    @AppStorage(AppearancePreference.storageKey) private var appearance = AppearancePreference.system.rawValue
    @AppStorage("ultttt.first-launch-tutorial.acknowledged.v1")
    private var hasChosenOnboarding = false
    @State private var showingFirstLaunchTutorial = false
    @State private var servicesStarted = false
    @State private var servicesReady = false
    @Environment(\.scenePhase) private var scenePhase

    var body: some Scene {
        WindowGroup {
            #if DEBUG
            if ProcessInfo.processInfo.arguments.contains("-UltimateGameplayQA") {
                GameplayQAHost()
            } else if let scenario = Self.storeScreenshotScenario {
                AppStoreScreenshotHost(scenario: scenario)
            } else {
                normalGame
            }
            #else
            normalGame
            #endif
        }
    }

    private var normalGame: some View {
        ContentView(
                session: session,
                gameCenter: gameCenter,
                purchases: purchases,
                ads: ads,
                statistics: statistics,
                engagement: engagement,
                puzzles: puzzles
            )
            .preferredColorScheme(AppearancePreference(rawValue: appearance)?.colorScheme)
            .fullScreenCover(isPresented: $showingFirstLaunchTutorial) {
                TutorialSheet(isFirstLaunch: true) {
                    // Skip and completion are equally valid choices.
                    // The game underneath is untouched by practice moves.
                    hasChosenOnboarding = true
                    showingFirstLaunchTutorial = false
                    Task { await startServicesIfNeeded() }
                }
            }
            .task {
                if !hasChosenOnboarding {
                    // Offer the tour before Game Center sign-in or ad consent
                    // can interrupt the player's first impression.
                    showingFirstLaunchTutorial = true
                } else {
                    await startServicesIfNeeded()
                }
            }
            .onChange(of: scenePhase) { _, phase in
                guard phase == .active, servicesReady, AppFeatureFlags.removeAdsAvailable else { return }
                Task { await purchases.refreshEntitlement() }
            }
            .onChange(of: purchases.mayRequestAds) { _, allowed in
                guard servicesReady, AppFeatureFlags.removeAdsAvailable else { return }
                #if DEBUG
                if ProcessInfo.processInfo.arguments.contains("-UltimatePurchaseQA") { return }
                #endif
                Task { await ads.setAdsAllowed(allowed) }
            }
    }

    @MainActor
    private func startServicesIfNeeded() async {
        guard !servicesStarted else { return }
        servicesStarted = true
        #if DEBUG
        // Exercise the normal UI and real StoreKit in UI tests without invoking
        // unrelated Game Center or ad-consent network prompts on the simulator.
        if ProcessInfo.processInfo.arguments.contains("-UltimatePurchaseQA") {
            await purchases.prepare()
            servicesReady = true
            return
        }
        #endif
        gameCenter.configureAuthentication()
        if AppFeatureFlags.removeAdsAvailable {
            await purchases.refreshEntitlement()
            await ads.prepare(allowAds: purchases.mayRequestAds)
            servicesReady = true
            // A verified purchase/refund may have arrived during consent setup.
            await ads.setAdsAllowed(purchases.mayRequestAds)
            await purchases.loadProduct()
        } else {
            await ads.prepare()
            servicesReady = true
        }
    }

    #if DEBUG
    private static var storeScreenshotScenario: String? {
        let args = ProcessInfo.processInfo.arguments
        guard let index = args.firstIndex(of: "-UltimateStoreScreenshot"),
              args.indices.contains(index + 1) else { return nil }
        let option = args[index + 1]
        return ["board", "contrast", "setup", "tutorial", "statistics", "settings", "iap", "sharecard",
                "nearwin", "computer", "online", "puzzle"].contains(option)
            ? option : nil
    }
    #endif
}
