import Foundation

/// When a full-screen ad may appear between games. Pure rules, no ad SDK.
public enum InterstitialPolicy {
    public static let adFreeFinishedGames = 3
    public static let minimumGamesBetweenAds = 3
    public static let minimumSecondsBetweenAds: TimeInterval = 5 * 60

    public struct Context: Sendable {
        /// The game being left behind was played to a result.
        public let previousGameFinished: Bool
        public let finishedGames: Int
        public let finishedGamesAtLastAd: Int?
        public let lastShownAt: Date?
        /// A rating request already interrupted this player after that game.
        public let reviewRequestedAfterPreviousGame: Bool
        public let now: Date

        public init(
            previousGameFinished: Bool, finishedGames: Int, finishedGamesAtLastAd: Int?,
            lastShownAt: Date?, reviewRequestedAfterPreviousGame: Bool, now: Date
        ) {
            self.previousGameFinished = previousGameFinished
            self.finishedGames = finishedGames
            self.finishedGamesAtLastAd = finishedGamesAtLastAd
            self.lastShownAt = lastShownAt
            self.reviewRequestedAfterPreviousGame = reviewRequestedAfterPreviousGame
            self.now = now
        }
    }

    public static func mayShow(_ context: Context) -> Bool {
        guard context.previousGameFinished,
              !context.reviewRequestedAfterPreviousGame,
              context.finishedGames > adFreeFinishedGames else { return false }
        if let last = context.finishedGamesAtLastAd,
           context.finishedGames - last < minimumGamesBetweenAds { return false }
        if let shown = context.lastShownAt,
           context.now.timeIntervalSince(shown) < minimumSecondsBetweenAds { return false }
        return true
    }
}

/// Google's current anchored banner can be up to 150 points tall. That is only
/// acceptable where the whole board still fits above it.
public enum BannerPolicy {
    public static let verticalPadding: Double = 12

    /// - Parameters:
    ///   - contentHeight: height inside the device's safe area.
    ///   - boardBottom: where the board ends when the screen is scrolled to the top.
    public static func fits(bannerHeight: Double, contentHeight: Double, boardBottom: Double) -> Bool {
        boardBottom + bannerHeight + verticalPadding <= contentHeight
    }
}
