import LinkPresentation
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
    @State private var anchor = ShareAnchor()

    var body: some View {
        Button {
            anchor.share(SharedLine(line: line, link: Self.link))
        } label: {
            Label("Share result", systemImage: "square.and.arrow.up")
                .font(.subheadline.weight(.semibold))
                .foregroundStyle(GameStyle.x)
                .frame(maxWidth: .infinity, minHeight: 44)
        }
        .buttonStyle(.plain)
        .background(ShareAnchorView(anchor: anchor))
        .accessibilityIdentifier("share-result")
    }
}

/// Not a ShareLink: it leaves the top of the sheet blank for plain text, and giving
/// it a preview to fill that in takes Copy away.
private final class SharedLine: NSObject, UIActivityItemSource {
    private let line: String
    private let message: String

    init(line: String, link: URL) {
        self.line = line
        message = ShareResult.message(line: line, link: link)
    }

    func activityViewControllerPlaceholderItem(_ controller: UIActivityViewController) -> Any { message }

    func activityViewController(_ controller: UIActivityViewController,
                                itemForActivityType type: UIActivity.ActivityType?) -> Any? { message }

    func activityViewController(_ controller: UIActivityViewController,
                                subjectForActivityType type: UIActivity.ActivityType?) -> String { GameTitle.full }

    /// Only the top of the share sheet shows this. It isn't sent.
    func activityViewControllerLinkMetadata(_ controller: UIActivityViewController) -> LPLinkMetadata? {
        let metadata = LPLinkMetadata()
        metadata.title = line
        if let icon = UIImage(named: "ShareIcon") {
            metadata.imageProvider = NSItemProvider(object: icon)
        }
        return metadata
    }
}

/// The spot the share sheet opens from. An iPad points its popover here.
@MainActor
private final class ShareAnchor {
    weak var view: UIView?

    func share(_ line: SharedLine) {
        guard let view,
              let presenter = sequence(first: view as UIResponder, next: \.next)
                .first(where: { $0 is UIViewController }) as? UIViewController,
              presenter.presentedViewController == nil else { return }
        let sheet = UIActivityViewController(activityItems: [line], applicationActivities: nil)
        sheet.popoverPresentationController?.sourceView = view
        sheet.popoverPresentationController?.sourceRect = view.bounds
        presenter.present(sheet, animated: true)
    }
}

private struct ShareAnchorView: UIViewRepresentable {
    let anchor: ShareAnchor

    func makeUIView(context: Context) -> UIView {
        let view = UIView()
        view.isUserInteractionEnabled = false
        anchor.view = view
        return view
    }

    func updateUIView(_ view: UIView, context: Context) { anchor.view = view }
}
