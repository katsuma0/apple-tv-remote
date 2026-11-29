import SwiftUI

struct SettingsView: View {
    @ObservedObject var controller: RemoteController

    var body: some View {
        TabView {
            PointerTab(controller: controller)
                .tabItem { Label("Pointer", systemImage: "cursorarrow") }
            ButtonsTab(controller: controller)
                .tabItem { Label("Buttons", systemImage: "appletvremote.gen4") }
            GeneralTab(controller: controller)
                .tabItem { Label("General", systemImage: "gearshape") }
        }
        .padding(16)
        .frame(width: 480, height: 600)
    }
}

// MARK: - Pointer

private struct PointerTab: View {
    @ObservedObject var controller: RemoteController

    var body: some View {
        Form {
            Section {
                StatusRow(controller: controller)
            }

            Section("Cursor") {
                LabeledSlider(title: "Speed", low: "Slow", high: "Fast",
                              value: $controller.pointer.speed,
                              range: PointerSettings.speedRange)
                LabeledSlider(title: "Acceleration", low: "Off", high: "Strong",
                              value: $controller.pointer.acceleration, range: 0...1)
                LabeledSlider(title: "Smoothing", low: "Raw", high: "Silky",
                              value: $controller.pointer.smoothing, range: 0...1)
                Toggle("Flip up and down", isOn: $controller.pointer.flipVertical)
            }

            Section("Scrolling") {
                Toggle("Circle the outer ring to scroll", isOn: $controller.pointer.ringScrollEnabled)
                LabeledSlider(title: "Scroll speed", low: "Slow", high: "Fast",
                              value: $controller.pointer.scrollSpeed,
                              range: PointerSettings.scrollSpeedRange)
                    .disabled(!controller.pointer.ringScrollEnabled)
                Toggle("Reverse scroll direction", isOn: $controller.pointer.invertScroll)
                    .disabled(!controller.pointer.ringScrollEnabled)
            }

            Section {
                Button("Restore Defaults") { controller.resetPointer() }
            }
        }
        .formStyle(.grouped)
    }
}

private struct LabeledSlider: View {
    let title: String
    let low: String
    let high: String
    @Binding var value: Double
    let range: ClosedRange<Double>

    var body: some View {
        VStack(alignment: .leading, spacing: 2) {
            Text(title)
            Slider(value: $value, in: range) {
                EmptyView()
            } minimumValueLabel: {
                Text(low).font(.caption).foregroundStyle(.secondary)
            } maximumValueLabel: {
                Text(high).font(.caption).foregroundStyle(.secondary)
            }
        }
    }
}

private struct StatusRow: View {
    @ObservedObject var controller: RemoteController

    var body: some View {
        HStack(spacing: 10) {
            Circle()
                .fill(color)
                .frame(width: 10, height: 10)
            VStack(alignment: .leading, spacing: 2) {
                Text(controller.statusLine)
                Text(detail)
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }
            Spacer()
            Picker("Mode", selection: $controller.mode) {
                ForEach(RemoteMode.allCases) { mode in
                    Text(mode.title).tag(mode)
                }
            }
            .pickerStyle(.segmented)
            .labelsHidden()
            .fixedSize()
        }
    }

    private var connected: Bool {
        controller.isConnected || controller.touchAvailable
    }

    private var color: Color {
        if controller.needsAttention { return .orange }
        return connected ? .green : .secondary
    }

    private var detail: String {
        if !controller.accessibilityGranted { return "Needs Accessibility. See the General tab." }
        if !controller.inputMonitoringGranted { return "Needs Input Monitoring. See the General tab." }
        if !connected { return "Press any button on the remote to wake it." }
        if !controller.touchAvailable { return "Buttons work. Still looking for the clickpad." }
        if !controller.isConnected { return "Clickpad works. Still looking for the buttons." }
        return "Clickpad and buttons are ready."
    }
}

// MARK: - Buttons

private struct ButtonsTab: View {
    @ObservedObject var controller: RemoteController
    @State private var editingMode: RemoteMode = .mouse

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            Picker("Mode", selection: $editingMode) {
                ForEach(RemoteMode.allCases) { mode in
                    Text("\(mode.title) mode").tag(mode)
                }
            }
            .pickerStyle(.segmented)
            .labelsHidden()

