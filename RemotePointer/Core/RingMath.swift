import Foundation

/// Geometry for the clickpad. Coordinates are normalized: 0...1 on both
/// axes, with the center of the pad at (0.5, 0.5) and y growing downward.
enum RingMath {
    static let center = 0.5

    static func radius(x: Double, y: Double) -> Double {
        let dx = x - center
        let dy = y - center
        return (dx * dx + dy * dy).squareRoot()
    }

    /// Angle around the center in radians. With y growing downward, the
    /// angle grows as the finger travels clockwise.
    static func angle(x: Double, y: Double) -> Double {
        atan2(y - center, x - center)
    }

    /// Shortest signed difference between two angles, in (-pi, pi].
    static func wrappedDelta(from: Double, to: Double) -> Double {
        var delta = (to - from).truncatingRemainder(dividingBy: 2 * Double.pi)
        if delta > Double.pi { delta -= 2 * Double.pi }
        if delta <= -Double.pi { delta += 2 * Double.pi }
        return delta
    }

    /// True when the move from one point to another runs around the ring
    /// rather than toward or away from the center. A swipe that starts at
    /// the edge and heads inward is a cursor move, not a scroll.
    static func isTangential(fromX: Double, fromY: Double, toX: Double, toY: Double,
                             bias: Double = 1.3) -> Bool {
        let rx = fromX - center
        let ry = fromY - center
        let length = (rx * rx + ry * ry).squareRoot()
        guard length > 0.0001 else { return false }
        let ux = rx / length
        let uy = ry / length
        let dx = toX - fromX
        let dy = toY - fromY
        let radial = abs(dx * ux + dy * uy)
        let tangential = abs(dx * uy - dy * ux)
        return tangential > radial * bias
    }
}
