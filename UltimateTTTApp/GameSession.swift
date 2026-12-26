import Foundation
import SwiftUI
import UIKit
import UltimateTTTCore

enum GameMode: String, Codable, CaseIterable, Identifiable {
    case solo, twoPlayer

    var id: String { rawValue }
    var label: String { self == .solo ? "Vs computer" : "Two players" }
}

struct MatchScores: Codable, Equatable {
    var xWins = 0
    var oWins = 0
    var draws = 0
}

@MainActor
final class GameSession: ObservableObject {
    @Published private(set) var game: UltimateGame
    @Published private(set) var mode: GameMode
    @Published private(set) var difficulty: Difficulty
    @Published private(set) var scores: MatchScores
    @Published private(set) var isThinking = false

    private let storageKey = "ultimate-ttt-session-v1"
    private let storage: UserDefaults
    private(set) var gameID = UUID()
    private var achievementCreditedForCurrentGame = false
    var onSoloWin: (() -> Void)?
    var onSoloGameFinished: ((UUID, GameResult, Difficulty, Int) -> Void)?
    var onSoloGameReopened: ((UUID) -> Void)?
    /// +1 when a pass-and-play game finishes, -1 when its last move is undone.
    var onPassAndPlayCountChange: ((Int) -> Void)?
    /// A win the player just made on screen, never one restored at launch.
    var onLiveSoloWin: ((Difficulty) -> Void)?

    private struct SavedSession: Codable {
        let game: UltimateGame
        let mode: GameMode
        let difficulty: Difficulty
        let scores: MatchScores
        var creditedSoloWin: Bool? = nil
        var savedGameID: UUID? = nil
    }

    init(storage: UserDefaults = .standard) {
        self.storage = storage
        if let data = storage.data(forKey: storageKey),
           let saved = try? JSONDecoder().decode(SavedSession.self, from: data) {
            game = saved.game
            mode = saved.mode
            difficulty = saved.difficulty
            scores = saved.scores
            achievementCreditedForCurrentGame = saved.creditedSoloWin ?? false
            gameID = saved.savedGameID ?? UUID()
        } else {
            game = UltimateGame()
            mode = .solo
            difficulty = .medium
            scores = MatchScores()
        }
    }

    #if DEBUG
    /// Only used for App Store capture on an isolated iOS simulator.
    /// Every move is applied through the shipping rules engine.
    func prepareStoreScreenshot() {
        gameID = UUID()
        mode = .twoPlayer
        difficulty = .medium
        isThinking = false
        scores = MatchScores(xWins: 1, oWins: 1, draws: 0)
        var demo = UltimateGame()
        let preferredCells = [4, 0, 8, 2, 6, 1, 7, 3, 5, 4, 2, 8, 0, 6, 3, 1, 5]
        for cell in preferredCells {
            let options = demo.legalMoves
            guard let move = options.first(where: { $0.cell == cell }) ?? options.first else { break }
            guard demo.play(move) else { break }
        }
        game = demo
        // Never write screenshot fixtures to normal user defaults.
    }
    #endif

    #if DEBUG
    /// A real, legal late-game position for checking claimed-vs-playable colors.
    /// Replays only valid moves and never modifies the saved player's game.
    func prepareBoardContrastScreenshot() {
        gameID = UUID()
        mode = .twoPlayer
        difficulty = .medium
        isThinking = false
        scores = MatchScores()

        var preview = UltimateGame()
        let moves: [(Int, Int)] = [
            (3, 6), (6, 4), (4, 2), (2, 3), (3, 2), (2, 4),
            (4, 3), (3, 1), (1, 1), (1, 4), (4, 7), (7, 4),
            (4, 0), (0, 6), (6, 2), (2, 8), (8, 0), (0, 4),
            (4, 4), (4, 1), (1, 8), (8, 5), (5, 7), (7, 7),
            (7, 1), (1, 3), (3, 4), (4, 5), (5, 8), (8, 8),
            (8, 6), (6, 6), (6, 5), (5, 5), (5, 2), (2, 5),
            (5, 3), (1, 0), (0, 2), (6, 0), (0, 8), (8, 4),
            (4, 6), (6, 8), (8, 7), (7, 6), (1, 2), (5, 1),
            (1, 5), (5, 0), (0, 7), (7, 3), (5, 4), (7, 0)
        ]
        for (board, cell) in moves {
            precondition(preview.play(Move(board: board, cell: cell)))
        }
        // Six claimed boards (three for each side), with a forced destination
        // on O's turn to verify the coral highlight in both appearances.
        precondition(preview.play(Move(board: 0, cell: 0)))
        assert(preview.currentPlayer == .o)
        assert(preview.legalBoards == [0])
        assert(preview.boardResults.filter { $0 == .won(.x) }.count == 3)
        assert(preview.boardResults.filter { $0 == .won(.o) }.count == 3)
        game = preview
    }
    #endif

