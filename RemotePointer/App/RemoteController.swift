import AppKit
import Combine

/// The middle of the app. Takes input events from the sources, runs them
/// through the pointer engine and the button map, and posts the results.
final class RemoteController: ObservableObject {
    // Status shown in the menu and settings.
    @Published private(set) var isConnected = false
    @Published private(set) var buttonsExclusive = false
    @Published private(set) var touchAvailable = false
    @Published private(set) var accessibilityGranted = Permissions.accessibilityGranted
    @Published private(set) var inputMonitoringGranted = Permissions.inputMonitoringGranted
    @Published private(set) var lastPressed: RemoteButton?
    @Published private(set) var loginItemError: String?

    // Things you can change.
    @Published var mode: RemoteMode = SettingsStore.mode {
        didSet {
            guard mode != oldValue else { return }
            SettingsStore.mode = mode
            modeChanged()
        }
    }

    @Published var pointer: PointerSettings = SettingsStore.loadPointerSettings() {
        didSet {
            engine.settings = pointer
            SettingsStore.save(pointer)
        }
    }

    @Published var buttons: ButtonMap = SettingsStore.loadButtonMap() {
        didSet { SettingsStore.save(buttons) }
    }

    @Published var takeOverButtons: Bool = SettingsStore.takeOverButtons {
        didSet {
            guard takeOverButtons != oldValue else { return }
            SettingsStore.takeOverButtons = takeOverButtons
            restartButtonSource()
        }
    }

    @Published var launchAtLogin: Bool = LoginItem.isEnabled {
        didSet {
            guard launchAtLogin != oldValue, launchAtLogin != LoginItem.isEnabled else { return }
            loginItemError = LoginItem.setEnabled(launchAtLogin)
            if loginItemError != nil { launchAtLogin = LoginItem.isEnabled }
        }
    }

    private let buttonSource: HIDButtonSource
    private let touchSource = MultitouchSource()
    private let poster = EventPoster()
    private var engine: PointerEngine
    private var motion = MotionInterpolator()
    private var scrolling = MotionInterpolator()

    private var held: [RemoteButton: ButtonBinding] = [:]
    private var repeatTimers: [RemoteButton: Timer] = [:]
    private var frameTimer: Timer?
    private var permissionTimer: Timer?
    private var lastTouchTime = 0.0
    private var touching = false
    private var highlightReset: Timer?

    /// Seconds the cursor holds still after a clickpad press.
    private static let clickFreeze = 0.14
    private static let repeatDelay = 0.4
    private static let repeatInterval = 0.09
    private static let frameInterval = 1.0 / 120.0

    init() {
        let settings = SettingsStore.loadPointerSettings()
        engine = PointerEngine(settings: settings)
        buttonSource = HIDButtonSource(wantsExclusiveAccess: SettingsStore.takeOverButtons)

        buttonSource.onEvent = { [weak self] event in self?.handle(event) }
        touchSource.onEvent = { [weak self] event in self?.handle(event) }

        DispatchQueue.main.async { [weak self] in
            self?.start()
        }
    }

    private func start() {
        if !accessibilityGranted { Permissions.promptForAccessibility() }
        if !inputMonitoringGranted { Permissions.requestInputMonitoring() }
        buttonSource.start()
        touchSource.start()

        let timer = Timer(timeInterval: 2, repeats: true) { [weak self] _ in
            self?.refreshPermissions()
        }
        RunLoop.main.add(timer, forMode: .common)
        permissionTimer = timer

        if SettingsStore.consumeFirstLaunch() {
            SettingsWindow.show(controller: self)
        }
    }

    // MARK: - Status

    var needsAttention: Bool {
        !accessibilityGranted || !inputMonitoringGranted
    }

    var menuBarSymbol: String {
        if needsAttention { return "exclamationmark.triangle" }
        guard isConnected || touchAvailable else { return "appletvremote.gen4" }
        return mode == .mouse ? "cursorarrow.motionlines" : "appletvremote.gen4.fill"
    }

    var statusLine: String {
        if isConnected || touchAvailable {
            return "Remote connected"
        }
        return "Remote not connected"
    }

    private func refreshPermissions() {
        let accessibility = Permissions.accessibilityGranted
        let monitoring = Permissions.inputMonitoringGranted
        if accessibility != accessibilityGranted { accessibilityGranted = accessibility }
        if monitoring != inputMonitoringGranted {
            inputMonitoringGranted = monitoring
            // The button reader can't open the remote without this, so try
            // again the moment it's granted.
            if monitoring { restartButtonSource() }
        }
        let login = LoginItem.isEnabled
        if login != launchAtLogin { launchAtLogin = login }
    }

    private func restartButtonSource() {
        buttonSource.stop()
        buttonSource.wantsExclusiveAccess = takeOverButtons
        buttonSource.start()
    }

    // MARK: - Input

    private func handle(_ event: RemoteInputEvent) {
        switch event {
        case .connected(let exclusive):
            isConnected = true
            buttonsExclusive = exclusive
            touchSource.refresh()

        case .disconnected:
            isConnected = false
            buttonsExclusive = false
            releaseEverything()
            touchSource.remoteDisconnected()

        case .touchAvailable(let available):
            touchAvailable = available
            if !available { endTouch() }

        case .button(let button, let pressed):
            if pressed {
                buttonDown(button)
            } else {
                buttonUp(button)
            }

        case .touch(let frame):
            touch(frame)

        case .touchEnded:
            endTouch()
        }
    }

