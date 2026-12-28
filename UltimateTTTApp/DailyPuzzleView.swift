import SwiftUI
import UltimateTTTCore

/// Uses the game's own board and layout. No ads appear here.
struct DailyPuzzleView: View {
    @Environment(\.dismiss) private var dismiss
    @Environment(\.dynamicTypeSize) private var textSize
    @ObservedObject var puzzles: DailyPuzzleStore
    @State private var confirmingSolution = false

    var body: some View {
        NavigationStack {
            GeometryReader { window in
                let layout = BoardLayout.choose(width: window.size.width, height: window.size.height)
                ScrollView {
                    GameScreenLayout(arrangement: layout, viewport: window.size) {
                        VStack(alignment: .leading, spacing: GameScreenLayout.spacing) {
                            goal
                            status
                        }
                        UltimateBoardView(game: puzzles.board, canInteract: puzzles.canPlay) { board, cell in
                            puzzles.play(board: board, cell: cell)
                        }
                        .padding(.vertical, 2)
                        VStack(alignment: .leading, spacing: GameScreenLayout.spacing) {
                            actions
                            record
                        }
                    }
                }
                .scrollBounceBehavior(.basedOnSize)
            }
            .scrollIndicators(.hidden)
            .background(GameStyle.background.ignoresSafeArea())
            .foregroundStyle(GameStyle.text)
            .navigationTitle("Daily puzzle #\(String(puzzles.puzzle.number))")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .confirmationAction) {
                    Button("Done") { dismiss() }
                        .accessibilityIdentifier("puzzle-done")
                }
            }
        }
        .tint(GameStyle.x)
        .onChange(of: message.title) { _, title in
            AccessibilityNotification.Announcement("\(title) \(message.detail)").post()
        }
    }

    private var goal: some View {
        VStack(alignment: .leading, spacing: 3) {
            Text("Win in \(puzzles.puzzle.winIn) moves")
                .font(.system(.title, design: .rounded, weight: .bold))
                .accessibilityAddTraits(.isHeader)
            Text("You're X, and it's your move. Only one first move works.")
                .font(.subheadline)
                .foregroundStyle(GameStyle.muted)
                .fixedSize(horizontal: false, vertical: true)
        }
        .accessibilityElement(children: .combine)
        .accessibilityIdentifier("puzzle-goal")
    }

    private struct Message {
        let title: String
        let detail: String
        let symbol: String
        let color: Color
    }

    private var message: Message {
        let attempt = puzzles.attempt
        if puzzles.isBusy {
            return puzzles.ending == .revealed
                ? Message(title: "Here's how", detail: "Watch X win from here.", symbol: "lightbulb.fill", color: GameStyle.x)
                : Message(title: "O is replying…", detail: "O plays its best defence.", symbol: "circle", color: GameStyle.o)
        }
        switch puzzles.ending {
        case .solved:
            return Message(title: "Solved!", detail: attempt.wrongTries == 0
                               ? "First try. A new puzzle arrives at midnight."
                               : "It took \(attempt.wrongTries + 1) tries. A new puzzle arrives at midnight.",
                           symbol: "checkmark", color: GameStyle.x)
        case .revealed:
            return Message(title: "That's the solution", detail: "A new puzzle arrives at midnight.",
                           symbol: "lightbulb.fill", color: GameStyle.muted)
        case nil:
            break
        }
        if puzzles.isMistake {
            return Message(title: "Not that one", detail: mistakeDetail, symbol: "xmark", color: GameStyle.o)
        }
        if attempt.movesLeft < puzzles.puzzle.winIn {
            return Message(title: "Right!", detail: attempt.movesLeft == 1
                               ? "Now finish it: win with this move."
                               : "The win is still there. \(attempt.movesLeft) moves to go.",
                           symbol: "checkmark", color: GameStyle.x)
        }
        let game = puzzles.board
        let place = game.forcedBoard.flatMap { game.legalBoards == [$0] ? BoardPosition.names[$0] : nil }
        return Message(title: "Your move",
                       detail: place.map { "Play in the \($0) board." } ?? "Play in any open board.",
                       symbol: "xmark.app", color: GameStyle.x)
    }

    private var mistakeDetail: String {
        switch puzzles.attempt.game.result {
        case .won: return "O wins the game. Take it back and try again."
        case .drawn: return "The game is a draw. Take it back and try again."
        case .ongoing: return "O's reply stops you winning in time. Take it back and try again."
        }
    }

    private var status: some View {
        let message = message
        return HStack(spacing: 13) {
            Image(systemName: message.symbol)
                .font(.system(size: 22, weight: .bold))
                .foregroundStyle(message.color)
                .frame(width: 48, height: 48)
                .background(message.color.opacity(0.12), in: RoundedRectangle(cornerRadius: 13, style: .continuous))
                .accessibilityHidden(true)
            VStack(alignment: .leading, spacing: 3) {
                Text(message.title)
                    .font(.system(.title3, design: .rounded, weight: .bold))
                Group {
                    if textSize.isAccessibilitySize {
                        // Very large text needs more lines, and must not be cut off.
                        Text(message.detail)
                            .fixedSize(horizontal: false, vertical: true)
                    } else {
                        // Two lines are always reserved, so the board never jumps.
                        Text(message.detail)
                            .lineLimit(2, reservesSpace: true)
                            .minimumScaleFactor(0.7)
                    }
                }
                .font(.footnote.weight(.medium))
                .foregroundStyle(GameStyle.muted)
            }
            Spacer(minLength: 0)
        }
        .padding(13)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(GameStyle.surface, in: RoundedRectangle(cornerRadius: 19, style: .continuous))
        .overlay(RoundedRectangle(cornerRadius: 19, style: .continuous).strokeBorder(GameStyle.outline))
        .accessibilityElement(children: .combine)
        .accessibilityIdentifier("puzzle-status")
    }

    @ViewBuilder
    private var actions: some View {
        if puzzles.ending == .solved && !puzzles.isBusy {
            ShareResultButton(
                game: puzzles.puzzle.start,
                headline: ShareResult.line(for: puzzles.puzzle, wrongTries: puzzles.attempt.wrongTries,
                                           streak: puzzles.streak)
            )
        }
        if puzzles.isMistake && !puzzles.isBusy {
            Button { puzzles.takeBackMistake() } label: {
                Label("Take it back", systemImage: "arrow.uturn.backward")
                    .font(.headline)
                    .foregroundStyle(GameStyle.onAccent)
                    .frame(maxWidth: .infinity, minHeight: 50)
                    .background(GameStyle.x, in: RoundedRectangle(cornerRadius: 14, style: .continuous))
            }
            .buttonStyle(.plain)
            .accessibilityIdentifier("puzzle-take-back")
        }
        if puzzles.canShowSolution {
            Button { confirmingSolution = true } label: {
                Label("Show the solution", systemImage: "lightbulb")
                    .font(.subheadline.weight(.semibold))
                    .foregroundStyle(GameStyle.x)
                    .frame(maxWidth: .infinity, minHeight: 44)
            }
            .buttonStyle(.plain)
            .accessibilityIdentifier("puzzle-show-solution")
            .alert("Show the solution?", isPresented: $confirmingSolution) {
                Button("Show solution") { puzzles.showSolution() }
                Button("Keep trying", role: .cancel) {}
            } message: {
                Text("Today's puzzle won't count toward your streak.")
            }
        }
    }

    private var record: some View {
        HStack(alignment: .top, spacing: 0) {
            figure("Day streak", puzzles.streak, id: "puzzle-streak")
            figure("Best streak", puzzles.progress.bestStreak, id: "puzzle-best")
            figure("Solved", puzzles.progress.solvedCount, id: "puzzle-solved")
        }
        .padding(.vertical, 12)
        .background(GameStyle.surface, in: RoundedRectangle(cornerRadius: 17, style: .continuous))
        .overlay(RoundedRectangle(cornerRadius: 17, style: .continuous).strokeBorder(GameStyle.outline))
    }

    private func figure(_ title: String, _ value: Int, id: String) -> some View {
        VStack(spacing: 2) {
            Text(value.formatted())
                .font(.system(.title2, design: .rounded, weight: .bold))
                .monospacedDigit()
            Text(title)
                .font(.caption.weight(.medium))
                .foregroundStyle(GameStyle.muted)
                .multilineTextAlignment(.center)
                .lineLimit(2)
                .minimumScaleFactor(0.6)
        }
        .frame(maxWidth: .infinity)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(title)
        .accessibilityValue(value.formatted())
        .accessibilityIdentifier(id)
    }
}
