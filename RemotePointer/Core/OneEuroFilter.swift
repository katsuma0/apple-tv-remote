import Foundation

/// One Euro filter (Casiez, Roussel, Vogel). It smooths hard when the finger
/// is slow, where jitter is visible, and backs off when the finger is fast,
/// where lag is visible. That trade is exactly what a cursor needs.
struct OneEuroFilter {
    var minCutoff: Double
    var beta: Double
    var derivativeCutoff: Double = 1.0

    private var previousValue: Double?
    private var previousDerivative: Double = 0

    init(minCutoff: Double, beta: Double) {
        self.minCutoff = minCutoff
        self.beta = beta
    }

    static func alpha(cutoff: Double, dt: Double) -> Double {
        let tau = 1.0 / (2.0 * Double.pi * cutoff)
        return 1.0 / (1.0 + tau / dt)
    }

    mutating func reset() {
        previousValue = nil
        previousDerivative = 0
    }

    mutating func filter(_ value: Double, dt: Double) -> Double {
        guard let previous = previousValue, dt > 0 else {
            previousValue = value
            previousDerivative = 0
            return value
        }
        let rawDerivative = (value - previous) / dt
        let derivativeAlpha = OneEuroFilter.alpha(cutoff: derivativeCutoff, dt: dt)
        let derivative = previousDerivative + derivativeAlpha * (rawDerivative - previousDerivative)
        let cutoff = minCutoff + beta * abs(derivative)
        let valueAlpha = OneEuroFilter.alpha(cutoff: cutoff, dt: dt)
        let filtered = previous + valueAlpha * (value - previous)
        previousValue = filtered
        previousDerivative = derivative
        return filtered
    }
}
