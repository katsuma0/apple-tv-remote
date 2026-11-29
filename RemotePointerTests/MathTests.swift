import XCTest
#if canImport(RemoteCore)
@testable import RemoteCore
#endif

final class RingMathTests: XCTestCase {
    func testRadius() {
        XCTAssertEqual(RingMath.radius(x: 0.5, y: 0.5), 0, accuracy: 1e-9)
        XCTAssertEqual(RingMath.radius(x: 1.0, y: 0.5), 0.5, accuracy: 1e-9)
        XCTAssertEqual(RingMath.radius(x: 0.8, y: 0.9), 0.5, accuracy: 1e-9)
    }

    func testAngleGrowsClockwise() {
        let right = RingMath.angle(x: 1.0, y: 0.5)
        let bottom = RingMath.angle(x: 0.5, y: 1.0)
        XCTAssertEqual(right, 0, accuracy: 1e-9)
        XCTAssertEqual(bottom, Double.pi / 2, accuracy: 1e-9)
    }

    func testWrappedDeltaCrossesTheSeam() {
        let delta = RingMath.wrappedDelta(from: Double.pi - 0.1, to: -Double.pi + 0.1)
        XCTAssertEqual(delta, 0.2, accuracy: 1e-9)
        let back = RingMath.wrappedDelta(from: -Double.pi + 0.1, to: Double.pi - 0.1)
        XCTAssertEqual(back, -0.2, accuracy: 1e-9)
    }

    func testWrappedDeltaStaysInRange() {
        for step in -40...40 {
            let delta = RingMath.wrappedDelta(from: 0, to: Double(step) * 0.37)
            XCTAssertLessThanOrEqual(delta, Double.pi)
            XCTAssertGreaterThan(delta, -Double.pi)
        }
    }

    func testTangentialDetection() {
        // At the top of the pad, moving sideways runs along the ring.
        XCTAssertTrue(RingMath.isTangential(fromX: 0.5, fromY: 0.1, toX: 0.45, toY: 0.1))
        // Moving toward the center does not.
        XCTAssertFalse(RingMath.isTangential(fromX: 0.5, fromY: 0.1, toX: 0.5, toY: 0.2))
        // The exact center has no ring direction at all.
        XCTAssertFalse(RingMath.isTangential(fromX: 0.5, fromY: 0.5, toX: 0.6, toY: 0.5))
    }
}

final class AccelerationTests: XCTestCase {
    func testGainNeverDropsAsSpeedRises() {
        var previous = 0.0
        for speed in stride(from: 0.0, through: 400.0, by: 5.0) {
            let gain = Acceleration.gain(fingerSpeed: speed, speed: 1, acceleration: 0.5)
            XCTAssertGreaterThanOrEqual(gain, previous)
            previous = gain
        }
    }

    func testZeroAccelerationIsFlat() {
        let slow = Acceleration.gain(fingerSpeed: 2, speed: 1, acceleration: 0)
        let fast = Acceleration.gain(fingerSpeed: 300, speed: 1, acceleration: 0)
        XCTAssertEqual(slow, fast, accuracy: 1e-9)
        XCTAssertEqual(slow, Acceleration.basePixelsPerMM, accuracy: 1e-9)
    }

    func testGainIsCapped() {
        let huge = Acceleration.gain(fingerSpeed: 100_000, speed: 1, acceleration: 1)
        XCTAssertEqual(huge, Acceleration.basePixelsPerMM * (1 + Acceleration.maxBoost), accuracy: 1e-9)
    }

    func testSpeedScalesLinearly() {
        let one = Acceleration.gain(fingerSpeed: 30, speed: 1, acceleration: 0.5)
        let two = Acceleration.gain(fingerSpeed: 30, speed: 2, acceleration: 0.5)
        XCTAssertEqual(two, one * 2, accuracy: 1e-9)
    }
}

final class OneEuroFilterTests: XCTestCase {
    func testFirstValuePassesThrough() {
        var filter = OneEuroFilter(minCutoff: 1, beta: 0)
        XCTAssertEqual(filter.filter(5, dt: 0.015), 5)
    }

    func testConvergesOnAConstant() {
        var filter = OneEuroFilter(minCutoff: 1, beta: 0)
        _ = filter.filter(0, dt: 0.015)
        var value = 0.0
        for _ in 0..<600 { value = filter.filter(10, dt: 0.015) }
        XCTAssertEqual(value, 10, accuracy: 0.01)
    }

    func testLowerCutoffSmoothsMore() {
        var loose = OneEuroFilter(minCutoff: 20, beta: 0)
        var tight = OneEuroFilter(minCutoff: 0.5, beta: 0)
        _ = loose.filter(0, dt: 0.015)
        _ = tight.filter(0, dt: 0.015)
        XCTAssertGreaterThan(loose.filter(1, dt: 0.015), tight.filter(1, dt: 0.015))
    }

