import SwiftUI
import UltimateTTTCore

#if DEBUG
/// Lazily constructed once per QA host identity. The App's scenePhase changes
/// can recreate value-type Views; resetting the suite in View.init would erase
/// the saved game on a background/foreground transition.
@MainActor
private final class GameplayQAFixture: ObservableObject {
    let session: GameSession
    let statistics: GameStatisticsStore
    let engagement: EngagementStore
    let puzzles: DailyPuzzleStore

    init(resume: Bool) {
        let suite = "com.killjoy00.ultttt.gameplay-qa"
        let storage = UserDefaults(suiteName: suite)!
        if !resume {
            storage.removePersistentDomain(forName: suite)
        }
        session = GameSession(storage: storage)
        if !resume {
            session.startNewGame(mode: .twoPlayer, difficulty: .medium)
        }
        let arguments = ProcessInfo.processInfo.arguments
        let easy = arguments.contains("-UltimateQANearWinEasy")
        if easy || arguments.contains("-UltimateQANearWinMedium") {
            session.prepareNearWin(mode: .solo, difficulty: easy ? .easy : .medium)
        }
        statistics = GameStatisticsStore(storage: storage)
        engagement = EngagementStore(storage: storage)
        puzzles = .staged(storage: storage, solvedDaysBefore: arguments.contains("-UltimateQAPuzzleStreak") ? 2 : 0)
        if arguments.contains("-UltimateQAFourFinishedGames") {
            for _ in 0..<4 {
                statistics.recordSolo(id: UUID(), result: .won(.o), difficulty: .medium, moves: 40)
            }
        }
    }
}

/// Lets a UI test see the app's own decisions. The system rating sheet belongs
/// to iOS, which may decline to show it, and ads belong to Google.
private struct QADecisionMarkers: View {
    @ObservedObject var engagement: EngagementStore
    @ObservedObject var ads: AdManager

    var body: some View {
        if ads.standInInterstitials > 0 {
            Text("Full-screen ads: \(ads.standInInterstitials)")
                .font(.system(size: 6))
                .allowsHitTesting(false)
                .accessibilityIdentifier("qa-interstitials")
        }
        if engagement.reviewRequestedForGame != nil {
            Text("Review requested")
                .font(.system(size: 6))
                .allowsHitTesting(false)
                .accessibilityIdentifier("qa-review-requested")
        }
    }
}

/// Native UI acceptance only. Uses the shipping ContentView and dedicated
/// test storage, no authentication or ad preparation.
@MainActor
struct GameplayQAHost: View {
    @StateObject private var fixture: GameplayQAFixture
    @StateObject private var gameCenter = GameCenterManager()
    @StateObject private var purchases = PurchaseManager()
    @StateObject private var ads = AdManager(
        usesTestStandIns: ProcessInfo.processInfo.arguments.contains("-UltimateQAAds")
    )

    private let arguments = ProcessInfo.processInfo.arguments

    init() {
        let resume = ProcessInfo.processInfo.arguments.contains("-UltimateQAResume")
        _fixture = StateObject(wrappedValue: GameplayQAFixture(resume: resume))
    }

    var body: some View {
        ContentView(session: fixture.session, gameCenter: gameCenter, purchases: purchases,
                    ads: ads, statistics: fixture.statistics, engagement: fixture.engagement,
                    puzzles: fixture.puzzles)
            .preferredColorScheme(arguments.contains("-UltimateQADark") ? .dark : .light)
            .environment(\.dynamicTypeSize,
                         arguments.contains("-UltimateQALargeText") ? .accessibility3 : .large)
            .overlay(alignment: .topLeading) {
                QADecisionMarkers(engagement: fixture.engagement, ads: ads)
            }
    }
}
#endif
