import Foundation

/// The knobs you can turn in settings. All plain numbers so they can be
/// saved, tested, and reasoned about.
struct PointerSettings: Codable, Equatable {
    /// Overall cursor speed multiplier. 1 is the default feel.
    var speed: Double = 1.0
    /// 0 turns acceleration off (cursor distance tracks finger distance).
    /// 1 makes fast swipes travel much further than slow ones.
    var acceleration: Double = 0.5
    /// 0 is raw input. 1 is heavily smoothed.
    var smoothing: Double = 0.5
    /// Multiplier for ring scrolling.
    var scrollSpeed: Double = 1.0
    var ringScrollEnabled: Bool = true
    var invertScroll: Bool = false
    /// Flip this if moving your finger down sends the cursor up.
    var flipVertical: Bool = false

    static let speedRange: ClosedRange<Double> = 0.2...3.0
    static let scrollSpeedRange: ClosedRange<Double> = 0.2...3.0
}
