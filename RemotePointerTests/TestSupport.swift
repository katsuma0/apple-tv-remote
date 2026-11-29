import XCTest
#if canImport(RemoteCore)
@testable import RemoteCore
#endif

/// Feeds a path of finger positions through an engine at the clickpad's
/// real report rate and collects what comes out.
struct EngineRun {
    var moveX = 0.0
    var moveY = 0.0
    var scroll = 0.0
    var moves = 0
    var scrolls = 0
}

func feed(_ engine: inout PointerEngine, path: [(Double, Double)], size: Double = 1.0,
         startTime: Double = 0, rate: Double = 66) -> EngineRun {
    var result = EngineRun()
    for (index, point) in path.enumerated() {
        let frame = TouchFrame(x: point.0, y: point.1, size: size,
                               time: startTime + Double(index) / rate)
        switch engine.touch(frame) {
        case .move(let dx, let dy):
            result.moveX += dx
            result.moveY += dy
            result.moves += 1
        case .scroll(let amount):
            result.scroll += amount
            result.scrolls += 1
        case nil:
            break
        }
    }
    return result
}

func line(from: (Double, Double), to: (Double, Double), steps: Int) -> [(Double, Double)] {
    (0...steps).map { step in
        let t = Double(step) / Double(steps)
        return (from.0 + (to.0 - from.0) * t, from.1 + (to.1 - from.1) * t)
    }
}

/// Points on a circle around the pad center. Positive turns run clockwise
/// as seen on the remote (y grows downward).
func arc(radius: Double, startAngle: Double, turns: Double, steps: Int) -> [(Double, Double)] {
    (0...steps).map { step in
        let angle = startAngle + turns * 2 * Double.pi * Double(step) / Double(steps)
        return (0.5 + radius * cos(angle), 0.5 + radius * sin(angle))
    }
}