    private func touch(_ frame: TouchFrame) {
        lastTouchTime = frame.time
        touching = true
        guard mode == .mouse else { return }
        switch engine.touch(frame) {
        case .move(let dx, let dy):
            motion.add(dx: dx, dy: dy)
            startFrameTimer()
        case .scroll(let pixels):
            scrolling.add(dx: 0, dy: pixels)
            startFrameTimer()
        case nil:
            break
        }
    }

    private func endTouch() {
        touching = false
        engine.lift()
    }

    private func startFrameTimer() {
        guard frameTimer == nil else { return }
        let timer = Timer(timeInterval: RemoteController.frameInterval, repeats: true) { [weak self] _ in
            self?.frame()
        }
        timer.tolerance = 0
        RunLoop.main.add(timer, forMode: .common)
        frameTimer = timer
    }

    private func frame() {
        let move = motion.tick()
        poster.moveBy(dx: move.dx, dy: move.dy)
        let scroll = scrolling.tick()
        poster.scroll(pixels: scroll.dy)
        if motion.isEmpty && scrolling.isEmpty {
            frameTimer?.invalidate()
            frameTimer = nil
        }
    }

    // MARK: - Buttons

    private func buttonDown(_ button: RemoteButton) {
        lastPressed = button
        highlightReset?.invalidate()
        highlightReset = Timer.scheduledTimer(withTimeInterval: 1.5, repeats: false) { [weak self] _ in
            self?.lastPressed = nil
        }

        let binding = buttons.binding(for: button, in: mode)
        guard ButtonMap.shouldFire(binding, for: button, exclusive: buttonsExclusive) else { return }
        held[button] = binding

        if binding.kind.isMouseButton {
            // Pressing the pad rolls the fingertip. Hold the cursor still so
            // the click lands where you were pointing.
            engine.freeze(until: lastTouchTime + RemoteController.clickFreeze)
            motion.clear()
        }

        perform(binding, down: true)

        if binding.kind.repeatsWhileHeld {
            let timer = Timer(fire: Date().addingTimeInterval(RemoteController.repeatDelay),
                              interval: RemoteController.repeatInterval, repeats: true) { [weak self] _ in
                guard let self, let current = self.held[button] else { return }
                self.perform(current, down: false)
                self.perform(current, down: true)
            }
            RunLoop.main.add(timer, forMode: .common)
            repeatTimers[button] = timer
        }
    }

    private func buttonUp(_ button: RemoteButton) {
        repeatTimers.removeValue(forKey: button)?.invalidate()
        guard let binding = held.removeValue(forKey: button) else { return }
        perform(binding, down: false)
    }

    private func releaseEverything() {
        for timer in repeatTimers.values { timer.invalidate() }
        repeatTimers.removeAll()
        for binding in held.values { perform(binding, down: false) }
        held.removeAll()
        poster.releaseAllMouseButtons()
        motion.clear()
        scrolling.clear()
        endTouch()
    }

    private func modeChanged() {
        poster.releaseAllMouseButtons()
        motion.clear()
        scrolling.clear()
        engine.lift()
    }

    private func perform(_ binding: ButtonBinding, down: Bool) {
        switch binding.kind {
        case .none:
            break
        case .leftClick:
            poster.mouse(.left, down: down)
        case .rightClick:
            poster.mouse(.right, down: down)
        case .middleClick:
            poster.mouse(.middle, down: down)
        case .toggleMode:
            if down { mode = mode.toggled }
        case .playPause:
            if down { poster.tapMediaKey(.playPause) }
        case .nextTrack:
            if down { poster.tapMediaKey(.next) }
        case .previousTrack:
            if down { poster.tapMediaKey(.previous) }
        case .volumeUp:
            if down { poster.tapMediaKey(.volumeUp) }
        case .volumeDown:
            if down { poster.tapMediaKey(.volumeDown) }
        case .mute:
            if down { poster.tapMediaKey(.mute) }
        case .spotlight:
            poster.key(49, modifiers: KeyShortcut.command, down: down)
        case .missionControl:
            poster.key(126, modifiers: KeyShortcut.control, down: down)
        case .arrowUp:
            poster.key(126, down: down)
        case .arrowDown:
            poster.key(125, down: down)
        case .arrowLeft:
            poster.key(123, down: down)
        case .arrowRight:
            poster.key(124, down: down)
        case .returnKey:
            poster.key(36, down: down)
        case .escape:
            poster.key(53, down: down)
        case .space:
            poster.key(49, down: down)
        case .customShortcut:
            if let shortcut = binding.shortcut {
                poster.key(shortcut.keyCode, modifiers: shortcut.modifiers, down: down)
            }
        }
    }

    // MARK: - Settings helpers

    func binding(for button: RemoteButton, in mode: RemoteMode) -> ButtonBinding {
        buttons.binding(for: button, in: mode)
    }

    func setKind(_ kind: ActionKind, for button: RemoteButton, in mode: RemoteMode) {
        var binding = buttons.binding(for: button, in: mode)
        binding.kind = kind
        buttons.set(binding, for: button, in: mode)
    }

    func setShortcut(_ shortcut: KeyShortcut?, for button: RemoteButton, in mode: RemoteMode) {
        var binding = buttons.binding(for: button, in: mode)
        binding.shortcut = shortcut
        buttons.set(binding, for: button, in: mode)
    }

    func resetButtons(in mode: RemoteMode) {
        buttons.reset(mode: mode)
    }

    func resetPointer() {
        pointer = PointerSettings()
    }
}
