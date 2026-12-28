import GoogleMobileAds
import StoreKit
import SwiftUI
import UIKit
import UltimateTTTCore

struct ContentView: View {
    @ObservedObject var session: GameSession
    @ObservedObject var gameCenter: GameCenterManager
    @ObservedObject var purchases: PurchaseManager
    @ObservedObject var ads: AdManager
    @ObservedObject var statistics: GameStatisticsStore
    @ObservedObject var engagement: EngagementStore
    @ObservedObject var puzzles: DailyPuzzleStore
    @Environment(\.scenePhase) private var scenePhase
    @Environment(\.requestReview) private var requestReview
    /// The game whose win may lead to a rating request.
    @State private var reviewContext: String?

    @State private var showingNewGame = false
    @State private var showingRules = false
    @State private var showingShop = false
    @State private var showingTutorial = false
    @State private var showingStatistics = false
    @State private var showingSettings = false
    @State private var showingReplay = false
    @State private var showingPuzzle = false
    @State private var challengeAfterNewGameSheet = false
    @State private var interstitialAfterNewGameSheet = false
    /// Where the board ends when scrolled to the top.
    @State private var boardBottom: CGFloat = 0

    private var online: Bool { gameCenter.isOnline }
    private var displayedGame: UltimateGame { gameCenter.game ?? session.game }
    private var canPlay: Bool {
        online ? gameCenter.canPlay :
            !session.isThinking && (session.mode != .solo || session.game.currentPlayer == .x)
    }

    private var boardContext: String { gameCenter.currentMatch?.matchID ?? session.gameID.uuidString }

    private func playMove(board: Int, cell: Int, snapshot: UltimateGame, context: String) {
        guard canPlay, boardContext == context, displayedGame == snapshot,
              displayedGame.canPlay(Move(board: board, cell: cell)) else { return }
        if online { gameCenter.submitMove(board: board, cell: cell) }
        else { session.play(board: board, cell: cell) }
    }

    /// Covers our own sheets, the share sheet and Game Center alike.
    private static let boardColumn = "board-column"

    private var isPresentingSheet: Bool {
        UIApplication.shared.connectedScenes
            .compactMap { ($0 as? UIWindowScene)?.keyWindow?.rootViewController?.presentedViewController }
            .isEmpty == false
    }

    private var shareHeadline: String? {
        if online {
            guard let mark = gameCenter.localMark else { return nil }
            return ShareResult.line(for: displayedGame, mode: .online(localMark: mark), title: GameTitle.full)
        }
        return ShareResult.line(
            for: displayedGame,
            mode: session.mode == .solo ? .computer(session.difficulty) : .passAndPlay,
            title: GameTitle.full
        )
    }

    private func considerReview(after win: ReviewPromptPolicy.Win) {
        guard engagement.shouldRequestReview(after: win, history: statistics.history) else { return }
        reviewContext = boardContext
    }

    /// Lets the winning board land first, then asks only if the player is
    /// still looking at that same finished game.
    private func requestReviewIfStillOnWin() async {
        guard let context = reviewContext else { return }
        try? await Task.sleep(for: .milliseconds(1_400))
        guard !Task.isCancelled else { return }
        reviewContext = nil
        guard boardContext == context, displayedGame.result.isFinished,
              UIApplication.shared.applicationState == .active, !isPresentingSheet,
              gameCenter.errorMessage == nil else { return }
        engagement.recordReviewRequest(game: context)
        requestReview()
    }

    /// One scroll view and one board in both arrangements. Building a separate
    /// landscape screen, with its board outside the scroll view, sometimes lost
    /// a tap after rotating: the square lit up but the move was not played.
    private func gameScreen(_ layout: BoardLayout) -> some View {
        // Measured inside the banner, so the board shrinks rather than hides.
        GeometryReader { proxy in
            ScrollView {
                GameScreenLayout(arrangement: layout, viewport: proxy.size) {
                    VStack(alignment: .leading, spacing: GameScreenLayout.spacing) {
                        header
                        modeControls
                        turnPanel
                    }
                    board
                    VStack(alignment: .leading, spacing: GameScreenLayout.spacing) {
                        moveFocus
                        belowBoard
                    }
                }
                .coordinateSpace(.named(Self.boardColumn))
            }
            .scrollBounceBehavior(layout.isSideBySide ? .basedOnSize : .automatic)
            .scrollDisabled(ProcessInfo.processInfo.arguments.contains("-UltimateQANoScroll")) // TEMPORARY
        }
    }

    private var board: some View {
        let snapshot = displayedGame
        let context = boardContext
        return UltimateBoardView(game: snapshot, canInteract: canPlay) { board, cell in
            playMove(board: board, cell: cell, snapshot: snapshot, context: context)
        }
        .padding(.vertical, 2)
        .onGeometryChange(for: CGFloat.self) { proxy in
            proxy.frame(in: .named(Self.boardColumn)).maxY
        } action: { boardBottom = $0 }
    }

    private var moveFocus: some View {
        let snapshot = displayedGame
        let context = boardContext
        return MoveFocusView(game: snapshot, canInteract: canPlay) { board, cell in
            playMove(board: board, cell: cell, snapshot: snapshot, context: context)
        }
        .id(context)
    }

