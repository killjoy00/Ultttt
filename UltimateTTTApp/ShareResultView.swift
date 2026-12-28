import SwiftUI
import UltimateTTTCore

/// The game's name in the player's own English, matching the App Store there.
enum GameTitle {
    static let full = String(localized: "Ultimate Tic Tac Toe")
}

/// Shares one sentence and a link, with no picture: Messages crops a wide picture
/// and shows it large, so its words can't be read.
struct ShareResultButton: View {
    /// Not the App Store page, whose own picture fills the message. This page has
    /// only an icon, so its preview stays small, and it links to both stores.
    private static let link = URL(string: "https://killjoy00.github.io/Ultttt/")!
    let line: String

    var body: some View {
        ShareLink(
            item: ShareResult.message(line: line, link: Self.link),
            subject: Text(verbatim: GameTitle.full),
            // Only for the top of the share sheet, which is blank for plain text.
            preview: SharePreview(Text(verbatim: line), icon: Image("ShareIcon"))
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
