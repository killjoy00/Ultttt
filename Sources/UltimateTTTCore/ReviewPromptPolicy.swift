import Foundation

/// When it is reasonable to ask a player to rate the app.
///
/// Kept apart from StoreKit and stored state so the rules can be unit tested.
/// Modelled on EZ Trivia's policy: ask only after something went well, only once
/// the player has some history, and rarely.
public enum ReviewPromptPolicy {
    public static let minimumFinishedGames = 5
    /// Our own spacing, inside Apple's cap of three prompts in 365 days.
    public static let minimumDaysBetweenPrompts = 120

    /// A win by the person holding the phone. Pass-and-play has no such person.
    public enum Win: Equatable, Sendable {
        case computer(Difficulty)
        case online
    }

    public struct Context: Sendable {
        public let win: Win?
        public let finishedGames: Int
        public let currentVersion: String
        public let lastPromptedVersion: String?
        public let lastPromptedAt: Date?
        public let now: Date

        public init(
            win: Win?, finishedGames: Int, currentVersion: String,
            lastPromptedVersion: String?, lastPromptedAt: Date?, now: Date
        ) {
            self.win = win
            self.finishedGames = finishedGames
            self.currentVersion = currentVersion
            self.lastPromptedVersion = lastPromptedVersion
            self.lastPromptedAt = lastPromptedAt
            self.now = now
        }
    }

    public static func shouldAsk(_ context: Context) -> Bool {
        switch context.win {
        case .online, .computer(.medium), .computer(.hard): break
        case .computer(.easy), nil: return false
        }
        guard context.finishedGames >= minimumFinishedGames,
              context.lastPromptedVersion != context.currentVersion else { return false }
        if let last = context.lastPromptedAt {
            // A clock set backwards gives a negative interval, which also waits.
            let interval = TimeInterval(minimumDaysBetweenPrompts) * 86_400
            guard context.now.timeIntervalSince(last) >= interval else { return false }
        }
        return true
    }
}
