import CoreTransferable
import SwiftUI
import UniformTypeIdentifiers
import UltimateTTTCore

/// The game's name in the player's own English, matching the App Store there.
enum GameTitle {
    static let full = String(localized: "Ultimate Tic Tac Toe")
}

/// The picture that gets shared: the player's real final board, drawn by the
/// same board view the game uses.
struct ShareCard: View {
    let game: UltimateGame
    let headline: String

    var body: some View {
        VStack(spacing: 16) {
            Text(verbatim: GameTitle.full)
                .font(.system(size: 25, weight: .bold, design: .rounded))
                .foregroundStyle(GameStyle.text)
            UltimateBoardView(game: game, canInteract: false) { _, _ in }
                .frame(width: 344, height: 344)
            Text(headline)
                .font(.system(size: 17, weight: .semibold, design: .rounded))
                .foregroundStyle(GameStyle.text)
                .multilineTextAlignment(.center)
                .fixedSize(horizontal: false, vertical: true)
        }
        .padding(24)
        .frame(width: 392)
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
            message: Text(verbatim: "\(headline)\n\(AppStoreLinks.ultimateTicTacToe.absoluteString)"),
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
