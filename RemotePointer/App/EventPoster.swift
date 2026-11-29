import AppKit
import CoreGraphics

/// Turns decisions into system events: cursor moves, clicks, drags,
/// scrolling, key presses, and media keys.
final class EventPoster {
    enum MouseButton: Int {
        case left = 0
        case right = 1
        case middle = 2
    }

    // Media key codes from IOKit's ev_keymap.h.
    enum MediaKey: Int {
        case volumeUp = 0
        case volumeDown = 1
        case mute = 7
        case playPause = 16
        case next = 17
        case previous = 18
    }

    private let source = CGEventSource(stateID: .hidSystemState)
    private var clicks = ClickCounter(interval: NSEvent.doubleClickInterval)
    private var buttonsDown: Set<MouseButton> = []
    private var position: CGPoint?
    private var deltaRemainderX = 0.0
    private var deltaRemainderY = 0.0
    private var scrollRemainder = 0.0
    private var displays: [CGRect] = []
    private var screenObserver: NSObjectProtocol?

    init() {
        source?.localEventsSuppressionInterval = 0
        reloadDisplays()
        screenObserver = NotificationCenter.default.addObserver(
            forName: NSApplication.didChangeScreenParametersNotification, object: nil, queue: .main
        ) { [weak self] _ in
            self?.reloadDisplays()
        }
    }

    deinit {
        if let screenObserver { NotificationCenter.default.removeObserver(screenObserver) }
    }

    private func reloadDisplays() {
        var count: UInt32 = 0
        CGGetActiveDisplayList(0, nil, &count)
        var ids = [CGDirectDisplayID](repeating: 0, count: Int(count))
        CGGetActiveDisplayList(count, &ids, &count)
        displays = ids.prefix(Int(count)).map { CGDisplayBounds($0) }
    }

    private func currentPosition() -> CGPoint {
        let system = CGEvent(source: nil)?.location ?? .zero
        // If something else moved the cursor (the trackpad, say), follow it.
        if let known = position, abs(known.x - system.x) < 1.5, abs(known.y - system.y) < 1.5 {
            return known
        }
        return system
    }

    // MARK: - Mouse

    func moveBy(dx: Double, dy: Double) {
        guard dx != 0 || dy != 0 else { return }
        let start = currentPosition()
        let target = ScreenClamp.clamp(CGPoint(x: start.x + dx, y: start.y + dy), to: displays)
        position = target

        let type: CGEventType
        let button: CGMouseButton
        if buttonsDown.contains(.left) {
            type = .leftMouseDragged
            button = .left
        } else if buttonsDown.contains(.right) {
            type = .rightMouseDragged
            button = .right
        } else if buttonsDown.contains(.middle) {
            type = .otherMouseDragged
            button = .center
        } else {
            type = .mouseMoved
            button = .left
        }

        guard let event = CGEvent(mouseEventSource: source, mouseType: type,
                                  mouseCursorPosition: target, mouseButton: button) else { return }
        deltaRemainderX += dx
        deltaRemainderY += dy
        let wholeX = deltaRemainderX.rounded(.towardZero)
        let wholeY = deltaRemainderY.rounded(.towardZero)
        deltaRemainderX -= wholeX
        deltaRemainderY -= wholeY
        event.setIntegerValueField(.mouseEventDeltaX, value: Int64(wholeX))
        event.setIntegerValueField(.mouseEventDeltaY, value: Int64(wholeY))
        if type != .mouseMoved {
            event.setIntegerValueField(.mouseEventClickState, value: Int64(clicks.current))
        }
        event.post(tap: .cghidEventTap)
    }

    func mouse(_ button: MouseButton, down: Bool) {
        if down {
            guard buttonsDown.insert(button).inserted else { return }
        } else {
            guard buttonsDown.remove(button) != nil else { return }
        }
        let location = currentPosition()
        let type: CGEventType
        let cgButton: CGMouseButton
        switch button {
        case .left:
            type = down ? .leftMouseDown : .leftMouseUp
            cgButton = .left
        case .right:
            type = down ? .rightMouseDown : .rightMouseUp
            cgButton = .right
        case .middle:
            type = down ? .otherMouseDown : .otherMouseUp
            cgButton = .center
        }
        let count: Int
        if down {
            count = clicks.registerDown(button: button.rawValue, x: Double(location.x),
                                        y: Double(location.y),
                                        time: ProcessInfo.processInfo.systemUptime)
        } else {
            count = clicks.current
        }
        guard let event = CGEvent(mouseEventSource: source, mouseType: type,
                                  mouseCursorPosition: location, mouseButton: cgButton) else { return }
        event.setIntegerValueField(.mouseEventClickState, value: Int64(count))
        event.post(tap: .cghidEventTap)
    }

    /// Positive scrolls the content down, like rolling a wheel toward you.
    func scroll(pixels: Double) {
        scrollRemainder += pixels
        let whole = scrollRemainder.rounded(.towardZero)
        guard whole != 0 else { return }
        scrollRemainder -= whole
        guard let event = CGEvent(scrollWheelEvent2Source: source, units: .pixel, wheelCount: 1,
                                  wheel1: Int32(whole), wheel2: 0, wheel3: 0) else { return }
        event.post(tap: .cghidEventTap)
    }

    // MARK: - Keyboard

    func key(_ keyCode: Int, modifiers: Int = 0, down: Bool) {
        guard let event = CGEvent(keyboardEventSource: source, virtualKey: CGKeyCode(keyCode),
                                  keyDown: down) else { return }
        var flags: CGEventFlags = []
        if modifiers & KeyShortcut.command != 0 { flags.insert(.maskCommand) }
        if modifiers & KeyShortcut.option != 0 { flags.insert(.maskAlternate) }
        if modifiers & KeyShortcut.control != 0 { flags.insert(.maskControl) }
        if modifiers & KeyShortcut.shift != 0 { flags.insert(.maskShift) }
        event.flags = flags
        event.post(tap: .cghidEventTap)
    }

    func tapMediaKey(_ key: MediaKey) {
        postMediaKey(key, down: true)
        postMediaKey(key, down: false)
    }

    private func postMediaKey(_ key: MediaKey, down: Bool) {
        let state = down ? 0xA : 0xB
        let data1 = (key.rawValue << 16) | (state << 8)
        let event = NSEvent.otherEvent(
            with: .systemDefined, location: .zero,
            modifierFlags: NSEvent.ModifierFlags(rawValue: UInt(state << 8)),
            timestamp: 0, windowNumber: 0, context: nil, subtype: 8, data1: data1, data2: -1)
        event?.cgEvent?.post(tap: .cghidEventTap)
    }

    /// Lets go of anything still held. Call on disconnect and mode changes
    /// so a drag can't get stuck.
    func releaseAllMouseButtons() {
        for button in buttonsDown {
            mouse(button, down: false)
        }
    }
}
