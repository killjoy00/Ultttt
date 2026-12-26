import Foundation
import GameKit
import SwiftUI
import UIKit
import UltimateTTTCore

@MainActor
final class GameCenterManager: NSObject, ObservableObject {
    @Published private(set) var isAuthenticated = false
    @Published private(set) var currentMatch: GKTurnBasedMatch?
    @Published private(set) var game: UltimateGame?
    @Published private(set) var localMark: Mark?
    @Published private(set) var isMyTurn = false
    @Published private(set) var isSubmitting = false
    @Published private(set) var isRefreshing = false
    @Published private(set) var needsRefresh = false
    @Published private(set) var isRematching = false
    @Published private(set) var yourTurnCount = 0
    @Published var errorMessage: String?

    private var loadGeneration = 0
    private var didConfigureAuthentication = false
    private var entryWhenReady: OnlineEntry?
    let achievements = AchievementTracker()
    weak var statistics: GameStatisticsStore?
    /// A completed-board win on the match being viewed, first time only.
    var onVisibleOnlineWin: (() -> Void)?

    private enum OnlineEntry { case matches, inviteFriend }

    #if DEBUG
    /// App Store capture only: the shipping online screen with a legal sample
    /// game. No Game Center match exists, so nothing can be sent.
    private var isStagedForScreenshot = false

    func stageOnlineScreenshot(game: UltimateGame) {
        isStagedForScreenshot = true
        self.game = game
        localMark = .x
        isMyTurn = true
    }
    #endif

    var isOnline: Bool {
        #if DEBUG
        if isStagedForScreenshot { return true }
        #endif
        return currentMatch != nil
    }
    var canPlay: Bool {
        #if DEBUG
        if isStagedForScreenshot { return true }
        #endif
        return isOnline && isAuthenticated && isMyTurn && !isSubmitting && !isRefreshing && !isRematching && !needsRefresh
            && game?.result == .ongoing && currentMatch?.status == .open
    }

    func configureAuthentication() {
        guard !didConfigureAuthentication else { return }
        didConfigureAuthentication = true
        GKLocalPlayer.local.authenticateHandler = { [weak self] controller, error in
            Task { @MainActor [weak self] in
                guard let self else { return }
                if let controller {
                    Self.visibleController()?.present(controller, animated: true)
                    return
                }
                self.isAuthenticated = GKLocalPlayer.local.isAuthenticated
                if self.isAuthenticated {
                    GKLocalPlayer.local.register(self)
                    await self.achievements.reportProgress()
                    self.statistics?.syncOnlineLeaderboard()
                    self.refreshTurnCounts()
                    if let entry = self.entryWhenReady {
                        self.entryWhenReady = nil
                        self.presentMatchmaker(entry)
                    }
                } else if let error {
                    self.errorMessage = error.localizedDescription
                }
            }
        }
    }

    /// Existing matches, automatch and invitations.
    func playOnline() { open(.matches) }

    /// Straight to Game Center's own invitation screen, without automatch.
    func challengeFriend() { open(.inviteFriend) }

    private func open(_ entry: OnlineEntry) {
        guard GKLocalPlayer.local.isAuthenticated else {
            entryWhenReady = entry
            configureAuthentication()
            if didConfigureAuthentication && !isAuthenticated {
                errorMessage = "Sign in to Game Center on this device, then try again."
            }
            return
        }
        presentMatchmaker(entry)
    }

    func showAchievements() {
        guard isAuthenticated else {
            errorMessage = "Sign in to Game Center to see achievements."
            return
        }
        let controller = GKGameCenterViewController(state: .achievements)
        controller.gameCenterDelegate = self
        Self.visibleController()?.present(controller, animated: true)
    }

    func showLeaderboards() {
        guard isAuthenticated else {
            errorMessage = "Sign in to Game Center to view the leaderboard."
            return
        }
        let controller = GKGameCenterViewController(state: .leaderboards)
        controller.gameCenterDelegate = self
        Self.visibleController()?.present(controller, animated: true)
    }

    /// Game Center handles system push notifications for turn events.
    /// This count keeps those turn events visible while the game is open.
    func refreshTurnCounts() {
        guard GKLocalPlayer.local.isAuthenticated else {
            yourTurnCount = 0
            return
        }
        Task {
            do {
                let matches = try await GKTurnBasedMatch.loadMatches()
                let playerID = GKLocalPlayer.local.gamePlayerID
                yourTurnCount = matches.filter {
                    $0.status == .open && $0.currentParticipant?.player?.gamePlayerID == playerID
                }.count
                // Completed matches can arrive while the app is closed.
                // Import unseen results without replacing the visible board.
                for match in matches where match.status == .ended {
                    if statistics?.hasOnlineResult(matchID: match.matchID) == false {
                        await recordCompletedOutcome(match)
                    }
                }
            } catch {
                // Offline or signed out: keep the last known count.
            }
        }
    }

