import Foundation

/// Turns finger speed into a pixels per millimeter gain.
enum Acceleration {
    /// Gain at a crawl, before speed and acceleration settings apply.
    static let basePixelsPerMM = 9.0
    /// Finger speed, in mm per second, where acceleration is in full swing.
    static let referenceSpeed = 40.0
    static let maxBoost = 12.0

    static func gain(fingerSpeed: Double, speed: Double, acceleration: Double) -> Double {
        let clampedAcceleration = min(max(acceleration, 0), 1)
        let ratio = max(fingerSpeed, 0) / referenceSpeed
        let boost = min(4.0 * pow(ratio, 1.2), maxBoost) * clampedAcceleration
        return basePixelsPerMM * max(speed, 0) * (1.0 + boost)
    }
}
