import CoreGraphics
import Foundation

/// A display reduced to the values edge detection needs, so the rules can be
/// unit tested without an attached monitor.
public struct ScreenSnapshot: Equatable, Sendable {
    /// The full display frame (`NSScreen.frame`), in AppKit global coordinates.
    public let frame: CGRect
    /// The usable frame (`NSScreen.visibleFrame`) used for panel placement.
    public let visibleFrame: CGRect

    public init(frame: CGRect, visibleFrame: CGRect) {
        self.frame = frame
        self.visibleFrame = visibleFrame
    }

    public init(frame: CGRect) {
        self.init(frame: frame, visibleFrame: frame)
    }
}

/// Decides whether a pointer location should arm the reveal, and on which display.
public enum ScreenEdgeResolver {
    /// Displays that butt up against each other are treated as adjacent within
    /// this tolerance, so a shared internal edge never reveals a panel.
    public static let adjacencyTolerance: CGFloat = 1.0

    /// The pointer-sensitive strip hugging `side` of `frame`.
    public static func triggerZone(
        for frame: CGRect,
        side: PanelSide,
        triggerWidth: CGFloat
    ) -> CGRect {
        let w = max(1, triggerWidth)
        let x = side == .left ? frame.minX : frame.maxX - w
        return CGRect(x: x, y: frame.minY, width: w, height: frame.height)
    }

    /// `true` when no other display continues immediately beyond `side` of
    /// `screens[index]` **at height `y`**.
    ///
    /// Eligibility is per-segment, not per-display: displays of different
    /// heights or with a vertical offset share only part of an edge, and the
    /// portion that is still outer must keep triggering.
    public static func isEdgeExposed(
        at y: CGFloat,
        of index: Int,
        in screens: [ScreenSnapshot],
        side: PanelSide
    ) -> Bool {
        guard screens.indices.contains(index) else { return false }
        let frame = screens[index].frame
        for (other, snapshot) in screens.enumerated() where other != index {
            let neighbour = snapshot.frame
            // Only a neighbour spanning this height can swallow the edge here.
            guard neighbour.minY <= y, y < neighbour.maxY else { continue }
            switch side {
            case .left:
                if neighbour.maxX >= frame.minX - adjacencyTolerance,
                   neighbour.minX < frame.minX {
                    return false
                }
            case .right:
                if neighbour.minX <= frame.maxX + adjacencyTolerance,
                   neighbour.maxX > frame.maxX {
                    return false
                }
            }
        }
        return true
    }

    /// Index of the display whose eligible outer edge contains `point`, if any.
    /// The display containing the pointer wins, which is what makes the panel
    /// appear on the screen the user actually gestured at.
    public static func triggeredScreenIndex(
        at point: CGPoint,
        screens: [ScreenSnapshot],
        side: PanelSide,
        triggerWidth: CGFloat
    ) -> Int? {
        for (index, snapshot) in screens.enumerated() {
            let zone = triggerZone(for: snapshot.frame, side: side, triggerWidth: triggerWidth)
            guard zone.contains(point) else { continue }
            guard isEdgeExposed(at: point.y, of: index, in: screens, side: side) else { continue }
            return index
        }
        return nil
    }
}