            Text("Press a button on the remote and its row lights up.")
                .font(.caption)
                .foregroundStyle(.secondary)

            ScrollView {
                VStack(spacing: 4) {
                    ForEach(RemoteButton.allCases) { button in
                        ButtonRow(controller: controller, button: button, mode: editingMode)
                    }
                }
            }

            HStack {
                Button("Restore Defaults") { controller.resetButtons(in: editingMode) }
                Spacer()
            }
        }
        .padding(.top, 8)
        .onAppear { editingMode = controller.mode }
    }
}

private struct ButtonRow: View {
    @ObservedObject var controller: RemoteController
    let button: RemoteButton
    let mode: RemoteMode

    var body: some View {
        let binding = controller.binding(for: button, in: mode)
        HStack(spacing: 8) {
            Image(systemName: button.symbol)
                .frame(width: 22)
            Text(button.title)
            Spacer()
            if binding.kind == .customShortcut {
                ShortcutRecorder(shortcut: binding.shortcut) { recorded in
                    controller.setShortcut(recorded, for: button, in: mode)
                }
            }
            Picker(button.title, selection: Binding(
                get: { controller.binding(for: button, in: mode).kind },
                set: { controller.setKind($0, for: button, in: mode) }
            )) {
                ForEach(ActionKind.allCases) { kind in
                    Text(kind.title).tag(kind)
                }
            }
            .labelsHidden()
            .frame(width: 190)
        }
        .padding(.horizontal, 8)
        .padding(.vertical, 4)
        .background(
            RoundedRectangle(cornerRadius: 6)
                .fill(controller.lastPressed == button ? Color.accentColor.opacity(0.25) : Color.clear)
        )
        .animation(.easeOut(duration: 0.2), value: controller.lastPressed)
    }
}

// MARK: - General

private struct GeneralTab: View {
    @ObservedObject var controller: RemoteController

    var body: some View {
        Form {
            Section("Startup") {
                Toggle("Launch at login", isOn: $controller.launchAtLogin)
                if let error = controller.loginItemError {
                    Text(error).font(.caption).foregroundStyle(.red)
                }
            }

            Section("Permissions") {
                PermissionRow(title: "Accessibility",
                              detail: "Lets the app move the cursor, click, and press keys.",
                              granted: controller.accessibilityGranted) {
                    Permissions.promptForAccessibility()
                    Permissions.openAccessibilitySettings()
                }
                PermissionRow(title: "Input Monitoring",
                              detail: "Lets the app read the remote's buttons.",
                              granted: controller.inputMonitoringGranted) {
                    Permissions.requestInputMonitoring()
                    Permissions.openInputMonitoringSettings()
                }
            }

            Section("Buttons") {
                Toggle("Take over the buttons from macOS", isOn: $controller.takeOverButtons)
                Text(takeOverDetail)
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }

            Section("Pairing") {
                Text("Hold Back and Volume Up near your Mac for about five seconds, then connect the remote in Bluetooth settings.")
                    .font(.caption)
                    .foregroundStyle(.secondary)
                Button("Open Bluetooth Settings") { Permissions.openBluetoothSettings() }
            }
        }
        .formStyle(.grouped)
    }

    private var takeOverDetail: String {
        if !controller.isConnected {
            return "On: every button does what you chose and nothing else. Off: macOS keeps handling volume and play/pause itself."
        }
        if controller.buttonsExclusive {
            return "Working. Every button does exactly what you chose."
        }
        if controller.takeOverButtons {
            return "macOS wouldn't hand the buttons over, so they're shared. Volume and play/pause stay with macOS, and remapping those four may double up."
        }
        return "Shared with macOS. Volume and play/pause stay with macOS, and remapping those four may double up."
    }
}

private struct PermissionRow: View {
    let title: String
    let detail: String
    let granted: Bool
    let fix: () -> Void

    var body: some View {
        HStack {
            Image(systemName: granted ? "checkmark.circle.fill" : "exclamationmark.triangle.fill")
                .foregroundStyle(granted ? Color.green : Color.orange)
            VStack(alignment: .leading, spacing: 2) {
                Text(title)
                Text(detail).font(.caption).foregroundStyle(.secondary)
            }
            Spacer()
            if !granted {
                Button("Allow...", action: fix)
            }
        }
    }
}
