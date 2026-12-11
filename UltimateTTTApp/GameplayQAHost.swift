import SwiftUI
import UltimateTTTCore

#if DEBUG
/// Native UI acceptance only. Uses the shipping ContentView and dedicated
/// test storage, no authentication, ad preparation or StoreKit services.
@MainActor
struct GameplayQAHost: View {
    @StateObject private var session: GameSession
    @StateObject private var statistics: GameStatisticsStore
    @StateObject private var gameCenter = GameCenterManager()
    @StateObject private var purchases = PurchaseManager()
    @StateObject private var ads = AdManager()

    private let arguments = ProcessInfo.processInfo.arguments

    init() {
        let suite = "com.killjoy00.ultttt.gameplay-qa"
        let storage = UserDefaults(suiteName: suite)!
        if !ProcessInfo.processInfo.arguments.contains("-UltimateQAResume") {
            storage.removePersistentDomain(forName: suite)
        }
        let session = GameSession(storage: storage)
        if !ProcessInfo.processInfo.arguments.contains("-UltimateQAResume") {
            session.startNewGame(mode: .twoPlayer, difficulty: .medium)
        }
        _session = StateObject(wrappedValue: session)
        _statistics = StateObject(wrappedValue: GameStatisticsStore(storage: storage))
    }

    var body: some View {
        ContentView(session: session, gameCenter: gameCenter, purchases: purchases,
                    ads: ads, statistics: statistics)
            .preferredColorScheme(arguments.contains("-UltimateQADark") ? .dark : .light)
            .environment(\.dynamicTypeSize,
                         arguments.contains("-UltimateQALargeText") ? .accessibility3 : .large)
    }
}
#endif
