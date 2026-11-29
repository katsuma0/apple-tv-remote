import Foundation

/// Every physical button on the remote that shows up as a HID usage.
enum RemoteButton: String, CaseIterable, Codable, Identifiable {
    case select
    case up
    case down
    case left
    case right
    case back
    case tv
    case playPause
    case mute
    case volumeUp
    case volumeDown
    case siri
    case power

    var id: String { rawValue }

    var title: String {
        switch self {
        case .select: return "Clickpad center"
        case .up: return "Clickpad up"
        case .down: return "Clickpad down"
        case .left: return "Clickpad left"
        case .right: return "Clickpad right"
        case .back: return "Back"
        case .tv: return "TV / Home"
        case .playPause: return "Play / Pause"
        case .mute: return "Mute"
        case .volumeUp: return "Volume up"
        case .volumeDown: return "Volume down"
        case .siri: return "Siri"
        case .power: return "Power"
        }
    }

    /// SF Symbol shown next to the button in settings.
    var symbol: String {
        switch self {
        case .select: return "circle.circle"
        case .up: return "chevron.up.circle"
        case .down: return "chevron.down.circle"
        case .left: return "chevron.left.circle"
        case .right: return "chevron.right.circle"
        case .back: return "chevron.backward"
        case .tv: return "tv"
        case .playPause: return "playpause"
        case .mute: return "speaker.slash"
        case .volumeUp: return "plus"
        case .volumeDown: return "minus"
        case .siri: return "mic"
        case .power: return "power"
        }
    }

    /// Maps a HID usage to a button. These come straight from the remote's
    /// report descriptor (report 251 on the consumer control interface).
    static func from(usagePage: Int, usage: Int) -> RemoteButton? {
        switch (usagePage, usage) {
        case (0x0C, 0x80): return .select
        case (0x0C, 0x42): return .up
        case (0x0C, 0x43): return .down
        case (0x0C, 0x44): return .left
        case (0x0C, 0x45): return .right
        case (0x01, 0x86): return .back
        case (0x0C, 0x60): return .tv
        case (0x0C, 0xCD): return .playPause
        case (0x0C, 0xE2): return .mute
        case (0x0C, 0xE9): return .volumeUp
        case (0x0C, 0xEA): return .volumeDown
        case (0x0C, 0x04): return .siri
        case (0x0C, 0x30): return .power
        default: return nil
        }
    }

    /// What macOS already does with this button when nobody intercepts it.
    /// Used to avoid doing the same thing twice when the buttons are shared.
    var nativeAction: ActionKind? {
        switch self {
        case .playPause: return .playPause
        case .mute: return .mute
        case .volumeUp: return .volumeUp
        case .volumeDown: return .volumeDown
        default: return nil
        }
    }
}

enum RemoteMode: String, CaseIterable, Codable, Identifiable {
    case mouse
    case media

    var id: String { rawValue }

    var title: String {
        switch self {
        case .mouse: return "Mouse"
        case .media: return "Media"
        }
    }

    var toggled: RemoteMode { self == .mouse ? .media : .mouse }
}