    @ViewBuilder
    private var belowBoard: some View {
        if displayedGame.macroWinningLine != nil {
            Text("Dashed outlines mark the whole-match winning boards.")
                .font(.caption).foregroundStyle(GameStyle.muted)
        }

        if !online {
            scoreboard
        }

        gameActions
        if displayedGame.result.isFinished {
            ViewThatFits(in: .horizontal) {
                HStack(spacing: 10) { finishedGameActions }
                VStack(spacing: 4) { finishedGameActions }
            }
        } else if !online && session.game.moves.isEmpty {
            Button { showingTutorial = true } label: {
                Label("New here? Try the tutorial", systemImage: "hand.tap")
                    .font(.subheadline)
                    .foregroundStyle(GameStyle.muted)
                    .frame(maxWidth: .infinity).padding(.top, 4)
            }
            .buttonStyle(.plain)
        }
    }

    var body: some View {
        // Read directly, not through saved state: after a rotation a saved size
        // could stay on the old orientation.
        GeometryReader { window in
            let layout = BoardLayout.choose(width: window.size.width, height: window.size.height)
            gameScreen(layout)
                .safeAreaInset(edge: .bottom) {
                    if mayShowAds {
                        banner(in: window.size, layout: layout)
                            // On the ad itself: outside the background, the label would
                            // cover everything down to the bottom of the screen.
                            .accessibilityLabel("Advertisement")
                            .frame(maxWidth: .infinity)
                            .padding(.vertical, BannerPolicy.verticalPadding / 2)
                            .background(GameStyle.background)
                    }
                }
        }
        // The covered board stays in the accessibility tree otherwise, with the
        // same squares as the puzzle's own board.
        .accessibilityHidden(showingPuzzle)
        .scrollIndicators(.hidden)
        .background(GameStyle.background.ignoresSafeArea())
        .foregroundStyle(GameStyle.text)
        .tint(GameStyle.x)
        .sheet(isPresented: $showingNewGame, onDismiss: {
            // Game Center can only appear once this sheet has gone.
            if challengeAfterNewGameSheet {
                challengeAfterNewGameSheet = false
                gameCenter.challengeFriend()
            } else {
                showInterstitialIfDue()
            }
        }) {
            NewGameSheet(mode: session.mode, difficulty: session.difficulty, onStart: { mode, difficulty in
                startNewGame(mode: mode, difficulty: difficulty)
            }, onChallengeFriend: { challengeAfterNewGameSheet = true })
        }
        .sheet(isPresented: $showingRules) {
            RulesSheet()
        }
        .sheet(isPresented: $showingShop) {
            RemoveAdsSheet(purchases: purchases, ads: ads)
        }
        .sheet(isPresented: $showingTutorial) { TutorialSheet() }
        .sheet(isPresented: $showingStatistics) {
            StatisticsSheet(statistics: statistics) { gameCenter.showLeaderboards() }
        }
        .sheet(isPresented: $showingSettings) { GameSettingsSheet() }
        .sheet(isPresented: $showingReplay) {
            MatchReplaySheet(game: displayedGame)
        }
        .fullScreenCover(isPresented: $showingPuzzle) { DailyPuzzleView(puzzles: puzzles) }
        .alert("Game Center", isPresented: Binding(
            get: { gameCenter.errorMessage != nil },
            set: { if !$0 { gameCenter.errorMessage = nil } }
        )) {
            Button("OK", role: .cancel) { gameCenter.errorMessage = nil }
        } message: {
            Text(gameCenter.errorMessage ?? "")
        }
        .onAppear {
            gameCenter.statistics = statistics
            session.onSoloWin = { gameCenter.achievements.recordSoloWin() }
            session.onSoloGameFinished = { id, result, difficulty, moves in
                statistics.recordSolo(id: id, result: result, difficulty: difficulty, moves: moves)
            }
            session.onSoloGameReopened = { id in statistics.reopenSolo(id: id) }
            session.onPassAndPlayCountChange = { engagement.recordPassAndPlay(change: $0) }
            session.onLiveSoloWin = { considerReview(after: .computer($0)) }
            gameCenter.onVisibleOnlineWin = { considerReview(after: .online) }
            session.recordCompletedGameIfNeeded()
            session.resumeComputerTurn()
            gameCenter.refreshTurnCounts()
        }
        .onChange(of: displayedGame.result.isFinished) { _, finished in
            // Fetch during the pause after a result, only if one could be due.
            guard finished, !online, engagement.mayShowInterstitial(
                previousGameFinished: true, history: statistics.history
            ) else { return }
            ads.prepareInterstitial()
        }
        .task(id: reviewContext) { await requestReviewIfStillOnWin() }
        .onChange(of: scenePhase) { _, phase in
            if phase == .active {
                puzzles.checkDate()
                gameCenter.refreshTurnCounts()
                if !gameCenter.isSubmitting && !gameCenter.isRematching { gameCenter.refresh() }
                session.resumeComputerTurn()
            }
        }
    }

