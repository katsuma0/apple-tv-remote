import Foundation

/// Works out whether a press is a single, double, or triple click. Synthetic
/// mouse events need the count set by hand or double clicks don't register.
struct ClickCounter {
    var interval: Double = 0.5
    var maxDistance: Double = 6.0

    private var lastTime = -Double.infinity
    private var lastX = 0.0
    private var lastY = 0.0
    private var lastButton = -1
    private var count = 0

    init(interval: Double = 0.5, maxDistance: Double = 6.0) {
        self.interval = interval
        self.maxDistance = maxDistance
    }

    mutating func registerDown(button: Int, x: Double, y: Double, time: Double) -> Int {
        let dx = x - lastX
        let dy = y - lastY
        let near = (dx * dx + dy * dy).squareRoot() <= maxDistance
        if button == lastButton, near, time - lastTime <= interval {
            count += 1
        } else {
            count = 1
        }
        lastButton = button
        lastX = x
        lastY = y
        lastTime = time
        return count
    }

    /// Click count to attach to the matching mouse-up and drag events.
    var current: Int { max(count, 1) }
}