    func rematch() {
        guard let matchID = currentMatch?.matchID,
              currentMatch?.status == .ended, !isRematching, !isSubmitting, !isRefreshing else { return }
        isRematching = true
        Task {
            defer { isRematching = false }
            do {
                let match = try await GKTurnBasedMatch.load(withID: matchID)
                guard match.status == .ended else {
                    if currentMatch?.matchID == matchID { await loadMatch(id: matchID) }
                    return
                }
                let next = try await match.rematch()
                if currentMatch?.matchID == matchID { await loadMatch(id: next.matchID) }
                refreshTurnCounts()
            } catch {
                errorMessage = error.localizedDescription
            }
        }
    }

    func closeOnlineBoard() {
        loadGeneration += 1
        needsRefresh = false
        currentMatch = nil
        game = nil
        localMark = nil
        isMyTurn = false
        refreshTurnCounts()
        // The match stays in Game Center and can be resumed later.
    }

    func refresh() {
        guard !isSubmitting, !isRematching, !isRefreshing, let id = currentMatch?.matchID else { return }
        isRefreshing = true
        Task {
            defer { isRefreshing = false }
            guard currentMatch?.matchID == id else { return }
            await loadMatch(id: id)
        }
    }

    func submitMove(board: Int, cell: Int) {
        guard canPlay, let id = currentMatch?.matchID, let visibleGame = game,
              visibleGame.canPlay(Move(board: board, cell: cell)) else { return }
        isSubmitting = true
        Task {
            defer { isSubmitting = false }
            do {
                // Reload immediately before submitting so we never overwrite a newer turn.
                let match = try await GKTurnBasedMatch.load(withID: id)
                let payload = try TurnBasedPayload.decoded(from: try await match.loadMatchData())
                guard payload.game == visibleGame,
                      match.status == .open,
                      match.currentParticipant?.player?.gamePlayerID == GKLocalPlayer.local.gamePlayerID else {
                    if currentMatch?.matchID == id {
                        needsRefresh = true
                        await loadMatch(id: id)
                    }
                    errorMessage = "This match changed. Its latest moves have been loaded."
                    return
                }
                guard let ourIndex = match.participants.firstIndex(where: {
                    $0.player?.gamePlayerID == GKLocalPlayer.local.gamePlayerID
                }), payload.game.currentPlayer == (ourIndex == 0 ? Mark.x : Mark.o) else {
                    errorMessage = "It isn't your turn yet."
                    return
                }

                let previousBoard = payload.game.boardResults[board]
                var next = payload.game
                guard next.play(Move(board: board, cell: cell)) else { return }
                let updated = try TurnBasedPayload(game: next).encoded()
                guard updated.count <= match.matchDataMaximumSize else {
                    errorMessage = "The game is too large to send to Game Center."
                    return
                }
                if next.result.isFinished {
                    for (index, participant) in match.participants.enumerated() {
                        switch next.result {
                        case .won(let mark):
                            let participantMark: Mark = index == 0 ? .x : .o
                            participant.matchOutcome = participantMark == mark ? .won : .lost
                        case .drawn:
                            participant.matchOutcome = .tied
                        case .ongoing: break
                        }
                    }
                    try await match.endMatchInTurn(withMatch: updated)
                } else {
                    let opponent = match.participants[1 - ourIndex]
                    match.message = "Your turn in Ultimate Tic Tac Toe!"
                    try await match.endTurn(
                        withNextParticipants: [opponent],
                        turnTimeout: GKTurnTimeoutDefault,
                        match: updated
                    )
                }
                if currentMatch?.matchID == id {
                    needsRefresh = true
                    await loadMatch(id: id)
                }
                if next.result.isFinished {
                    GameFeedback.shared.play(.gameWon)
                } else if previousBoard == .ongoing && next.boardResults[board].isFinished {
                    GameFeedback.shared.play(.boardWon)
                } else {
                    GameFeedback.shared.play(.move)
                }
                refreshTurnCounts()
            } catch {
                errorMessage = error.localizedDescription
                if currentMatch?.matchID == id {
                    needsRefresh = true
                    await loadMatch(id: id)
                }
            }
        }
    }

    private func presentMatchmaker(_ entry: OnlineEntry) {
        guard GKLocalPlayer.local.isAuthenticated else { return }
        guard !GKLocalPlayer.local.isMultiplayerGamingRestricted else {
            errorMessage = "This Game Center account can't join multiplayer games."
            return
        }
        let request = GKMatchRequest()
        request.minPlayers = 2
        request.maxPlayers = 2
        if entry == .inviteFriend {
            request.inviteMessage = "Play me at Ultimate Tic Tac Toe!"
        }
        let controller = GKTurnBasedMatchmakerViewController(matchRequest: request)
        if entry == .inviteFriend {
            controller.showExistingMatches = false
            controller.matchmakingMode = .inviteOnly
        }
        controller.turnBasedMatchmakerDelegate = self
        Self.visibleController()?.present(controller, animated: true)
    }