    @ViewBuilder
    private func banner(in size: CGSize, layout: BoardLayout) -> some View {
        // Wait for real measurements so the first request has the right size.
        if size.width > 0, boardBottom > 0 {
            let adSize = AdBanner.size(width: size.width, contentHeight: size.height,
                                       boardBottom: boardBottom, boardIsBesideControls: layout.isSideBySide)
            #if DEBUG
            if ads.usesTestStandIns {
                Text("Test ad")
                    .frame(width: adSize.size.width, height: adSize.size.height)
                    .background(GameStyle.surface)
                    .accessibilityElement()
                    .accessibilityIdentifier("qa-banner")
            } else {
                sizedBanner(adSize)
            }
            #else
            sizedBanner(adSize)
            #endif
        }
    }

    /// A new width or height needs a new request, so the size is the identity.
    private func sizedBanner(_ adSize: AdSize) -> some View {
        AdBanner(adSize: adSize)
            .frame(width: adSize.size.width, height: adSize.size.height)
            .id("\(adSize.size.width)x\(adSize.size.height)")
    }

    private func startNewGame(mode: GameMode, difficulty: Difficulty) {
        interstitialAfterNewGameSheet = engagement.mayShowInterstitial(
            previousGameFinished: session.game.result.isFinished, history: statistics.history
        )
        engagement.startedNewGame()
        session.startNewGame(mode: mode, difficulty: difficulty)
    }

    /// The new game is already on the board, untouched. If no ad is ready, or
    /// the player has already moved, nothing happens and nothing is spent.
    private func showInterstitialIfDue() {
        guard interstitialAfterNewGameSheet else { return }
        interstitialAfterNewGameSheet = false
        guard !online, session.game.moves.isEmpty, mayShowAds, !isPresentingSheet,
              ads.presentInterstitial() else { return }
        engagement.recordInterstitial(history: statistics.history)
    }

    private var mayShowAds: Bool {
        #if DEBUG
        if ads.usesTestStandIns { return true }
        #endif
        return ads.canShowAds && (!AppFeatureFlags.removeAdsAvailable || purchases.mayRequestAds)
    }

    private func openPuzzle() {
        puzzles.openToday()
        showingPuzzle = true
    }

    private var header: some View {
        HStack(spacing: 12) {
            Image(systemName: "square.grid.3x3.fill")
                .font(.system(size: 21, weight: .medium))
                .foregroundStyle(GameStyle.x)
                .frame(width: 44, height: 44)
                .background(GameStyle.surface, in: RoundedRectangle(cornerRadius: 13, style: .continuous))
                .accessibilityHidden(true)

            VStack(alignment: .leading, spacing: 0) {
                Text("ULTIMATE")
                    .font(.system(size: 10, weight: .bold, design: .rounded))
                    .tracking(3.1)
                    .foregroundStyle(GameStyle.muted)
                Text("Tic Tac Toe")
                    .font(.system(size: 24, weight: .bold, design: .rounded))
                    .tracking(-0.55)
                    .foregroundStyle(GameStyle.text)
                    .lineLimit(1)
                    .minimumScaleFactor(0.65)
            }

            Spacer(minLength: 8)

            Button { openPuzzle() } label: {
                Image(systemName: "puzzlepiece.fill")
                    .font(.system(size: 18, weight: .semibold))
                    .foregroundStyle(GameStyle.text)
                    .frame(width: 44, height: 44)
                    .background(GameStyle.surface, in: Circle())
                    .overlay(Circle().strokeBorder(GameStyle.outline))
                    .overlay(alignment: .topTrailing) {
                        if puzzles.isWaiting {
                            Circle().fill(GameStyle.o)
                                .frame(width: 13, height: 13)
                                .overlay(Circle().strokeBorder(GameStyle.background, lineWidth: 2))
                        }
                    }
            }
            .buttonStyle(.plain)
            .accessibilityLabel("Daily puzzle")
            .accessibilityValue(puzzles.isWaiting ? "Today's puzzle is waiting" : "Done for today")
            .accessibilityIdentifier("daily-puzzle")

            Menu {
                Button("Daily puzzle", systemImage: "puzzlepiece") { openPuzzle() }
                    .accessibilityIdentifier("daily-puzzle-menu")
                Button("Challenge a friend", systemImage: "person.badge.plus") { gameCenter.challengeFriend() }
                    .accessibilityIdentifier("challenge-friend-menu")
                Button("Interactive tutorial", systemImage: "hand.tap") { showingTutorial = true }
                Button("Quick rules", systemImage: "questionmark.circle") { showingRules = true }
                Button("Statistics", systemImage: "chart.bar") { showingStatistics = true }
                Button("Leaderboards", systemImage: "list.number") { gameCenter.showLeaderboards() }
                Button("Achievements", systemImage: "trophy") { gameCenter.showAchievements() }
                // The privacy action lives inside the same entry, even after purchase.
                if AppFeatureFlags.removeAdsAvailable || ads.privacyOptionsRequired {
                    Button("Remove Ads", systemImage: "cart") {
                        showingShop = true
                    }
                    .accessibilityIdentifier("remove-ads-menu")
                }
                Button("Settings", systemImage: "gearshape") { showingSettings = true }
            } label: {
                Image(systemName: "ellipsis")
                    .font(.system(size: 19, weight: .semibold))
                    .foregroundStyle(GameStyle.text)
                    .frame(width: 44, height: 44)
                    .background(GameStyle.surface, in: Circle())
                    .overlay(Circle().strokeBorder(GameStyle.outline))
            }
            .accessibilityLabel("More options")
        }
    }

