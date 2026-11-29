import Foundation

/// The clickpad reports about 66 times a second. Displays refresh faster,
/// so posting one big step per report looks steppy. This spreads each step
/// over the display frames that follow it, without losing any distance.
struct MotionInterpolator {
    /// Share of the pending distance released on each tick.
    var releaseFraction: Double = 0.6
    /// Leftovers smaller than this are flushed in one go.
    var flushThreshold: Double = 0.05

    private(set) var pendingX = 0.0
    private(set) var pendingY = 0.0

    var isEmpty: Bool { pendingX == 0 && pendingY == 0 }

    mutating func add(dx: Double, dy: Double) {
        pendingX += dx
        pendingY += dy
    }

    mutating func clear() {
        pendingX = 0
        pendingY = 0
    }

    /// Returns the distance to move on this frame.
    mutating func tick() -> (dx: Double, dy: Double) {
        if abs(pendingX) < flushThreshold && abs(pendingY) < flushThreshold {
            let rest = (pendingX, pendingY)
            pendingX = 0
            pendingY = 0
            return rest
        }
        let stepX = pendingX * releaseFraction
        let stepY = pendingY * releaseFraction
        pendingX -= stepX
        pendingY -= stepY
        return (stepX, stepY)
    }
}
