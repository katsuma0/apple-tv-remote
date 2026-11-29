import XCTest
#if canImport(RemoteCore)
@testable import RemoteCore
#endif

final class PointerEngineTests: XCTestCase {
    func testFirstSamplesProduceNoMovement() {
        var engine = PointerEngine()
        XCTAssertNil(engine.touch(TouchFrame(x: 0.2, y: 0.5, size: 1, time: 0)))
        XCTAssertNil(engine.touch(TouchFrame(x: 0.9, y: 0.5, size: 1, time: 0.015)))
        XCTAssertEqual(engine.phase, .settling)
    }

    func testRestingFingerStaysStill() {
        // Taken from a real capture: a finger resting near the center
        // drifts by a fraction of a millimeter.
        var engine = PointerEngine()
        var path: [(Double, Double)] = []
        for index in 0..<40 {
            let wobbleX: Double = 0.0003 * sin(Double(index))
            let wobbleY: Double = 0.0003 * cos(Double(index))
            path.append((0.5405 + wobbleX, 0.4650 + wobbleY))
        }
        let result = feed(&engine, path: path)
        XCTAssertEqual(result.moves, 0)
    }

    func testSwipeRightMovesCursorRight() {
        var engine = PointerEngine()
        let result = feed(&engine, path: line(from: (0.45, 0.5), to: (0.75, 0.5), steps: 20))
        XCTAssertGreaterThan(result.moveX, 20)
        XCTAssertEqual(result.moveY, 0, accuracy: 0.001)
    }

    func testSwipeDownMovesCursorDown() {
        var engine = PointerEngine()
        let result = feed(&engine, path: line(from: (0.5, 0.4), to: (0.5, 0.7), steps: 20))
        XCTAssertGreaterThan(result.moveY, 20)
        XCTAssertEqual(result.moveX, 0, accuracy: 0.001)
    }

    func testFlipVerticalReversesY() {
        var settings = PointerSettings()
        settings.flipVertical = true
        var engine = PointerEngine(settings: settings)
        let result = feed(&engine, path: line(from: (0.5, 0.4), to: (0.5, 0.7), steps: 20))
        XCTAssertLessThan(result.moveY, -20)
    }

    func testNoJumpWhenTouchStartsFarFromLastTouch() {
        var engine = PointerEngine()
        _ = feed(&engine, path: line(from: (0.4, 0.5), to: (0.6, 0.5), steps: 15))
        engine.lift()
        // A new touch on the far side of the pad must not teleport the cursor.
        let result = feed(&engine, path: Array(repeating: (0.45, 0.55), count: 10), startTime: 2)
        XCTAssertEqual(result.moves, 0)
    }

    func testFasterSwipeTravelsFurtherWithAcceleration() {
        var slow = PointerEngine()
        var fast = PointerEngine()
        let slowResult = feed(&slow, path: line(from: (0.4, 0.5), to: (0.7, 0.5), steps: 80))
        let fastResult = feed(&fast, path: line(from: (0.4, 0.5), to: (0.7, 0.5), steps: 10))
        XCTAssertGreaterThan(fastResult.moveX, slowResult.moveX * 1.3)
    }

    func testSpeedSettingScalesMovement() {
        var settings = PointerSettings()
        settings.acceleration = 0
        var normal = PointerEngine(settings: settings)
        settings.speed = 2
        var doubled = PointerEngine(settings: settings)
        let path = line(from: (0.4, 0.5), to: (0.7, 0.5), steps: 30)
        let a = feed(&normal, path: path)
        let b = feed(&doubled, path: path)
        XCTAssertEqual(b.moveX, a.moveX * 2, accuracy: 0.01)
    }

    func testSmoothingKeepsMostOfTheDistance() {
        var settings = PointerSettings()
        settings.acceleration = 0
        settings.smoothing = 0
        var raw = PointerEngine(settings: settings)
        settings.smoothing = 1
        var smooth = PointerEngine(settings: settings)
        var path = line(from: (0.4, 0.5), to: (0.7, 0.5), steps: 30)
        path += Array(repeating: (0.7, 0.5), count: 60)
        let a = feed(&raw, path: path)
        let b = feed(&smooth, path: path)
        XCTAssertGreaterThan(b.moveX, a.moveX * 0.7)
        XCTAssertLessThanOrEqual(b.moveX, a.moveX * 1.05)
    }