    private var modeControls: some View {
        HStack(spacing: 10) {
            Button {
                if online {
                    gameCenter.playOnline()
                } else {
                    showingNewGame = true
                }
            } label: {
                HStack(spacing: 8) {
                    Image(systemName: online ? "person.2.fill" : session.mode == .solo ? "cpu" : "person.2")
                        .font(.system(size: 13, weight: .semibold))
                    Text(modeLabel)
                        .font(.system(size: 13, weight: .semibold))
                        .lineLimit(1)
                        .minimumScaleFactor(0.85)
                    Image(systemName: "chevron.down")
                        .font(.system(size: 10, weight: .semibold))
                        .foregroundStyle(GameStyle.muted)
                }
                .foregroundStyle(GameStyle.text)
                .padding(.horizontal, 13)
                .frame(height: 40)
                .background(GameStyle.surface, in: Capsule())
                .overlay(Capsule().strokeBorder(GameStyle.outline))
            }
            .buttonStyle(.plain)
            .accessibilityLabel(online ? "Game Center matches" : "Change local game mode")

            Spacer(minLength: 0)

            Button {
                if online {
                    gameCenter.closeOnlineBoard()
                } else {
                    gameCenter.playOnline()
                }
            } label: {
                HStack(spacing: 7) {
                    Image(systemName: online ? GameStyle.deviceSymbol : "person.2.fill")
                    Text(online ? "Local game" :
                         gameCenter.yourTurnCount > 0 ? "Your turn (\(gameCenter.yourTurnCount))" : "Play online")
                }
                .font(.system(size: 13, weight: .bold))
                .foregroundStyle(GameStyle.onAccent)
                .padding(.horizontal, 15)
                .frame(height: 40)
                .background(GameStyle.x, in: Capsule())
            }
            .buttonStyle(.plain)
        }
    }

    private var modeLabel: String {
        if online { return "Game Center" }
        if session.mode == .solo { return "Computer · \(session.difficulty.label)" }
        return "Pass and play"
    }

    private var turnPanel: some View {
        HStack(spacing: 13) {
            ZStack {
                RoundedRectangle(cornerRadius: 13, style: .continuous)
                    .fill(turnColor.opacity(0.12))
                if displayedGame.result == .drawn {
                    Image(systemName: "equal")
                        .font(.system(size: 23, weight: .bold))
                        .foregroundStyle(GameStyle.muted)
                } else if displayedGame.result.isFinished {
                    Image(systemName: "trophy.fill")
                        .font(.system(size: 23, weight: .semibold))
                        .foregroundStyle(turnColor)
                } else {
                    Text(displayedGame.currentPlayer.symbol)
                        .font(.system(size: 29, weight: .heavy, design: .rounded))
                        .foregroundStyle(turnColor)
                }
            }
            .frame(width: 52, height: 52)

            VStack(alignment: .leading, spacing: 3) {
                Text(statusTitle)
                    .font(.system(size: 21, weight: .bold, design: .rounded))
                    .tracking(-0.35)
                    .foregroundStyle(GameStyle.text)
                    .lineLimit(1)
                    .minimumScaleFactor(0.85)
                Text(statusDetail)
                    .font(.system(size: 12.5, weight: .medium))
                    .foregroundStyle(GameStyle.muted)
                    .lineLimit(2)
                    .fixedSize(horizontal: false, vertical: true)
            }

            Spacer(minLength: 0)
        }
        .padding(13)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(GameStyle.surface, in: RoundedRectangle(cornerRadius: 19, style: .continuous))
        .overlay(
            RoundedRectangle(cornerRadius: 19, style: .continuous)
                .strokeBorder(GameStyle.outline, lineWidth: 1)
        )
        .accessibilityElement(children: .combine)
        .accessibilityIdentifier("turn-status")
    }

    private var turnColor: Color {
        switch displayedGame.result {
        case .won(let mark): return GameStyle.color(for: mark)
        case .ongoing: return GameStyle.color(for: displayedGame.currentPlayer)
        case .drawn: return GameStyle.muted
        }
    }

    private var statusTitle: String {
        if online && gameCenter.isSubmitting { return "Sending move…" }
        if online && gameCenter.isRefreshing { return "Refreshing match…" }
        if online && gameCenter.needsRefresh { return "Refresh required" }
        if online && gameCenter.currentMatch?.status == .ended && !displayedGame.result.isFinished {
            return "Match ended"
        }
        switch displayedGame.result {
        case .won(let mark):
            if online { return gameCenter.localMark == mark ? "You win!" : "Opponent wins" }
            if session.mode == .solo { return mark == .x ? "You win!" : "Computer wins" }
            return "\(mark.symbol) wins!"
        case .drawn: return "It's a draw"
        case .ongoing:
            if online { return gameCenter.isMyTurn ? "Your turn" : "Waiting for opponent" }
            if session.isThinking { return "Computer is thinking…" }
            if session.mode == .solo { return "Your move" }
            return "\(session.game.currentPlayer.symbol)'s turn"
        }
    }

