import Foundation

/// One finger position from the clickpad. x and y are normalized 0...1 with
/// y growing downward. Time is in seconds from any steady clock.
struct TouchFrame: Equatable {
    var x: Double
    var y: Double
    var size: Double
    var time: Double
}

enum PointerOutput: Equatable {
    /// Cursor movement in pixels. Positive dy moves down the screen.
    case move(dx: Double, dy: Double)
    /// Vertical scroll in pixels. Positive scrolls the content down
    /// (the same direction as rolling a wheel toward you).
    case scroll(Double)
}

/// Converts absolute finger positions into relative cursor movement and
/// ring scrolling. No system calls in here, so every decision is testable.
struct PointerEngine {
    /// Physical width of the clickpad sensor.
    static let surfaceMM = 27.75
    /// Samples thrown away after touch-down. The first reports wobble while
    /// the fingertip flattens out.
    static let settleSamples = 3
    /// Travel, in mm, before a touch counts as a move rather than a rest.
    static let slopMM = 0.35
    /// A touch that starts at least this far from the center may be a scroll.
    static let ringStartRadius = 0.30
    /// Angles this close to the center are too noisy to trust.
    static let ringMinimumRadius = 0.12
    /// Scroll distance, in pixels, for one full turn around the ring.
    static let pixelsPerTurn = 700.0
    /// A sudden drop in contact size means the finger is lifting. Positions
    /// reported during a lift skid, so they're ignored.
    static let liftSizeRatio = 0.75

    enum Phase: Equatable {
        case idle
        case settling
        case pointer
        case ring
    }

    var settings: PointerSettings {
        didSet { configureFilters() }
    }

    private(set) var phase: Phase = .idle
    private var filterX = OneEuroFilter(minCutoff: 4, beta: 0.3)
    private var filterY = OneEuroFilter(minCutoff: 4, beta: 0.3)
    private var sampleCount = 0
    private var originX = 0.0
    private var originY = 0.0
    private var lastX = 0.0
    private var lastY = 0.0
    private var lastTime = 0.0
    private var lastSize = 0.0
    private var lastAngle: Double?
    private var frozenUntil = -Double.infinity
    private var ringCandidate = false

    init(settings: PointerSettings = PointerSettings()) {
        self.settings = settings
        configureFilters()
    }

    static func minCutoff(forSmoothing smoothing: Double) -> Double {
        let clamped = min(max(smoothing, 0), 1)
        return 40.0 * pow(0.01, clamped)
    }

    private mutating func configureFilters() {
        let cutoff = PointerEngine.minCutoff(forSmoothing: settings.smoothing)
        filterX.minCutoff = cutoff
        filterY.minCutoff = cutoff
    }

    /// Call when the finger leaves the pad.
    mutating func lift() {
        phase = .idle
        lastAngle = nil
        sampleCount = 0
    }

    /// Holds the cursor still until the given time. Pressing the clickpad
    /// rolls the fingertip, and that shouldn't drag the cursor off target.
    mutating func freeze(until time: Double) {
        frozenUntil = max(frozenUntil, time)
    }

    mutating func touch(_ frame: TouchFrame) -> PointerOutput? {
        let mmX = frame.x * PointerEngine.surfaceMM
        let mmY = frame.y * PointerEngine.surfaceMM

        if phase == .idle {
            filterX.reset()
            filterY.reset()
            _ = filterX.filter(mmX, dt: 0)
            _ = filterY.filter(mmY, dt: 0)
            originX = frame.x
            originY = frame.y
            lastX = mmX
            lastY = mmY
            lastTime = frame.time
            lastSize = frame.size
            lastAngle = nil
            sampleCount = 1
            ringCandidate = settings.ringScrollEnabled
                && RingMath.radius(x: frame.x, y: frame.y) >= PointerEngine.ringStartRadius
            phase = .settling
            return nil
        }

        let dt = min(max(frame.time - lastTime, 1.0 / 240.0), 1.0 / 15.0)
        let filteredX = filterX.filter(mmX, dt: dt)
        let filteredY = filterY.filter(mmY, dt: dt)
        let lifting = frame.size < lastSize * PointerEngine.liftSizeRatio
        let deltaX = filteredX - lastX
        let deltaY = filteredY - lastY
        lastX = filteredX
        lastY = filteredY
        lastTime = frame.time
        lastSize = frame.size
        sampleCount += 1

        switch phase {
        case .idle:
            return nil

        case .settling:
            guard sampleCount > PointerEngine.settleSamples else { return nil }
            let travelX = filteredX - originX * PointerEngine.surfaceMM
            let travelY = filteredY - originY * PointerEngine.surfaceMM
            let travel = (travelX * travelX + travelY * travelY).squareRoot()
            guard travel >= PointerEngine.slopMM else { return nil }
            let currentX = filteredX / PointerEngine.surfaceMM
            let currentY = filteredY / PointerEngine.surfaceMM
            if ringCandidate, RingMath.isTangential(fromX: originX, fromY: originY,
                                                    toX: currentX, toY: currentY) {
                phase = .ring
                lastAngle = RingMath.angle(x: currentX, y: currentY)
            } else {
                phase = .pointer
            }
            return nil

        case .pointer:
            if lifting || frame.time < frozenUntil { return nil }
            let distance = (deltaX * deltaX + deltaY * deltaY).squareRoot()
            guard distance > 0 else { return nil }
            let gain = Acceleration.gain(fingerSpeed: distance / dt,
                                         speed: settings.speed,
                                         acceleration: settings.acceleration)
            let vertical = settings.flipVertical ? -deltaY : deltaY
            return .move(dx: deltaX * gain, dy: vertical * gain)

        case .ring:
            let currentX = filteredX / PointerEngine.surfaceMM
            let currentY = filteredY / PointerEngine.surfaceMM
            guard RingMath.radius(x: currentX, y: currentY) >= PointerEngine.ringMinimumRadius else {
                lastAngle = nil
                return nil
            }
            let angle = RingMath.angle(x: currentX, y: currentY)
            defer { lastAngle = angle }
            guard let previous = lastAngle, !lifting else { return nil }
            let turn = RingMath.wrappedDelta(from: previous, to: angle) / (2 * Double.pi)
            guard turn != 0 else { return nil }
            // Clockwise scrolls down the page, like turning a jog wheel.
            var pixels = -turn * PointerEngine.pixelsPerTurn * settings.scrollSpeed
            if settings.invertScroll { pixels = -pixels }
            return .scroll(pixels)
        }
    }
}
