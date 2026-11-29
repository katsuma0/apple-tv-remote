import Foundation
import ServiceManagement

/// Saves settings to UserDefaults as JSON.
enum SettingsStore {
    private static let pointerKey = "pointerSettings"
    private static let buttonsKey = "buttonMap"
    private static let exclusiveKey = "takeOverButtons"
    private static let modeKey = "mode"
    private static let launchedKey = "hasLaunchedBefore"

    private static var defaults: UserDefaults { .standard }

    static func loadPointerSettings() -> PointerSettings {
        guard let data = defaults.data(forKey: pointerKey),
              let settings = try? JSONDecoder().decode(PointerSettings.self, from: data) else {
            return PointerSettings()
        }
        return settings
    }

    static func save(_ settings: PointerSettings) {
        if let data = try? JSONEncoder().encode(settings) {
            defaults.set(data, forKey: pointerKey)
        }
    }

    static func loadButtonMap() -> ButtonMap {
        guard let data = defaults.data(forKey: buttonsKey),
              let map = try? JSONDecoder().decode(ButtonMap.self, from: data) else {
            return ButtonMap()
        }
        return map
    }

    static func save(_ map: ButtonMap) {
        if let data = try? JSONEncoder().encode(map) {
            defaults.set(data, forKey: buttonsKey)
        }
    }

    static var takeOverButtons: Bool {
        get { defaults.object(forKey: exclusiveKey) as? Bool ?? true }
        set { defaults.set(newValue, forKey: exclusiveKey) }
    }

    static var mode: RemoteMode {
        get { RemoteMode(rawValue: defaults.string(forKey: modeKey) ?? "") ?? .mouse }
        set { defaults.set(newValue.rawValue, forKey: modeKey) }
    }

    /// True exactly once, on the first launch.
    static func consumeFirstLaunch() -> Bool {
        if defaults.bool(forKey: launchedKey) { return false }
        defaults.set(true, forKey: launchedKey)
        return true
    }
}

/// Launch at login through SMAppService. No helper app needed.
enum LoginItem {
    static var isEnabled: Bool {
        SMAppService.mainApp.status == .enabled
    }

    /// Returns an error message when macOS refuses.
    static func setEnabled(_ enabled: Bool) -> String? {
        do {
            if enabled {
                try SMAppService.mainApp.register()
            } else {
                try SMAppService.mainApp.unregister()
            }
            return nil
        } catch {
            return error.localizedDescription
        }
    }
}