    private var statusDetail: String {
        if displayedGame.result.isFinished {
            return online ? "The Game Center match is complete." : "Start a new game to play again."
        }
        if online && gameCenter.currentMatch?.status == .ended {
            return "Open your matches or return to a local game."
        }
        if online && gameCenter.needsRefresh {
            return "Refresh to confirm the latest board before playing."
        }
        if online && !gameCenter.isMyTurn {
            return "Your opponent has the next move."
        }
        if !online && session.isThinking {
            return "The computer is choosing a square."
        }
        if let destination = displayedGame.forcedBoard,
           displayedGame.legalBoards == [destination] {
            return "Play in the \(BoardPosition.names[destination]) board."
        }
        return displayedGame.moves.isEmpty ? "Choose any square to begin." : "Free choice — play in any open board."
    }

    private var scoreboard: some View {
        HStack(spacing: 0) {
            scoreCell(
                title: session.mode == .solo ? "YOU" : "PLAYER X",
                value: session.scores.xWins,
                mark: .x
            )
            scoreDivider
            scoreCell(title: "DRAWS", value: session.scores.draws, mark: nil)
            scoreDivider
            scoreCell(
                title: session.mode == .solo ? "COMPUTER" : "PLAYER O",
                value: session.scores.oWins,
                mark: .o
            )
        }
        .padding(.vertical, 11)
        .background(GameStyle.surface, in: RoundedRectangle(cornerRadius: 17, style: .continuous))
        .overlay(RoundedRectangle(cornerRadius: 17, style: .continuous).strokeBorder(GameStyle.outline))
        .accessibilityIdentifier("match-scores")
    }

    private var scoreDivider: some View {
        Rectangle()
            .fill(GameStyle.outline)
            .frame(width: 1, height: 25)
    }

    private func scoreCell(title: String, value: Int, mark: Mark?) -> some View {
        HStack(spacing: 6) {
            if let mark {
                Text(mark.symbol)
                    .font(.system(size: 16, weight: .heavy, design: .rounded))
                    .foregroundStyle(GameStyle.color(for: mark))
            }
            VStack(alignment: .leading, spacing: 1) {
                Text(title)
                    .font(.system(size: 9, weight: .semibold))
                    .tracking(0.8)
                    .foregroundStyle(GameStyle.muted)
                    .lineLimit(1)
                    .minimumScaleFactor(0.75)
                Text(value.formatted())
                    .font(.system(size: 18, weight: .bold, design: .rounded))
                    .monospacedDigit()
                    .foregroundStyle(GameStyle.text)
            }
        }
        .frame(maxWidth: .infinity)
        .accessibilityElement(children: .combine)
        .accessibilityLabel("\(title), \(value)")
    }

    @ViewBuilder
    private var finishedGameActions: some View {
        if let shareHeadline {
            ShareResultButton(game: displayedGame, headline: shareHeadline)
        }
        Button { showingReplay = true } label: {
            Label("Watch replay", systemImage: "play.rectangle")
                .font(.subheadline.weight(.semibold))
                .foregroundStyle(GameStyle.x)
                .frame(maxWidth: .infinity, minHeight: 44)
        }
        .buttonStyle(.plain)
        .accessibilityIdentifier("watch-replay")
    }

    private var gameActions: some View {
        HStack(spacing: 10) {
            if online {
                if gameCenter.currentMatch?.status == .ended {
                    actionButton("Matches", icon: "person.2", prominent: false, enabled: true) {
                        gameCenter.playOnline()
                    }
                    actionButton(
                        gameCenter.isRematching ? "Starting…" : "Rematch",
                        icon: "arrow.triangle.2.circlepath", prominent: true,
                        enabled: !gameCenter.isRematching
                    ) { gameCenter.rematch() }
                } else {
                    actionButton(gameCenter.isRefreshing ? "Refreshing…" : "Refresh", icon: "arrow.clockwise", prominent: false, enabled: !gameCenter.isSubmitting && !gameCenter.isRefreshing) {
                        gameCenter.refresh()
                        gameCenter.refreshTurnCounts()
                    }
                    actionButton("Matches", icon: "person.2", prominent: true, enabled: true) {
                        gameCenter.playOnline()
                    }
                }
            } else {
                actionButton(
                    "Undo", icon: "arrow.uturn.backward",
                    prominent: false, enabled: !session.game.moves.isEmpty
                ) {
                    session.undoTurn()
                }
                actionButton("New game", icon: "plus", prominent: true, enabled: true) {
                    showingNewGame = true
                }
            }
        }
    }

    private func actionButton(
        _ title: String,
        icon: String,
        prominent: Bool,
        enabled: Bool,
        action: @escaping () -> Void
    ) -> some View {
        Button(action: action) {
            Label(title, systemImage: icon)
                .font(.system(size: 14, weight: .semibold))
                .frame(maxWidth: .infinity)
                .frame(height: 46)
                .foregroundStyle(prominent ? GameStyle.onAccent : GameStyle.text)
                .background(
                    prominent ? GameStyle.x : GameStyle.surface,
                    in: RoundedRectangle(cornerRadius: 13, style: .continuous)
                )
                .overlay(
                    RoundedRectangle(cornerRadius: 13, style: .continuous)
                        .strokeBorder(prominent ? Color.clear : GameStyle.outline)
                )
        }
        .buttonStyle(.plain)
        .disabled(!enabled)
        .opacity(enabled ? 1.0 : 0.45)
    }
}