    func testSmoothingReducesJitter() {
        var settings = PointerSettings()
        settings.acceleration = 0
        settings.smoothing = 0
        var raw = PointerEngine(settings: settings)
        settings.smoothing = 0.8
        var smooth = PointerEngine(settings: settings)
        // Slow drag with alternating one-sample noise on y.
        var path: [(Double, Double)] = []
        for index in 0..<120 {
            let noise: Double = index % 2 == 0 ? 0.004 : -0.004
            path.append((0.3 + 0.003 * Double(index), 0.5 + noise))
        }
        func roughness(_ engine: inout PointerEngine) -> Double {
            var total = 0.0
            for (index, point) in path.enumerated() {
                let frame = TouchFrame(x: point.0, y: point.1, size: 1, time: Double(index) / 66)
                if case .move(_, let dy)? = engine.touch(frame) { total += abs(dy) }
            }
            return total
        }
        XCTAssertLessThan(roughness(&smooth), roughness(&raw) * 0.5)
    }

    func testLiftSkidIsIgnored() {
        var engine = PointerEngine()
        _ = feed(&engine, path: line(from: (0.4, 0.5), to: (0.6, 0.5), steps: 15))
        // Contact size collapses while the reported position skids.
        let output = engine.touch(TouchFrame(x: 0.66, y: 0.56, size: 0.2, time: 1.0))
        XCTAssertNil(output)
    }

    func testFreezeHoldsCursorStill() {
        var engine = PointerEngine()
        _ = feed(&engine, path: line(from: (0.4, 0.5), to: (0.5, 0.5), steps: 10))
        engine.freeze(until: 10)
        let frozen = feed(&engine, path: line(from: (0.5, 0.5), to: (0.6, 0.5), steps: 10), startTime: 1)
        XCTAssertEqual(frozen.moves, 0)
        let thawed = feed(&engine, path: line(from: (0.6, 0.5), to: (0.7, 0.5), steps: 10), startTime: 11)
        XCTAssertGreaterThan(thawed.moveX, 0)
    }

    func testClockwiseRingScrollsDown() {
        var engine = PointerEngine()
        let result = feed(&engine, path: arc(radius: 0.38, startAngle: -Double.pi / 2, turns: 1, steps: 120))
        XCTAssertEqual(engine.phase, .ring)
        XCTAssertEqual(result.moves, 0)
        XCTAssertLessThan(result.scroll, -PointerEngine.pixelsPerTurn * 0.8)
        XCTAssertGreaterThan(result.scroll, -PointerEngine.pixelsPerTurn * 1.05)
    }

    func testCounterClockwiseRingScrollsUp() {
        var engine = PointerEngine()
        let result = feed(&engine, path: arc(radius: 0.38, startAngle: 0, turns: -1, steps: 120))
        XCTAssertGreaterThan(result.scroll, PointerEngine.pixelsPerTurn * 0.8)
    }

    func testInvertScrollFlipsDirection() {
        var settings = PointerSettings()
        settings.invertScroll = true
        var engine = PointerEngine(settings: settings)
        let result = feed(&engine, path: arc(radius: 0.38, startAngle: 0, turns: 0.5, steps: 60))
        XCTAssertGreaterThan(result.scroll, 0)
    }

    func testTwoTurnsScrollTwiceAsFar() {
        var one = PointerEngine()
        var two = PointerEngine()
        let a = feed(&one, path: arc(radius: 0.38, startAngle: 0, turns: 1, steps: 120))
        let b = feed(&two, path: arc(radius: 0.38, startAngle: 0, turns: 2, steps: 240))
        XCTAssertEqual(b.scroll / a.scroll, 2, accuracy: 0.15)
    }

    func testEdgeSwipeInwardIsCursorMoveNotScroll() {
        // Real capture: a left to right swipe that starts at the left edge.
        var engine = PointerEngine()
        let result = feed(&engine, path: line(from: (0.09, 0.37), to: (0.85, 0.45), steps: 16))
        XCTAssertEqual(engine.phase, .pointer)
        XCTAssertEqual(result.scrolls, 0)
        XCTAssertGreaterThan(result.moveX, 50)
    }

    func testRingScrollCanBeDisabled() {
        var settings = PointerSettings()
        settings.ringScrollEnabled = false
        var engine = PointerEngine(settings: settings)
        let result = feed(&engine, path: arc(radius: 0.38, startAngle: 0, turns: 0.5, steps: 60))
        XCTAssertEqual(result.scrolls, 0)
        XCTAssertGreaterThan(result.moves, 0)
    }

    func testCenterCircleIsNotScroll() {
        var engine = PointerEngine()
        let result = feed(&engine, path: arc(radius: 0.15, startAngle: 0, turns: 1, steps: 120))
        XCTAssertEqual(result.scrolls, 0)
    }
}
