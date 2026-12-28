import SwiftUI
import UltimateTTTCore

#if DEBUG
/// Actual SwiftUI views rendered by the shipping app. This replaces stylized
/// mockups that show invented online avatars, scores, or nonexistent controls.
/// The launch argument exists only in DEBUG; release builds cannot enter it.
@MainActor
struct AppStoreScreenshotHost: View {
    let scenario: String
    @StateObject private var session: GameSession
    @StateObject private var gameCenter = GameCenterManager()
    @StateObject private var purchases = PurchaseManager()
    @StateObject private var ads = AdManager()
    @StateObject private var statistics: GameStatisticsStore
    @StateObject private var engagement = EngagementStore()
    @StateObject private var puzzles: DailyPuzzleStore

    init(scenario: String) {
        self.scenario = scenario
        // Isolated storage: a fixture must never replace a saved game.
        let suite = "com.killjoy00.ultttt.store-screenshots"
        let storage = UserDefaults(suiteName: suite)!
        storage.removePersistentDomain(forName: suite)
        let gameSession = GameSession(storage: storage)
        if scenario == "contrast" {
            gameSession.prepareBoardContrastScreenshot()
        } else if scenario == "nearwin" {
            gameSession.prepareNearWin(mode: .solo, difficulty: .hard)
        } else if scenario == "computer" {
            gameSession.prepareNearWin(mode: .solo, difficulty: .medium, movesPlayed: 22)
        } else if scenario == "online" {
            gameSession.prepareNearWin(mode: .twoPlayer, difficulty: .medium, movesPlayed: 32)
        } else if scenario == "sharecard" {
            gameSession.prepareNearWin(mode: .solo, difficulty: .medium)
            gameSession.play(board: 6, cell: 6)
        } else {
            gameSession.prepareStoreScreenshot()
        }
        _session = StateObject(wrappedValue: gameSession)

        let sampleStats = GameStatisticsStore(storage: storage)
        let sampleOutcomes: [(GameResult, Difficulty, Int)] = [
            (.won(.x), .medium, 37),
            (.won(.o), .hard, 42),
            (.won(.x), .easy, 29),
            (.drawn, .hard, 67),
            (.won(.x), .medium, 43)
        ]
        // The stats screen is a real app view with illustrative test fixtures.
        for (index, item) in sampleOutcomes.enumerated() {
            let id = UUID(uuidString: String(format: "00000000-0000-0000-0000-%012d", index + 1))!
            sampleStats.recordSolo(id: id, result: item.0, difficulty: item.1, moves: item.2)
        }
        _statistics = StateObject(wrappedValue: sampleStats)
        // Puzzle 77 sends X to one board, so the picture shows where to play.
        _puzzles = StateObject(wrappedValue: .staged(storage: storage, number: 77, solvedDaysBefore: 6))
    }

    var body: some View {
        Group {
            switch scenario {
            case "puzzle":
                DailyPuzzleView(puzzles: puzzles)
            case "setup":
                NewGameSheet(mode: .solo, difficulty: .medium, onStart: { _, _ in }, onChallengeFriend: {})
            case "tutorial":
                TutorialSheet()
            case "statistics":
                StatisticsSheet(statistics: statistics) {}
            case "settings":
                GameSettingsSheet()
            case "sharecard":
                ShareCardPreview(game: session.game)
            case "iap":
                // DEBUG-only, disabled visual pricing preview. The sheet itself
                // is the real shipping SwiftUI view, with the US price from version 1.1.
                RemoveAdsSheet(purchases: purchases, ads: ads, reviewPreviewPrice: "$2.99")
            default:
                ContentView(
                    session: session, gameCenter: gameCenter,
                    purchases: purchases, ads: ads, statistics: statistics,
                    engagement: engagement, puzzles: puzzles
                )
            }
        }
        .onAppear {
            if scenario == "online" { gameCenter.stageOnlineScreenshot(game: session.game) }
        }
        .preferredColorScheme(
            ProcessInfo.processInfo.arguments.contains("-UltimateScreenshotDark") ||
            scenario == "settings" ? .dark : .light
        )
    }
}

/// The exact image the share sheet hands over, for visual review. Rendered once,
/// outside `body`, so drawing it can't cause another redraw.
private struct ShareCardPreview: View {
    let game: UltimateGame
    @State private var image: UIImage?

    private var headline: String {
        ShareResult.line(for: game, mode: .computer(.medium)) ?? ""
    }

    var body: some View {
        ZStack {
            Color.clear
            if let image {
                Image(uiImage: image).resizable().scaledToFit()
                    .accessibilityLabel("\(GameTitle.full). \(headline)")
                    .accessibilityIdentifier("share-card-image")
            }
        }
        .task {
            image = try? SharedResult(
                game: game,
                headline: headline,
                colorScheme: ProcessInfo.processInfo.arguments.contains("-UltimateScreenshotDark") ? .dark : .light
            ).image()
        }
    }
}
#endif