enum BoardPosition {
    static let names = [
        "top-left", "top-middle", "top-right",
        "middle-left", String(localized: "center"), "middle-right",
        "bottom-left", "bottom-middle", "bottom-right"
    ]
}

struct UltimateBoardView: View {
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    let game: UltimateGame
    let canInteract: Bool
    let onSelect: (Int, Int) -> Void

    var body: some View {
        VStack(spacing: 7) {
            ForEach(0..<3, id: \.self) { row in
                HStack(spacing: 7) {
                    ForEach(0..<3, id: \.self) { column in
                        let index = row * 3 + column
                        MiniBoardView(
                            index: index,
                            cells: game.cells[index],
                            result: game.boardResults[index],
                            canInteract: canInteract && game.legalBoards.contains(index),
                            isForced: game.forcedBoard == index && game.legalBoards == [index],
                            macroWinner: game.macroWinningLine?.contains(index) == true,
                            destinationFor: { game.destination(after: Move(board: index, cell: $0)) },
                            highlightColor: GameStyle.color(for: game.currentPlayer),
                            lastCell: game.moves.last?.board == index ? game.moves.last?.cell : nil,
                            onSelect: { onSelect(index, $0) }
                        )
                        .aspectRatio(1, contentMode: .fit)
                    }
                }
            }
        }
        .padding(9)
        .background(
            GameStyle.board,
            in: RoundedRectangle(cornerRadius: 23, style: .continuous)
        )
        .overlay(
            RoundedRectangle(cornerRadius: 23, style: .continuous)
                .strokeBorder(GameStyle.outline, lineWidth: 1)
        )
        .shadow(color: GameStyle.shadow, radius: 18, x: 0, y: 9)
        .aspectRatio(1, contentMode: .fit)
        .animation(reduceMotion ? nil : .easeOut(duration: 0.17), value: game.moves.count)
        .accessibilityIdentifier("ultimate-board")
    }
}

private struct MiniBoardView: View {
    @Environment(\.colorScheme) private var colorScheme

    let index: Int
    let cells: [Mark?]
    let result: GameResult
    let canInteract: Bool
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    let isForced: Bool
    let macroWinner: Bool
    let destinationFor: (Int) -> MoveDestination?
    let highlightColor: Color
    let lastCell: Int?
    let onSelect: (Int) -> Void

    var body: some View {
        ZStack {
            RoundedRectangle(cornerRadius: 11, style: .continuous)
                .fill(backgroundColor)

            // Keep every played square visible after a small board is won.
            VStack(spacing: 2.5) {
                ForEach(0..<3, id: \.self) { row in
                    HStack(spacing: 2.5) {
                        ForEach(0..<3, id: \.self) { column in
                            let cell = row * 3 + column
                            Button {
                                onSelect(cell)
                            } label: {
                                GeometryReader { geometry in
                                    ZStack {
                                        RoundedRectangle(cornerRadius: 3.5, style: .continuous)
                                            .fill(GameStyle.cell.opacity(cells[cell] == nil ? 0.66 : 1.0))
                                        // Tint the *cells*, not just the gaps around them:
                                        // a claimed board should read as filled at a glance.
                                        if case .won(let winner) = result {
                                            RoundedRectangle(cornerRadius: 3.5, style: .continuous)
                                                .fill(GameStyle.color(for: winner).opacity(
                                                    colorScheme == .dark ? 0.32 : 0.24
                                                ))
                                        }
                                        if let mark = cells[cell] {
                                            Text(mark.symbol)
                                                .font(.system(
                                                    size: geometry.size.width * 0.70,
                                                    weight: .bold,
                                                    design: .rounded
                                                ))
                                                .foregroundStyle(GameStyle.color(for: mark))
                                        }
                                    }
                                    .overlay {
                                        if lastCell == cell {
                                            RoundedRectangle(cornerRadius: 3.5, style: .continuous)
                                                .strokeBorder(GameStyle.text.opacity(0.6), lineWidth: 1.5)
                                        }
                                    }
                                }
                                .aspectRatio(1, contentMode: .fit)
                            }
                            .buttonStyle(.plain)
                            .disabled(!canInteract || result != .ongoing || cells[cell] != nil)
                            .accessibilityLabel(
                                "\(BoardPosition.names[index]) board, \(BoardPosition.names[cell]) square, " +
                                "\(cells[cell]?.symbol ?? "empty")"
                            )
                            .accessibilityHint(
                                canInteract && result == .ongoing && cells[cell] == nil
                                    ? "\(destinationFor(cell)?.description ?? ""). Double tap to place a mark" : "Unavailable"
                            )
                            .accessibilityIdentifier("board-\(index)-cell-\(cell)")
                        }
                    }
                }
            }
            .padding(5)

            if case .won(let mark) = result {
                WinningLineOverlay(line: UltimateGame.winningLine(in: cells), mark: mark)
                    .padding(5)
                    .allowsHitTesting(false)
            }
        }
        .overlay {
            // Claimed boards are color-filled, with NO border or inner ring.
            // The current player's double outline marks the required board.
            if result == .ongoing {
                RoundedRectangle(cornerRadius: 11, style: .continuous)
                    .strokeBorder(
                        isForced ? highlightColor : GameStyle.outline,
                        lineWidth: isForced ? 3.5 : 1
                    )
                    .allowsHitTesting(false)
            } else if result == .drawn {
                RoundedRectangle(cornerRadius: 11, style: .continuous)
                    .strokeBorder(GameStyle.muted.opacity(0.5), lineWidth: 1)
                    .allowsHitTesting(false)
            }
        }
        .overlay {
            if isForced && result == .ongoing {
                RoundedRectangle(cornerRadius: 8, style: .continuous)
                    .strokeBorder(GameStyle.surface.opacity(0.95), lineWidth: 1.4)
                    .padding(4)
                    .allowsHitTesting(false)
            }
        }
        .overlay {
            if macroWinner {
                RoundedRectangle(cornerRadius: 11)
                    .strokeBorder(GameStyle.text, style: StrokeStyle(lineWidth: 3, dash: [5, 3]))
                    .allowsHitTesting(false)
                    .accessibilityHidden(true)
            }
        }
        .shadow(color: isForced ? highlightColor.opacity(0.32) : .clear, radius: isForced ? 8 : 0)
        .animation(reduceMotion ? nil : .easeOut(duration: 0.22), value: isForced)
        .accessibilityElement(children: .contain)
        .accessibilityLabel("\(BoardPosition.names[index]) board, \(boardDescription)\(macroWinner ? ", part of the whole-match winning line" : "")")
    }