    func testResetForgetsHistory() {
        var filter = OneEuroFilter(minCutoff: 1, beta: 0)
        _ = filter.filter(0, dt: 0.015)
        filter.reset()
        XCTAssertEqual(filter.filter(42, dt: 0.015), 42)
    }

    func testSmoothingSettingMapsToCutoff() {
        XCTAssertEqual(PointerEngine.minCutoff(forSmoothing: 0), 40, accuracy: 1e-9)
        XCTAssertEqual(PointerEngine.minCutoff(forSmoothing: 1), 0.4, accuracy: 1e-9)
        XCTAssertGreaterThan(PointerEngine.minCutoff(forSmoothing: 0.2),
                             PointerEngine.minCutoff(forSmoothing: 0.8))
    }
}

final class MotionInterpolatorTests: XCTestCase {
    func testDistanceIsConserved() {
        var interpolator = MotionInterpolator()
        interpolator.add(dx: 37.5, dy: -12.25)
        var totalX = 0.0
        var totalY = 0.0
        var ticks = 0
        while !interpolator.isEmpty && ticks < 1000 {
            let step = interpolator.tick()
            totalX += step.dx
            totalY += step.dy
            ticks += 1
        }
        XCTAssertEqual(totalX, 37.5, accuracy: 1e-9)
        XCTAssertEqual(totalY, -12.25, accuracy: 1e-9)
        XCTAssertLessThan(ticks, 20)
    }

    func testStepsShrinkOverTime() {
        var interpolator = MotionInterpolator()
        interpolator.add(dx: 100, dy: 0)
        let first = interpolator.tick().dx
        let second = interpolator.tick().dx
        XCTAssertGreaterThan(first, second)
        XCTAssertGreaterThan(second, 0)
    }

    func testClearDropsPendingMotion() {
        var interpolator = MotionInterpolator()
        interpolator.add(dx: 10, dy: 10)
        interpolator.clear()
        XCTAssertTrue(interpolator.isEmpty)
    }
}

final class ClickCounterTests: XCTestCase {
    func testDoubleAndTripleClick() {
        var counter = ClickCounter(interval: 0.5, maxDistance: 6)
        XCTAssertEqual(counter.registerDown(button: 0, x: 10, y: 10, time: 0), 1)
        XCTAssertEqual(counter.registerDown(button: 0, x: 11, y: 10, time: 0.2), 2)
        XCTAssertEqual(counter.registerDown(button: 0, x: 11, y: 11, time: 0.4), 3)
        XCTAssertEqual(counter.current, 3)
    }

    func testSlowSecondClickStartsOver() {
        var counter = ClickCounter(interval: 0.5, maxDistance: 6)
        _ = counter.registerDown(button: 0, x: 10, y: 10, time: 0)
        XCTAssertEqual(counter.registerDown(button: 0, x: 10, y: 10, time: 0.9), 1)
    }

    func testDistantSecondClickStartsOver() {
        var counter = ClickCounter(interval: 0.5, maxDistance: 6)
        _ = counter.registerDown(button: 0, x: 10, y: 10, time: 0)
        XCTAssertEqual(counter.registerDown(button: 0, x: 60, y: 10, time: 0.1), 1)
    }

    func testDifferentButtonStartsOver() {
        var counter = ClickCounter(interval: 0.5, maxDistance: 6)
        _ = counter.registerDown(button: 0, x: 10, y: 10, time: 0)
        XCTAssertEqual(counter.registerDown(button: 1, x: 10, y: 10, time: 0.1), 1)
    }
}

final class ScreenClampTests: XCTestCase {
    let main = CGRect(x: 0, y: 0, width: 1000, height: 800)
    let side = CGRect(x: 1000, y: 200, width: 500, height: 400)

    func testPointInsideIsUntouched() {
        let point = CGPoint(x: 300, y: 300)
        XCTAssertEqual(ScreenClamp.clamp(point, to: [main, side]), point)
    }

    func testPointOffTheEdgeIsPulledBack() {
        let clamped = ScreenClamp.clamp(CGPoint(x: -50, y: 900), to: [main])
        XCTAssertEqual(clamped, CGPoint(x: 0, y: 799))
    }

    func testCursorCanCrossToSecondDisplay() {
        let point = CGPoint(x: 1200, y: 300)
        XCTAssertEqual(ScreenClamp.clamp(point, to: [main, side]), point)
    }

    func testGapBesideSecondDisplaySnapsToNearest() {
        // Right of the main display but above the side display.
        let clamped = ScreenClamp.clamp(CGPoint(x: 1010, y: 100), to: [main, side])
        XCTAssertEqual(clamped, CGPoint(x: 999, y: 100))
    }

    func testNoDisplaysLeavesPointAlone() {
        let point = CGPoint(x: 5, y: 5)
        XCTAssertEqual(ScreenClamp.clamp(point, to: []), point)
    }
}
