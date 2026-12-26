import Foundation

/// How the game screen uses the space it has. Depends only on the window, so
/// iPad split view and resized windows follow the same rules as full screen.
public enum BoardLayout: Equatable, Sendable {
    /// Everything in one scrolling column no wider than this.
    case column(maxWidth: Double)
    /// Board on the left, controls in a panel of this width on the right.
    case sideBySide(panelWidth: Double)

    public var isSideBySide: Bool {
        if case .sideBySide = self { return true }
        return false
    }

    static let phoneColumn = 520.0
    public static let margin = 20.0
    /// Header, controls and turn panel above the board; Focus, scores and the
    /// Undo and New game buttons below it. All visible without scrolling.
    static let heightAroundBoard = 436.0

    public static func choose(width: Double, height: Double) -> BoardLayout {
        if width >= 700, width > height {
            return .sideBySide(panelWidth: min(380, max(300, width * 0.32)))
        }
        guard width >= 600 else { return .column(maxWidth: phoneColumn) }
        return .column(maxWidth: min(width - 2 * margin, max(phoneColumn, height - heightAroundBoard)))
    }

    /// The largest square that fits next to the panel.
    public static func boardSide(width: Double, height: Double, panelWidth: Double) -> Double {
        max(0, min(height - 2 * margin, width - panelWidth - 3 * margin))
    }
}
