import XCTest
#if canImport(RemoteCore)
@testable import RemoteCore
#endif

final class ButtonMappingTests: XCTestCase {
    func testUsagesFromTheRealRemote() {
        XCTAssertEqual(RemoteButton.from(usagePage: 0x0C, usage: 0x80), .select)
        XCTAssertEqual(RemoteButton.from(usagePage: 0x01, usage: 0x86), .back)
        XCTAssertEqual(RemoteButton.from(usagePage: 0x0C, usage: 0x60), .tv)
        XCTAssertEqual(RemoteButton.from(usagePage: 0x0C, usage: 0xCD), .playPause)
        XCTAssertEqual(RemoteButton.from(usagePage: 0x0C, usage: 0xE2), .mute)
        XCTAssertEqual(RemoteButton.from(usagePage: 0x0C, usage: 0xE9), .volumeUp)
        XCTAssertEqual(RemoteButton.from(usagePage: 0x0C, usage: 0xEA), .volumeDown)
        XCTAssertEqual(RemoteButton.from(usagePage: 0x0C, usage: 0x04), .siri)
        XCTAssertEqual(RemoteButton.from(usagePage: 0x0C, usage: 0x30), .power)
        XCTAssertEqual(RemoteButton.from(usagePage: 0x0C, usage: 0x42), .up)
        XCTAssertEqual(RemoteButton.from(usagePage: 0x0C, usage: 0x45), .right)
    }

    func testUnknownUsageIsIgnored() {
        XCTAssertNil(RemoteButton.from(usagePage: 0x0C, usage: 0x01))
        XCTAssertNil(RemoteButton.from(usagePage: 0x07, usage: 0x80))
    }

    func testEveryButtonHasAUniqueUsage() {
        var seen = Set<RemoteButton>()
        for page in [0x01, 0x0C] {
            for usage in 0...0x2FF {
                if let button = RemoteButton.from(usagePage: page, usage: usage) {
                    XCTAssertTrue(seen.insert(button).inserted, "\(button) is mapped twice")
                }
            }
        }
        XCTAssertEqual(seen.count, RemoteButton.allCases.count)
    }

    func testMouseModeDefaults() {
        let map = ButtonMap()
        XCTAssertEqual(map.binding(for: .select, in: .mouse).kind, .leftClick)
        XCTAssertEqual(map.binding(for: .back, in: .mouse).kind, .rightClick)
        XCTAssertEqual(map.binding(for: .tv, in: .mouse).kind, .toggleMode)
        XCTAssertEqual(map.binding(for: .siri, in: .mouse).kind, .spotlight)
        XCTAssertEqual(map.binding(for: .playPause, in: .mouse).kind, .playPause)
        XCTAssertEqual(map.binding(for: .volumeUp, in: .mouse).kind, .volumeUp)
    }

    func testModeToggleIsReachableFromBothModes() {
        let map = ButtonMap()
        for mode in RemoteMode.allCases {
            let hasToggle = RemoteButton.allCases.contains {
                map.binding(for: $0, in: mode).kind == .toggleMode
            }
            XCTAssertTrue(hasToggle, "\(mode) has no way back")
        }
    }

    func testCustomBindingSurvivesSaveAndLoad() throws {
        var map = ButtonMap()
        let shortcut = KeyShortcut(keyCode: 3, modifiers: KeyShortcut.command | KeyShortcut.shift, label: "Shift Cmd F")
        map.set(ButtonBinding(.customShortcut, shortcut: shortcut), for: .power, in: .mouse)
        map.set(ButtonBinding(.none), for: .siri, in: .media)
        let data = try JSONEncoder().encode(map)
        let loaded = try JSONDecoder().decode(ButtonMap.self, from: data)
        XCTAssertEqual(loaded, map)
        XCTAssertEqual(loaded.binding(for: .power, in: .mouse).shortcut, shortcut)
        XCTAssertEqual(loaded.binding(for: .siri, in: .media).kind, .none)
        XCTAssertEqual(loaded.binding(for: .siri, in: .mouse).kind, .spotlight)
    }

    func testResetOnlyTouchesOneMode() {
        var map = ButtonMap()
        map.set(ButtonBinding(.escape), for: .back, in: .mouse)
        map.set(ButtonBinding(.space), for: .back, in: .media)
        map.reset(mode: .mouse)
        XCTAssertEqual(map.binding(for: .back, in: .mouse).kind, .rightClick)
        XCTAssertEqual(map.binding(for: .back, in: .media).kind, .space)
    }

    func testDisabledButtonNeverFires() {
        XCTAssertFalse(ButtonMap.shouldFire(ButtonBinding(.none), for: .select, exclusive: true))
        XCTAssertFalse(ButtonMap.shouldFire(ButtonBinding(.none), for: .select, exclusive: false))
    }

    func testSharedAccessDoesNotDoubleUpOnSystemButtons() {
        XCTAssertFalse(ButtonMap.shouldFire(ButtonBinding(.volumeUp), for: .volumeUp, exclusive: false))
        XCTAssertFalse(ButtonMap.shouldFire(ButtonBinding(.playPause), for: .playPause, exclusive: false))
        XCTAssertTrue(ButtonMap.shouldFire(ButtonBinding(.volumeUp), for: .volumeUp, exclusive: true))
        // Remapped buttons and buttons macOS ignores always fire.
        XCTAssertTrue(ButtonMap.shouldFire(ButtonBinding(.nextTrack), for: .volumeUp, exclusive: false))
        XCTAssertTrue(ButtonMap.shouldFire(ButtonBinding(.leftClick), for: .select, exclusive: false))
    }

    func testModeToggles() {
        XCTAssertEqual(RemoteMode.mouse.toggled, .media)
        XCTAssertEqual(RemoteMode.media.toggled, .mouse)
    }

    func testSettingsSurviveSaveAndLoad() throws {
        var settings = PointerSettings()
        settings.speed = 2.2
        settings.invertScroll = true
        let data = try JSONEncoder().encode(settings)
        XCTAssertEqual(try JSONDecoder().decode(PointerSettings.self, from: data), settings)
    }
}
