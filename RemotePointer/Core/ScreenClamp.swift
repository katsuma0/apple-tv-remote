import Foundation

/// Keeps the cursor on a screen. With several displays the usable area
/// isn't a rectangle, so this snaps to the nearest point on any display.
enum ScreenClamp {
    static func clamp(_ point: CGPoint, to displays: [CGRect]) -> CGPoint {
        guard !displays.isEmpty else { return point }
        var best = point
        var bestDistance = Double.infinity
        for display in displays where display.width > 0 && display.height > 0 {
            let x = min(max(point.x, display.minX), display.maxX - 1)
            let y = min(max(point.y, display.minY), display.maxY - 1)
            let dx = Double(point.x - x)
            let dy = Double(point.y - y)
            let distance = dx * dx + dy * dy
            if distance < bestDistance {
                bestDistance = distance
                best = CGPoint(x: x, y: y)
            }
        }
        return best
    }
}