    private func loadMatch(id: String) async {
        loadGeneration += 1
        let request = loadGeneration
        do {
            let match = try await GKTurnBasedMatch.load(withID: id)
            let payload = try TurnBasedPayload.decoded(from: try await match.loadMatchData())
            guard request == loadGeneration else { return }
            if currentMatch?.matchID == id, let game {
                guard payload.game.moves.starts(with: game.moves),
                      currentMatch?.status != .ended || match.status == .ended else { return }
            }
            guard match.participants.count == 2,
                  let index = match.participants.firstIndex(where: {
                      $0.player?.gamePlayerID == GKLocalPlayer.local.gamePlayerID
                  }) else {
                errorMessage = "Waiting for Game Center to finish matching players."
                return
            }
            currentMatch = match
            game = payload.game
            needsRefresh = false
            localMark = index == 0 ? .x : .o
            isMyTurn = match.status == .open &&
                match.currentParticipant?.player?.gamePlayerID == GKLocalPlayer.local.gamePlayerID
            if match.status == .ended {
                await recordCompletedOutcome(match, game: payload.game)
            }
            refreshTurnCounts()
        } catch {
            if request == loadGeneration {
                if currentMatch?.matchID == id { needsRefresh = true }
                errorMessage = error.localizedDescription
            }
        }
    }

    private func recordCompletedOutcome(_ match: GKTurnBasedMatch, game knownGame: UltimateGame? = nil) async {
        guard statistics?.hasOnlineResult(matchID: match.matchID) == false,
              let index = match.participants.firstIndex(where: {
                  $0.player?.gamePlayerID == GKLocalPlayer.local.gamePlayerID
              }) else { return }
        do {
            let completed: UltimateGame
            if let knownGame {
                completed = knownGame
            } else {
                let payload = try TurnBasedPayload.decoded(from: try await match.loadMatchData())
                completed = payload.game
            }

            let outcome: PlayedOutcome
            switch completed.result {
            case .won(let winner):
                outcome = winner == (index == 0 ? Mark.x : Mark.o) ? .win : .loss
            case .drawn: outcome = .draw
            case .ongoing:
                // A forfeit or disconnected match can end without a full board.
                switch match.participants[index].matchOutcome {
                case .won: outcome = .win
                case .lost, .quit: outcome = .loss
                case .tied: outcome = .draw
                default: return
                }
            }
            statistics?.recordOnline(matchID: match.matchID, outcome: outcome, moves: completed.moves.count)
            if outcome == .win { achievements.recordOnlineWin(matchID: match.matchID) }
            // A forfeit is a win on paper only, so it is not reported as one here.
            if outcome == .win, knownGame != nil, completed.result.isFinished {
                onVisibleOnlineWin?()
            }
        } catch {
            // Retry the result when Game Center delivers another update.
        }
    }

    private static func visibleController() -> UIViewController? {
        let windows = UIApplication.shared.connectedScenes
            .compactMap { $0 as? UIWindowScene }
            .flatMap(\.windows)
        var controller = windows.first(where: \.isKeyWindow)?.rootViewController
        while let presented = controller?.presentedViewController {
            controller = presented
        }
        return controller
    }
}

extension GameCenterManager: GKTurnBasedMatchmakerViewControllerDelegate {
    nonisolated func turnBasedMatchmakerViewControllerWasCancelled(_ viewController: GKTurnBasedMatchmakerViewController) {
        Task { @MainActor in viewController.dismiss(animated: true) }
    }

    nonisolated func turnBasedMatchmakerViewController(
        _ viewController: GKTurnBasedMatchmakerViewController,
        didFailWithError error: any Error
    ) {
        Task { @MainActor [weak self] in
            viewController.dismiss(animated: true)
            self?.errorMessage = error.localizedDescription
        }
    }

    nonisolated func turnBasedMatchmakerViewController(
        _ viewController: GKTurnBasedMatchmakerViewController,
        didFind match: GKTurnBasedMatch
    ) {
        Task { @MainActor [weak self] in
            viewController.dismiss(animated: true)
            await self?.loadMatch(id: match.matchID)
        }
    }
}

extension GameCenterManager: GKLocalPlayerListener, GKTurnBasedEventListener {
    nonisolated func player(_ player: GKPlayer, receivedTurnEventFor match: GKTurnBasedMatch, didBecomeActive: Bool) {
        Task { @MainActor [weak self] in
            guard let self else { return }
            if didBecomeActive || self.currentMatch?.matchID == match.matchID {
                await self.loadMatch(id: match.matchID)
            }
            self.refreshTurnCounts()
        }
    }

    nonisolated func player(_ player: GKPlayer, matchEnded match: GKTurnBasedMatch) {
        Task { @MainActor [weak self] in
            guard let self else { return }
            if self.currentMatch?.matchID == match.matchID {
                await self.loadMatch(id: match.matchID)
            } else {
                await self.recordCompletedOutcome(match)
            }
            self.refreshTurnCounts()
        }
    }
}

extension GameCenterManager: GKGameCenterControllerDelegate {
    nonisolated func gameCenterViewControllerDidFinish(_ gameCenterViewController: GKGameCenterViewController) {
        Task { @MainActor in gameCenterViewController.dismiss(animated: true) }
    }
}