    #if DEBUG
    /// A legal game with X to move in the bottom-left board. That board decides
    /// the match for either side, and square 6 wins it for X. Never saved.
    /// Fewer moves give an earlier, equally real position from the same game.
    func prepareNearWin(mode: GameMode, difficulty: Difficulty, movesPlayed: Int = 44) {
        gameID = UUID()
        self.mode = mode
        self.difficulty = difficulty
        isThinking = false
        achievementCreditedForCurrentGame = false
        scores = MatchScores(xWins: 2, oWins: 2, draws: 0)
        let moves: [(Int, Int)] = [
            (0, 7), (7, 4), (4, 1), (1, 7), (7, 8), (8, 2), (2, 3), (3, 2), (2, 7), (7, 1), (1, 3),
            (3, 3), (3, 1), (1, 2), (2, 5), (5, 0), (0, 6), (6, 1), (1, 6), (6, 5), (5, 4), (4, 0),
            (0, 8), (8, 5), (5, 8), (8, 8), (2, 4), (4, 2), (1, 4), (4, 6), (6, 8), (4, 3), (3, 5),
            (5, 2), (6, 0), (7, 7), (1, 1), (1, 8), (3, 7), (3, 0), (6, 7), (6, 4), (3, 4), (5, 6)
        ]
        var next = UltimateGame()
        for (board, cell) in moves.prefix(movesPlayed) {
            precondition(next.play(Move(board: board, cell: cell)))
        }
        precondition(next.currentPlayer == .x && (movesPlayed < 44 || next.legalBoards == [6]))
        game = next
    }
    #endif

    func startNewGame(mode: GameMode, difficulty: Difficulty) {
        gameID = UUID()
        isThinking = false
        achievementCreditedForCurrentGame = false
        self.mode = mode
        self.difficulty = difficulty
        game = UltimateGame()
        save()
    }

    func play(board: Int, cell: Int) {
        guard !isThinking, game.result == .ongoing else { return }
        if mode == .solo && game.currentPlayer == .o { return }
        guard game.canPlay(Move(board: board, cell: cell)) else { return }
        let beforeBoard = game.boardResults[board]
        var next = game
        guard next.play(Move(board: board, cell: cell)) else { return }
        game = next
        if game.result.isFinished {
            GameFeedback.shared.play(.gameWon)
            record(game.result, change: 1)
            notifyFinished()
        } else if beforeBoard == .ongoing && next.boardResults[board].isFinished {
            GameFeedback.shared.play(.boardWon)
        } else {
            GameFeedback.shared.play(.move)
        }
        if mode == .solo, game.result == .won(.x), !achievementCreditedForCurrentGame {
            achievementCreditedForCurrentGame = true
            onSoloWin?()
        }
        if mode == .solo, game.result == .won(.x) { onLiveSoloWin?(difficulty) }
        save()
        resumeComputerTurn()
    }

    func resumeComputerTurn() {
        guard mode == .solo, !isThinking, game.result == .ongoing,
              game.currentPlayer == .o else { return }
        isThinking = true
        let scheduledID = gameID
        Task { @MainActor in
            try? await Task.sleep(for: .milliseconds(300))
            guard self.gameID == scheduledID, self.isThinking,
                  self.mode == .solo, self.game.currentPlayer == .o,
                  self.game.result == .ongoing else { return }
            var next = self.game
            if let move = ComputerOpponent.chooseMove(in: next, difficulty: self.difficulty) {
                let priorBoard = next.boardResults[move.board]
                _ = next.play(move)
                self.game = next
                if next.result.isFinished {
                    GameFeedback.shared.play(.gameWon)
                    self.record(next.result, change: 1)
                    self.notifyFinished()
                } else if priorBoard == .ongoing && next.boardResults[move.board].isFinished {
                    GameFeedback.shared.play(.boardWon)
                } else {
                    GameFeedback.shared.play(.move)
                }
            }
            self.isThinking = false
            self.save()
        }
    }

    func undoTurn() {
        guard !game.moves.isEmpty else { return }
        let reopenedGameID = gameID
        gameID = UUID() // Invalidate any pending computer turn.
        isThinking = false
        if game.result.isFinished {
            record(game.result, change: -1)
            if mode == .solo { onSoloGameReopened?(reopenedGameID) }
        }
        var next = game
        // In solo mode, go back to the last human decision.
        if mode == .solo && next.currentPlayer == .x && next.moves.count >= 2 {
            _ = next.undo()
            _ = next.undo()
        } else {
            _ = next.undo()
        }
        game = next
        save()
    }

    func recordCompletedGameIfNeeded() {
        if mode == .solo && game.result.isFinished { notifyFinished() }
    }

    private func notifyFinished() {
        guard mode == .solo else { return }
        onSoloGameFinished?(gameID, game.result, difficulty, game.moves.count)
    }

    private func record(_ result: GameResult, change: Int) {
        if mode == .twoPlayer && result.isFinished { onPassAndPlayCountChange?(change) }
        switch result {
        case .won(.x): scores.xWins = max(0, scores.xWins + change)
        case .won(.o): scores.oWins = max(0, scores.oWins + change)
        case .drawn: scores.draws = max(0, scores.draws + change)
        case .ongoing: break
        }
    }

    private func save() {
        let saved = SavedSession(game: game, mode: mode, difficulty: difficulty, scores: scores,
                                 creditedSoloWin: achievementCreditedForCurrentGame,
                                 savedGameID: gameID)
        if let data = try? JSONEncoder().encode(saved) {
            storage.set(data, forKey: storageKey)
        }
    }
}
