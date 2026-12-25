import Foundation
import UltimateTTTCore

enum AppStoreLinks {
    static let ultimateTicTacToe = URL(string: "https://apps.apple.com/app/id6835609349")!
    static let writeReview = URL(string: "https://apps.apple.com/app/id6835609349?action=write-review")!
}

/// The developer's other games, as named and described on the App Store.
struct OtherGame: Identifiable {
    let id: String
    let name: String
    let tagline: String
    let symbol: String

    var url: URL { URL(string: "https://apps.apple.com/app/id\(id)")! }

    // Pop Legends (6843517985) waits until its version 1.1 is publicly live.
    static let all = [
        OtherGame(id: "6804526553", name: "EZ Trivia", tagline: "Daily quiz and friend challenges", symbol: "questionmark.bubble"),
        OtherGame(id: "6834231994", name: "Star/Run", tagline: "Tactical space auto-shooter", symbol: "sparkles")
    ]
}

/// On-device pacing for the rating prompt and full-screen ads. Separate keys: it never touches
/// the saved game, match history or online data formats, and nothing is sent.
@MainActor
final class EngagementStore: ObservableObject {
    private enum Keys {
        static let passAndPlayFinished = "ultttt.engagement.pass-and-play-finished.v1"
        static let lastPromptedVersion = "ultttt.review.last-prompted-version.v1"
        static let lastPromptedAt = "ultttt.review.last-prompted-at.v1"
        static let gamesAtLastInterstitial = "ultttt.ads.games-at-last-interstitial.v1"
        static let lastInterstitialAt = "ultttt.ads.last-interstitial-at.v1"
    }

    /// The finished game a rating request was made for in this session.
    @Published private(set) var reviewRequestedForGame: String?

    private let storage: UserDefaults
    private let currentVersion: String

    init(storage: UserDefaults = .standard, bundle: Bundle = .main) {
        self.storage = storage
        currentVersion = bundle.object(forInfoDictionaryKey: "CFBundleShortVersionString") as? String ?? "0"
    }

    /// Match history covers solo and online games but not pass-and-play, so
    /// those are counted here. Undoing a finishing move takes the game back out.
    private(set) var passAndPlayFinished: Int {
        get { storage.integer(forKey: Keys.passAndPlayFinished) }
        set { storage.set(max(0, newValue), forKey: Keys.passAndPlayFinished) }
    }

    func recordPassAndPlay(change: Int) { passAndPlayFinished += change }

    func finishedGames(history: MatchHistory) -> Int {
        history.matches.count + passAndPlayFinished
    }

    func shouldRequestReview(after win: ReviewPromptPolicy.Win, history: MatchHistory, now: Date = Date()) -> Bool {
        ReviewPromptPolicy.shouldAsk(.init(
            win: win,
            finishedGames: finishedGames(history: history),
            currentVersion: currentVersion,
            lastPromptedVersion: storage.string(forKey: Keys.lastPromptedVersion),
            lastPromptedAt: storage.object(forKey: Keys.lastPromptedAt) as? Date,
            now: now
        ))
    }

    /// Call only when the app really asks, so a skipped moment costs nothing.
    func recordReviewRequest(game: String, now: Date = Date()) {
        reviewRequestedForGame = game
        storage.set(currentVersion, forKey: Keys.lastPromptedVersion)
        storage.set(now, forKey: Keys.lastPromptedAt)
    }

    /// Decide before the new game replaces the old one.
    func mayShowInterstitial(previousGameFinished: Bool, history: MatchHistory, now: Date = Date()) -> Bool {
        InterstitialPolicy.mayShow(.init(
            previousGameFinished: previousGameFinished,
            finishedGames: finishedGames(history: history),
            finishedGamesAtLastAd: storage.object(forKey: Keys.gamesAtLastInterstitial) as? Int,
            lastShownAt: storage.object(forKey: Keys.lastInterstitialAt) as? Date,
            reviewRequestedAfterPreviousGame: reviewRequestedForGame != nil,
            now: now
        ))
    }

    func recordInterstitial(history: MatchHistory, now: Date = Date()) {
        storage.set(finishedGames(history: history), forKey: Keys.gamesAtLastInterstitial)
        storage.set(now, forKey: Keys.lastInterstitialAt)
    }

    /// The next game is a fresh start: a rating request belongs to the last one.
    func startedNewGame() { reviewRequestedForGame = nil }
}
