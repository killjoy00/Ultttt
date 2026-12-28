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
            Text("Win in the fewest moves")
                .font(.system(.title, design: .rounded, weight: .bold))
                .accessibilityAddTraits(.isHeader)
            Text("You're X. Your first win is your score.")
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
        let attempt = puzzles.attempt, best = puzzles.puzzle.winIn
        if puzzles.isShowingSolution {
            return puzzles.isBusy
                ? Message(title: "Here's how", detail: "Watch X win from here.", symbol: "lightbulb.fill", color: GameStyle.x)
                : Message(title: "The quickest win", detail: "It takes \(best) moves. A new puzzle arrives at midnight.",
                          symbol: "lightbulb.fill", color: GameStyle.muted)
        }
        if puzzles.isBusy {
            return Message(title: "O is replying…", detail: "It always finds its best move.", symbol: "circle", color: GameStyle.o)
        }
        switch attempt.game.result {
        case .won(.x):
            return Message(title: "You won in \(attempt.moveCount) moves!",
                           detail: (attempt.isBest ? "Nobody can do it in fewer." : "It can be done in \(best).")
                               + " A new puzzle arrives at midnight.",
                           symbol: "checkmark", color: GameStyle.x)
        case .won(.o):
            return Message(title: "O won this one", detail: "Try again. Any win today counts.",
                           symbol: "xmark", color: GameStyle.o)
        case .drawn:
            return Message(title: "It's a draw", detail: "Try again. Any win today counts.",
                           symbol: "equal", color: GameStyle.muted)
        case .ongoing:
            break
        }
        let game = puzzles.board
        let place = game.forcedBoard.flatMap { game.legalBoards == [$0] ? BoardPosition.names[$0] : nil }
        let destination = place.map { "Play in the \($0) board." } ?? "Play in any open board."
        let played = attempt.moveCount
        return Message(title: "Your move",
                       detail: played == 0 ? destination : "\(played) \(played == 1 ? "move" : "moves") so far. " + destination,
                       symbol: "xmark.app", color: GameStyle.x)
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
                    .fixedSize(horizontal: false, vertical: true)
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
        if let score = puzzles.score, !puzzles.isBusy {
            ShareResultButton(
                game: puzzles.puzzle.start,
                headline: ShareResult.line(for: puzzles.puzzle, moves: score, tries: puzzles.tries,
                                           streak: puzzles.streak)
            )
        }
        if puzzles.canStartAgain {
            let isOver = puzzles.attempt.isFinished
            Button { puzzles.startAgain() } label: {
                Label(isOver ? "Try again" : "Start again", systemImage: "arrow.counterclockwise")
                    .font(isOver ? .headline : .subheadline.weight(.semibold))
                    .foregroundStyle(isOver ? GameStyle.onAccent : GameStyle.x)
                    .frame(maxWidth: .infinity, minHeight: isOver ? 50 : 44)
                    .background(isOver ? GameStyle.x : .clear, in: RoundedRectangle(cornerRadius: 14, style: .continuous))
                    .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .accessibilityIdentifier("puzzle-start-again")
        }
        if puzzles.canShowSolution {
            Button {
                if puzzles.score == nil { confirmingSolution = true } else { puzzles.showSolution() }
            } label: {
                Label("Show the quickest win", systemImage: "lightbulb")
                    .font(.subheadline.weight(.semibold))
                    .foregroundStyle(GameStyle.x)
                    .frame(maxWidth: .infinity, minHeight: 44)
                    .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .accessibilityIdentifier("puzzle-show-solution")
            .alert("Show the quickest win?", isPresented: $confirmingSolution) {
                Button("Show it") { puzzles.showSolution() }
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
