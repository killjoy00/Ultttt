import CoreTransferable
import SwiftUI
import UniformTypeIdentifiers
import UltimateTTTCore

/// The game's name in the player's own English, matching the App Store there.
enum GameTitle {
    static let full = String(localized: "Ultimate Tic Tac Toe")
}

/// The picture that gets shared: the player's real final board, drawn by the
/// same board view the game uses. Wide and short, so it stays small in a chat.
struct ShareCard: View {
    let game: UltimateGame
    let headline: String
    private static let boardSize: CGFloat = 128

    var body: some View {
        HStack(spacing: 14) {
            // Drawn at its size in the game, then shrunk, so its proportions stay right.
            UltimateBoardView(game: game, canInteract: false) { _, _ in }
                .frame(width: 344, height: 344)
                .scaleEffect(Self.boardSize / 344)
                .frame(width: Self.boardSize, height: Self.boardSize)
            VStack(alignment: .leading, spacing: 6) {
                Text(verbatim: GameTitle.full)
                    .font(.system(size: 13, weight: .semibold, design: .rounded))
                    .foregroundStyle(GameStyle.muted)
                    .lineLimit(1)
                Text(headline)
                    .font(.system(size: 18, weight: .bold, design: .rounded))
                    .foregroundStyle(GameStyle.text)
            }
            .minimumScaleFactor(0.8)
            .frame(maxWidth: .infinity, alignment: .leading)
        }
        .padding(12)
        .frame(width: 340, height: Self.boardSize + 24)
        .background(GameStyle.background)
    }
}

/// Rendered only when the share sheet asks for it, not on every redraw.
struct SharedResult: Transferable {
    let game: UltimateGame
    let headline: String
    let colorScheme: ColorScheme

    enum RenderError: Error { case noImage }

    @MainActor
    func image() throws -> UIImage {
        let renderer = ImageRenderer(
            content: ShareCard(game: game, headline: headline)
                .environment(\.colorScheme, colorScheme)
                .environment(\.dynamicTypeSize, .large)
        )
        renderer.scale = 3
        renderer.isOpaque = true
        guard let image = renderer.uiImage else { throw RenderError.noImage }
        return image
    }

    @MainActor
    func png() throws -> Data {
        guard let data = try image().pngData() else { throw RenderError.noImage }
        return data
    }

    static var transferRepresentation: some TransferRepresentation {
        DataRepresentation(exportedContentType: .png) { try await $0.png() }
            .suggestedFileName("\(GameTitle.full).png")
    }
}

struct ShareResultButton: View {
    @Environment(\.colorScheme) private var colorScheme
    let game: UltimateGame
    let headline: String

    var body: some View {
        let result = SharedResult(game: game, headline: headline, colorScheme: colorScheme)
        ShareLink(
            item: result,
            subject: Text(verbatim: GameTitle.full),
            // The picture already says the result, so the message is only the link.
            message: Text(verbatim: AppStoreLinks.ultimateTicTacToe.absoluteString),
            preview: SharePreview(headline, image: result)
        ) {
            Label("Share result", systemImage: "square.and.arrow.up")
                .font(.subheadline.weight(.semibold))
                .foregroundStyle(GameStyle.x)
                .frame(maxWidth: .infinity, minHeight: 44)
        }
        .buttonStyle(.plain)
        .accessibilityIdentifier("share-result")
    }
}
