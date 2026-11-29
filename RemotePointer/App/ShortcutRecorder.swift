import AppKit
import SwiftUI

/// A small button that records the next key combination you press.
struct ShortcutRecorder: View {
    let shortcut: KeyShortcut?
    let onRecord: (KeyShortcut) -> Void

    @State private var recording = false
    @State private var monitor: Any?

    var body: some View {
        Button(recording ? "Press keys..." : (shortcut?.label ?? "Record")) {
            if recording {
                stop()
            } else {
                begin()
            }
        }
        .onDisappear { stop() }
    }

    private func begin() {
        recording = true
        monitor = NSEvent.addLocalMonitorForEvents(matching: .keyDown) { event in
            // Escape on its own cancels.
            let flags = event.modifierFlags.intersection([.command, .option, .control, .shift])
            if event.keyCode == 53 && flags.isEmpty {
                stop()
                return nil
            }
            onRecord(ShortcutRecorder.shortcut(from: event))
            stop()
            return nil
        }
    }

    private func stop() {
        recording = false
        if let monitor {
            NSEvent.removeMonitor(monitor)
        }
        monitor = nil
    }

    static func shortcut(from event: NSEvent) -> KeyShortcut {
        let flags = event.modifierFlags
        var modifiers = 0
        var parts: [String] = []
        if flags.contains(.control) {
            modifiers |= KeyShortcut.control
            parts.append("Ctrl")
        }
        if flags.contains(.option) {
            modifiers |= KeyShortcut.option
            parts.append("Opt")
        }
        if flags.contains(.shift) {
            modifiers |= KeyShortcut.shift
            parts.append("Shift")
        }
        if flags.contains(.command) {
            modifiers |= KeyShortcut.command
            parts.append("Cmd")
        }
        parts.append(keyName(for: event))
        return KeyShortcut(keyCode: Int(event.keyCode), modifiers: modifiers,
                           label: parts.joined(separator: " "))
    }

    private static func keyName(for event: NSEvent) -> String {
        switch event.keyCode {
        case 36: return "Return"
        case 48: return "Tab"
        case 49: return "Space"
        case 51: return "Delete"
        case 53: return "Esc"
        case 123: return "Left"
        case 124: return "Right"
        case 125: return "Down"
        case 126: return "Up"
        default:
            let characters = event.charactersIgnoringModifiers ?? ""
            return characters.isEmpty ? "Key \(event.keyCode)" : characters.uppercased()
        }
    }
}