    private var backgroundColor: Color {
        switch result {
        case .won(let mark):
            return GameStyle.color(for: mark).opacity(colorScheme == .dark ? 0.46 : 0.34)
        case .drawn: return GameStyle.muted.opacity(0.12)
        case .ongoing: return isForced ? highlightColor.opacity(0.07) : GameStyle.tile
        }
    }

    private var boardDescription: String {
        switch result {
        case .won(let mark): return "won by \(mark.symbol)"
        case .drawn: return "drawn"
        case .ongoing: return isForced ? "required destination" : "unfinished"
        }
    }
}

private struct WinningLineOverlay: View {
    let line: [Int]?
    let mark: Mark

    var body: some View {
        GeometryReader { geometry in
            if let line, line.count == 3 {
                let path = Path { path in
                    let gap: CGFloat = 2.5
                    let width = (geometry.size.width - gap * 2) / 3
                    func center(_ index: Int) -> CGPoint {
                        CGPoint(
                            x: CGFloat(index % 3) * (width + gap) + width / 2,
                            y: CGFloat(index / 3) * (width + gap) + width / 2
                        )
                    }
                    path.move(to: center(line[0]))
                    path.addLine(to: center(line[2]))
                }
                // The contrasting under-stroke keeps the winning line readable
                // against the richer claimed-board tint in both appearances.
                path.stroke(
                    GameStyle.surface.opacity(0.94),
                    style: StrokeStyle(lineWidth: 6, lineCap: .round)
                )
                path.stroke(
                    GameStyle.color(for: mark),
                    style: StrokeStyle(lineWidth: 3.6, lineCap: .round)
                )
            }
        }
    }
}

struct NewGameSheet: View {
    @Environment(\.dismiss) private var dismiss
    @State private var selectedMode: GameMode
    @State private var selectedDifficulty: Difficulty
    let onStart: (GameMode, Difficulty) -> Void
    let onChallengeFriend: () -> Void

    init(mode: GameMode, difficulty: Difficulty,
         onStart: @escaping (GameMode, Difficulty) -> Void,
         onChallengeFriend: @escaping () -> Void) {
        _selectedMode = State(initialValue: mode)
        _selectedDifficulty = State(initialValue: difficulty)
        self.onStart = onStart
        self.onChallengeFriend = onChallengeFriend
    }

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 22) {
                    VStack(alignment: .leading, spacing: 6) {
                        Text("How do you want to play?")
                            .font(.system(size: 23, weight: .bold, design: .rounded))
                        Text("Your match scores carry over between games.")
                            .font(.subheadline)
                            .foregroundStyle(GameStyle.muted)
                    }

                    VStack(alignment: .leading, spacing: 10) {
                        Text("PLAYERS").font(.caption.weight(.semibold)).tracking(1.5)
                            .foregroundStyle(GameStyle.muted)
                        Picker("Players", selection: $selectedMode) {
                            ForEach(GameMode.allCases) { mode in Text(mode.label).tag(mode) }
                        }
                        .pickerStyle(.segmented)
                    }

                    if selectedMode == .solo {
                        VStack(alignment: .leading, spacing: 10) {
                            Text("DIFFICULTY").font(.caption.weight(.semibold)).tracking(1.5)
                                .foregroundStyle(GameStyle.muted)
                            Picker("Difficulty", selection: $selectedDifficulty) {
                                ForEach(Difficulty.allCases) { level in Text(level.label).tag(level) }
                            }
                            .pickerStyle(.segmented)
                        }
                    }

                    Button {
                        onStart(selectedMode, selectedDifficulty)
                        dismiss()
                    } label: {
                        Text("Start game")
                            .font(.headline)
                            .foregroundStyle(GameStyle.onAccent)
                            .frame(maxWidth: .infinity)
                            .frame(height: 50)
                            .background(GameStyle.x, in: RoundedRectangle(cornerRadius: 14, style: .continuous))
                    }
                    .buttonStyle(.plain)

                    Button {
                        onChallengeFriend()
                        dismiss()
                    } label: {
                        Label("Challenge a friend online", systemImage: "person.badge.plus")
                            .font(.headline)
                            .foregroundStyle(GameStyle.text)
                            .frame(maxWidth: .infinity, minHeight: 50)
                            .background(GameStyle.surface, in: RoundedRectangle(cornerRadius: 14, style: .continuous))
                            .overlay(RoundedRectangle(cornerRadius: 14, style: .continuous)
                                .strokeBorder(GameStyle.outline))
                    }
                    .buttonStyle(.plain)
                    .accessibilityHint("Opens Game Center to invite someone")
                    .accessibilityIdentifier("challenge-friend")
                }
                .padding(24)
            }
            .scrollIndicators(.hidden)
            .background(GameStyle.background.ignoresSafeArea())
            .navigationTitle("New game")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Cancel") { dismiss() }
                }
            }
        }
        .halfHeightOnPhone()
    }
}

