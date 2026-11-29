import Foundation

/// Everything a button can do. Add a case here, give it a title, and it
/// shows up in settings.
enum ActionKind: String, CaseIterable, Codable, Identifiable {
    case none
    case leftClick
    case rightClick
    case middleClick
    case toggleMode
    case playPause
    case nextTrack
    case previousTrack
    case volumeUp
    case volumeDown
    case mute
    case spotlight
    case missionControl
    case arrowUp
    case arrowDown
    case arrowLeft
    case arrowRight
    case returnKey
    case escape
    case space
    case customShortcut

    var id: String { rawValue }

    var title: String {
        switch self {
        case .none: return "Do nothing"
        case .leftClick: return "Left click"
        case .rightClick: return "Right click"
        case .middleClick: return "Middle click"
        case .toggleMode: return "Switch mouse / media mode"
        case .playPause: return "Play / Pause"
        case .nextTrack: return "Next track"
        case .previousTrack: return "Previous track"
        case .volumeUp: return "Volume up"
        case .volumeDown: return "Volume down"
        case .mute: return "Mute"
        case .spotlight: return "Spotlight"
        case .missionControl: return "Mission Control"
        case .arrowUp: return "Arrow up"
        case .arrowDown: return "Arrow down"
        case .arrowLeft: return "Arrow left"
        case .arrowRight: return "Arrow right"
        case .returnKey: return "Return"
        case .escape: return "Escape"
        case .space: return "Space"
        case .customShortcut: return "Custom shortcut"
        }
    }

    /// Holding the button keeps firing these.
    var repeatsWhileHeld: Bool {
        switch self {
        case .volumeUp, .volumeDown, .arrowUp, .arrowDown, .arrowLeft, .arrowRight,
             .nextTrack, .previousTrack:
            return true
        default:
            return false
        }
    }

    var isMouseButton: Bool {
        self == .leftClick || self == .rightClick || self == .middleClick
    }
}

/// A recorded key combination. Modifier bits: command 1, option 2,
/// control 4, shift 8.
struct KeyShortcut: Codable, Equatable, Hashable {
    static let command: Int = 1
    static let option: Int = 2
    static let control: Int = 4
    static let shift: Int = 8

    var keyCode: Int
    var modifiers: Int
    var label: String
}

struct ButtonBinding: Codable, Equatable, Hashable {
    var kind: ActionKind
    var shortcut: KeyShortcut?

    init(_ kind: ActionKind, shortcut: KeyShortcut? = nil) {
        self.kind = kind
        self.shortcut = shortcut
    }
}

/// One binding per button, per mode.
struct ButtonMap: Codable, Equatable {
    private var storage: [String: ButtonBinding]

    init() {
        storage = [:]
        for mode in RemoteMode.allCases {
            for button in RemoteButton.allCases {
                storage[ButtonMap.key(button, mode)] = ButtonMap.defaultBinding(for: button, in: mode)
            }
        }
    }

    private static func key(_ button: RemoteButton, _ mode: RemoteMode) -> String {
        mode.rawValue + "." + button.rawValue
    }

    func binding(for button: RemoteButton, in mode: RemoteMode) -> ButtonBinding {
        storage[ButtonMap.key(button, mode)] ?? ButtonMap.defaultBinding(for: button, in: mode)
    }

    mutating func set(_ binding: ButtonBinding, for button: RemoteButton, in mode: RemoteMode) {
        storage[ButtonMap.key(button, mode)] = binding
    }

    mutating func reset(mode: RemoteMode) {
        for button in RemoteButton.allCases {
            storage[ButtonMap.key(button, mode)] = ButtonMap.defaultBinding(for: button, in: mode)
        }
    }

    static func defaultBinding(for button: RemoteButton, in mode: RemoteMode) -> ButtonBinding {
        switch mode {
        case .mouse:
            switch button {
            case .select, .up, .down, .left, .right: return ButtonBinding(.leftClick)
            case .back: return ButtonBinding(.rightClick)
            case .tv: return ButtonBinding(.toggleMode)
            case .playPause: return ButtonBinding(.playPause)
            case .mute: return ButtonBinding(.mute)
            case .volumeUp: return ButtonBinding(.volumeUp)
            case .volumeDown: return ButtonBinding(.volumeDown)
            case .siri: return ButtonBinding(.spotlight)
            case .power: return ButtonBinding(.none)
            }
        case .media:
            switch button {
            case .select: return ButtonBinding(.playPause)
            case .up: return ButtonBinding(.arrowUp)
            case .down: return ButtonBinding(.arrowDown)
            case .left: return ButtonBinding(.previousTrack)
            case .right: return ButtonBinding(.nextTrack)
            case .back: return ButtonBinding(.escape)
            case .tv: return ButtonBinding(.toggleMode)
            case .playPause: return ButtonBinding(.playPause)
            case .mute: return ButtonBinding(.mute)
            case .volumeUp: return ButtonBinding(.volumeUp)
            case .volumeDown: return ButtonBinding(.volumeDown)
            case .siri: return ButtonBinding(.spotlight)
            case .power: return ButtonBinding(.none)
            }
        }
    }

    /// Decides whether pressing a button should fire its binding.
    /// When macOS still sees the buttons (shared access), firing an action
    /// that macOS performs on its own would do it twice.
    static func shouldFire(_ binding: ButtonBinding, for button: RemoteButton, exclusive: Bool) -> Bool {
        if binding.kind == .none { return false }
        if !exclusive, let native = button.nativeAction, native == binding.kind { return false }
        return true
    }
}
