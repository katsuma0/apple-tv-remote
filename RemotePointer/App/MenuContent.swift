import AppKit
import SwiftUI

/// What you see when you click the menu bar icon.
struct MenuContent: View {
    @ObservedObject var controller: RemoteController

    var body: some View {
        Text(controller.statusLine)
        if controller.isConnected || controller.touchAvailable {
            Text("Mode: \(controller.mode.title)")
        }

        if !controller.accessibilityGranted {
            Divider()
            Text("Can't move the cursor yet")
            Button("Allow Accessibility...") {
                Permissions.promptForAccessibility()
                Permissions.openAccessibilitySettings()
            }
        }
        if !controller.inputMonitoringGranted {
            Divider()
            Text("Can't read the buttons yet")
            Button("Allow Input Monitoring...") {
                Permissions.requestInputMonitoring()
                Permissions.openInputMonitoringSettings()
            }
        }

        Divider()

        Button(controller.mode == .mouse ? "Switch to Media Mode" : "Switch to Mouse Mode") {
            controller.mode = controller.mode.toggled
        }
        Button("Settings...") {
            SettingsWindow.show(controller: controller)
        }
        .keyboardShortcut(",")
        Toggle("Launch at Login", isOn: $controller.launchAtLogin)

        Divider()

        Button("Quit Remote Pointer") {
            NSApp.terminate(nil)
        }
        .keyboardShortcut("q")
    }
}
