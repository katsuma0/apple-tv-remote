import AppKit
import SwiftUI

@main
struct RemotePointerApp: App {
    @StateObject private var controller = RemoteController()

    var body: some Scene {
        MenuBarExtra {
            MenuContent(controller: controller)
        } label: {
            Image(systemName: controller.menuBarSymbol)
        }
        .menuBarExtraStyle(.menu)
    }
}

/// The settings window. Managed by hand so it opens only when asked and
/// comes to the front even though the app has no Dock icon.
enum SettingsWindow {
    private static var window: NSWindow?

    static func show(controller: RemoteController) {
        if window == nil {
            let hosting = NSHostingController(rootView: SettingsView(controller: controller))
            let created = NSWindow(contentViewController: hosting)
            created.title = "Remote Pointer"
            created.styleMask = [.titled, .closable, .miniaturizable]
            created.isReleasedWhenClosed = false
            created.center()
            window = created
        }
        NSApp.activate(ignoringOtherApps: true)
        window?.makeKeyAndOrderFront(nil)
    }
}