private struct RulesSheet: View {
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 20) {
                    rule("1", title: "Play in a small board",
                         detail: "There are nine boards. X starts and can play anywhere.")
                    rule("2", title: "Send the next player",
                         detail: "The square you choose determines your opponent's next board. A top-right move sends them to the top-right board.")
                    rule("3", title: "Free moves",
                         detail: "If the destination board is already won or filled, the next player may choose any unfinished board.")
                    rule("4", title: "Win the big board",
                         detail: "Win three small boards in a row. Drawn boards count for neither player. If all boards finish without a winner, the match is a draw.")

                    Text("A teal outline shows the board where you can play next.")
                        .font(.subheadline)
                        .foregroundStyle(GameStyle.muted)
                        .padding(.top, 5)
                }
                .padding(24)
            }
            .background(GameStyle.background.ignoresSafeArea())
            .navigationTitle("How to play")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .confirmationAction) {
                    Button("Done") { dismiss() }
                }
            }
        }
    }

    private func rule(_ number: String, title: String, detail: String) -> some View {
        HStack(alignment: .top, spacing: 14) {
            Text(number)
                .font(.headline.monospacedDigit())
                .foregroundStyle(GameStyle.x)
                .frame(width: 24, alignment: .leading)
            VStack(alignment: .leading, spacing: 5) {
                Text(title).font(.headline)
                Text(detail).font(.body).foregroundStyle(GameStyle.muted)
            }
        }
    }
}

#if DEBUG
#Preview("Light") {
    ContentView(
        session: GameSession(),
        gameCenter: GameCenterManager(),
        purchases: PurchaseManager(),
        ads: AdManager(),
        statistics: GameStatisticsStore(),
        engagement: EngagementStore(),
        puzzles: DailyPuzzleStore()
    )
    .preferredColorScheme(.light)
}

#Preview("Dark") {
    ContentView(
        session: GameSession(),
        gameCenter: GameCenterManager(),
        purchases: PurchaseManager(),
        ads: AdManager(),
        statistics: GameStatisticsStore(),
        engagement: EngagementStore(),
        puzzles: DailyPuzzleStore()
    )
    .preferredColorScheme(.dark)
}
#endif

/// Places three views: the controls above the board, the board, and the
/// controls below it. Rotating only moves them.
struct GameScreenLayout: Layout {
    static let spacing: CGFloat = 14
    let arrangement: BoardLayout
    let viewport: CGSize

    func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) -> CGSize {
        let width = proposal.width ?? viewport.width
        return CGSize(width: width, height: arrange(subviews, width: width).height)
    }

    func placeSubviews(in bounds: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) {
        for (view, frame) in zip(subviews, arrange(subviews, width: bounds.width).frames) {
            view.place(at: CGPoint(x: bounds.minX + frame.midX, y: bounds.minY + frame.midY),
                       anchor: .center, proposal: ProposedViewSize(frame.size))
        }
    }

    private func arrange(_ views: Subviews, width: CGFloat) -> (frames: [CGRect], height: CGFloat) {
        func height(_ view: Int, _ width: CGFloat) -> CGFloat {
            views[view].sizeThatFits(ProposedViewSize(width: width, height: nil)).height
        }
        switch arrangement {
        case .column(let maxWidth):
            let column = max(0, min(CGFloat(maxWidth), width - 32))
            var y: CGFloat = 18
            let frames = views.indices.map { view in
                let frame = CGRect(x: (width - column) / 2, y: y, width: column, height: height(view, column))
                y = frame.maxY + Self.spacing
                return frame
            }
            return (frames, y - Self.spacing + 28)
        case .sideBySide(let panelWidth):
            let margin = CGFloat(BoardLayout.margin), panel = CGFloat(panelWidth)
            let side = CGFloat(BoardLayout.boardSide(width: viewport.width, height: viewport.height,
                                                     panelWidth: panelWidth))
            let left = (width - side - margin - panel) / 2
            let board = CGRect(x: left, y: (viewport.height - side) / 2, width: side, height: side)
            let above = CGRect(x: board.maxX + margin, y: margin, width: panel, height: height(0, panel))
            let below = CGRect(x: above.minX, y: above.maxY + Self.spacing, width: panel, height: height(2, panel))
            return ([above, board, below], max(viewport.height, below.maxY + margin))
        }
    }
}
