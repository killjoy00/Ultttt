import SwiftUI
import UltimateTTTCore

extension MoveDestination {
    var description: String {
        switch self {
        case .forced(let board): return "Next: \(BoardPosition.names[board])"
        case .freeChoice: return "Next: free choice of open boards"
        case .finished(.won(let mark)): return "\(mark.symbol) wins the match"
        case .finished(.drawn): return "Match ends in a draw"
        case .finished(.ongoing): return "Match continues"
        }
    }

    var shortDescription: String {
        switch self {
        case .forced(let board): return BoardPosition.names[board]
        case .freeChoice: return "Free choice"
        case .finished: return "Match ends"
        }
    }

    var nextBoards: [Int] {
        switch self {
        case .forced(let board): return [board]
        case .freeChoice(let boards): return boards
        case .finished: return []
        }
    }
}

/// The overview remains one-tap play. Focus is an independent, optional
/// larger-cell inspector; tapping a preview never submits a move.
struct MoveFocusView: View {
    let game: UltimateGame
    let canInteract: Bool
    let onPlay: (Int, Int) -> Void

    @ScaledMetric(relativeTo: .caption2) private var cellHeight: CGFloat = 68
    @State private var expanded = false
    @State private var boardChoice: Int?
    @State private var selection: Move?

    private var board: Int? {
        if let boardChoice, game.legalBoards.contains(boardChoice) { return boardChoice }
        return game.legalBoards.first
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            if canInteract && !game.result.isFinished {
                Button {
                    expanded.toggle()
                    selection = nil
                } label: {
                    Label(expanded ? "Close Focus" : "Focus · preview moves",
                          systemImage: expanded ? "chevron.up" : "scope")
                        .font(.subheadline.weight(.semibold))
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .frame(minHeight: 44)
                }
                .buttonStyle(.plain)
                .accessibilityIdentifier("move-focus-toggle")

                if expanded, let board {
                    if game.legalBoards.count > 1 {
                        Picker("Board to inspect", selection: Binding(
                            get: { board }, set: { boardChoice = $0; selection = nil }
                        )) {
                            ForEach(game.legalBoards, id: \.self) { index in
                                Text(BoardPosition.names[index]).tag(index)
                            }
                        }
                        .pickerStyle(.menu)
                    } else {
                        Text("Inspect \(BoardPosition.names[board]) board").font(.subheadline.bold())
                    }
                    Text("Tap a square to inspect its destination. Only Play selected commits the move.")
                        .font(.caption)
                        .foregroundStyle(GameStyle.muted)
                    LazyVGrid(columns: Array(repeating: GridItem(.flexible()), count: 3)) {
                        ForEach(0..<9, id: \.self) { cell in
                            let move = Move(board: board, cell: cell)
                            let destination = game.destination(after: move)
                            Button {
                                selection = move
                            } label: {
                                VStack(spacing: 3) {
                                    Text(game.cells[board][cell]?.symbol ?? "+")
                                        .font(.title2.bold())
                                    if let destination {
                                        Text(destination.shortDescription)
                                            .font(.caption2)
                                            .multilineTextAlignment(.center)
                                    }
                                }
                                .frame(maxWidth: .infinity, minHeight: cellHeight)
                                .padding(4)
                                .background(GameStyle.cell, in: RoundedRectangle(cornerRadius: 8))
                                .overlay(RoundedRectangle(cornerRadius: 8)
                                    .strokeBorder(selection == move ? GameStyle.x : GameStyle.outline,
                                                  lineWidth: selection == move ? 3 : 1))
                            }
                            .buttonStyle(.plain)
                            .disabled(destination == nil)
                            .accessibilityLabel("\(BoardPosition.names[board]) board, \(BoardPosition.names[cell]) square, \(game.cells[board][cell]?.symbol ?? "empty")")
                            .accessibilityHint(destination.map { "\($0.description). Preview only." } ?? "Unavailable")
                            .accessibilityAddTraits(selection == move ? .isSelected : [])
                            .accessibilityIdentifier("focus-\(board)-\(cell)")
                        }
                    }
                    if let selection, selection.board == board,
                       let destination = game.destination(after: selection) {
                        HStack(alignment: .center, spacing: 12) {
                            VStack(spacing: 2) {
                                ForEach(0..<3, id: \.self) { row in
                                    HStack(spacing: 2) {
                                        ForEach(0..<3, id: \.self) { col in
                                            let index = row * 3 + col
                                            RoundedRectangle(cornerRadius: 2)
                                                .strokeBorder(GameStyle.text, lineWidth: destination.nextBoards.contains(index) ? 2 : 0.5)
                                                .background(destination.nextBoards.contains(index) ? GameStyle.x.opacity(0.25) : GameStyle.cell)
                                                .frame(width: 14, height: 14)
                                        }
                                    }
                                }
                            }
                            .accessibilityHidden(true)
                            Text(destination.description)
                                .font(.subheadline.bold())
                                .accessibilityIdentifier("focus-destination")
                            Spacer(minLength: 0)
                        }
                        Button {
                            guard canInteract, game.canPlay(selection) else { return }
                            self.selection = nil
                            onPlay(selection.board, selection.cell)
                        } label: {
                            Text("Play selected square")
                                .font(.subheadline.weight(.semibold))
                                .multilineTextAlignment(.center)
                                .foregroundStyle(GameStyle.onAccent)
                                .padding(.horizontal, 12)
                                .padding(.vertical, 8)
                                .frame(maxWidth: .infinity, minHeight: 44)
                                .background(GameStyle.x, in: RoundedRectangle(cornerRadius: 14, style: .continuous))
                        }
                        .buttonStyle(.plain)
                        .accessibilityIdentifier("focus-commit")
                    }
                }
            }
        }
        .onChange(of: game) { _, _ in selection = nil; boardChoice = nil }
        .onChange(of: canInteract) { _, _ in selection = nil }
    }
}
