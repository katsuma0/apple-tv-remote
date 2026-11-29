import Foundation

/// Reads the clickpad through MultitouchSupport.
///
/// macOS claims the remote's digitizer interface for its own multitouch
/// driver, so raw HID reports never reach an app. The driver does publish
/// the touches through this private framework, the same one the built-in
/// trackpad uses. It's private API: fine for a tool you build yourself,
/// not something the App Store would accept, and Apple can change it.
final class MultitouchSource: RemoteInputSource {
    var onEvent: ((RemoteInputEvent) -> Void)?

    // Layout of one touch as the framework reports it.
    private struct MTPoint {
        var x: Float
        var y: Float
    }

    private struct MTVector {
        var position: MTPoint
        var velocity: MTPoint
    }

    private struct MTTouch {
        var frame: Int32
        var timestamp: Double
        var identifier: Int32
        var state: Int32
        var fingerID: Int32
        var handID: Int32
        var normalized: MTVector
        var size: Float
        var zero1: Int32
        var angle: Float
        var majorAxis: Float
        var minorAxis: Float
        var absolute: MTVector
        var zero2: Int32
        var zero3: Int32
        var density: Float
    }

    private typealias ContactCallback = @convention(c) (
        UnsafeMutableRawPointer?, UnsafeMutableRawPointer?, Int32, Double, Int32) -> Int32
    private typealias CreateListFn = @convention(c) () -> UnsafeRawPointer?
    private typealias RegisterFn = @convention(c) (UnsafeRawPointer?, ContactCallback) -> Void
    private typealias StartFn = @convention(c) (UnsafeRawPointer?, Int32) -> Int32
    private typealias StopFn = @convention(c) (UnsafeRawPointer?) -> Int32
    private typealias IsBuiltInFn = @convention(c) (UnsafeRawPointer?) -> UInt8
    private typealias DimensionsFn = @convention(c) (
        UnsafeRawPointer?, UnsafeMutablePointer<Int32>, UnsafeMutablePointer<Int32>) -> Int32

    /// States 3 and 4 mean the finger is on the glass. Everything else is
    /// hovering, lifting, or gone.
    private static let touchingStates: ClosedRange<Int32> = 3...4

    /// The C callback can't capture anything, so it finds the source here.
    private static weak var active: MultitouchSource?

    private let library = dlopen(
        "/System/Library/PrivateFrameworks/MultitouchSupport.framework/MultitouchSupport", RTLD_NOW)
    private var deviceList: CFArray?
    private var device: UnsafeRawPointer?
    private var retryTimer: Timer?
    private var retriesLeft = 0

    // Touch tracking. Only read and written on the main thread.
    private var trackedIdentifier: Int32?

    private func symbol<T>(_ name: String, as type: T.Type) -> T? {
        guard let library, let pointer = dlsym(library, name) else { return nil }
        return unsafeBitCast(pointer, to: type)
    }

    func start() {
        MultitouchSource.active = self
        refresh()
    }

    func stop() {
        retryTimer?.invalidate()
        retryTimer = nil
        detach()
    }

    /// Looks for the remote's touch surface. Call this when the remote
    /// connects. The multitouch device can show up a moment after the
    /// buttons do, so this keeps trying for a few seconds.
    func refresh() {
        retriesLeft = 8
        attemptAttach()
    }

    /// Call when the remote disconnects.
    func remoteDisconnected() {
        retryTimer?.invalidate()
        retryTimer = nil
        detach()
    }

    private func attemptAttach() {
        retryTimer?.invalidate()
        retryTimer = nil
        if attach() { return }
        guard retriesLeft > 0 else { return }
        retriesLeft -= 1
        retryTimer = Timer.scheduledTimer(withTimeInterval: 1.5, repeats: false) { [weak self] _ in
            self?.attemptAttach()
        }
    }

    private func attach() -> Bool {
        detach()
        guard let createList = symbol("MTDeviceCreateList", as: CreateListFn.self),
              let register = symbol("MTRegisterContactFrameCallback", as: RegisterFn.self),
              let startDevice = symbol("MTDeviceStart", as: StartFn.self),
              let raw = createList() else {
            return false
        }
        let list = Unmanaged<CFArray>.fromOpaque(raw).takeRetainedValue()
        for index in 0..<CFArrayGetCount(list) {
            guard let candidate = CFArrayGetValueAtIndex(list, index), isRemoteSurface(candidate) else {
                continue
            }
            register(candidate, MultitouchSource.contactCallback)
            _ = startDevice(candidate, 0)
            deviceList = list
            device = candidate
            onEvent?(.touchAvailable(true))
            return true
        }
        return false
    }

    private func detach() {
        guard let current = device else { return }
        if let unregister = symbol("MTUnregisterContactFrameCallback", as: RegisterFn.self) {
            unregister(current, MultitouchSource.contactCallback)
        }
        if let stopDevice = symbol("MTDeviceStop", as: StopFn.self) {
            _ = stopDevice(current)
        }
        device = nil
        deviceList = nil
        if trackedIdentifier != nil {
            trackedIdentifier = nil
            onEvent?(.touchEnded)
        }
        onEvent?(.touchAvailable(false))
    }

    /// The remote's clickpad is small, square, and not built in. A Magic
    /// Trackpad is external too, but several times the size.
    private func isRemoteSurface(_ candidate: UnsafeRawPointer) -> Bool {
        if let isBuiltIn = symbol("MTDeviceIsBuiltIn", as: IsBuiltInFn.self), isBuiltIn(candidate) != 0 {
            return false
        }
        guard let dimensions = symbol("MTDeviceGetSensorSurfaceDimensions", as: DimensionsFn.self) else {
            return false
        }
        var width: Int32 = 0
        var height: Int32 = 0
        _ = dimensions(candidate, &width, &height)
        // Hundredths of a millimeter. The 2nd generation remote reports 2775 x 2775.
        return width >= 1500 && width <= 5000 && height >= 1500 && height <= 5000
    }

    // MARK: - Frames

    private static let contactCallback: ContactCallback = { _, touches, count, timestamp, _ in
        var contacts: [(identifier: Int32, frame: TouchFrame)] = []
        if let touches, count > 0 {
            let typed = touches.assumingMemoryBound(to: MTTouch.self)
            for index in 0..<Int(count) {
                let touch = typed[index]
                guard MultitouchSource.touchingStates.contains(touch.state) else { continue }
                let time = touch.timestamp > 0 ? touch.timestamp : timestamp
                contacts.append((touch.identifier, TouchFrame(
                    x: Double(touch.normalized.position.x),
                    y: Double(touch.normalized.position.y),
                    size: Double(touch.size),
                    time: time)))
            }
        }
        DispatchQueue.main.async {
            MultitouchSource.active?.handle(contacts)
        }
        return 0
    }

    private func handle(_ contacts: [(identifier: Int32, frame: TouchFrame)]) {
        guard device != nil else { return }
        if let tracked = trackedIdentifier,
           let match = contacts.first(where: { $0.identifier == tracked }) {
            onEvent?(.touch(match.frame))
            return
        }
        if trackedIdentifier != nil {
            trackedIdentifier = nil
            onEvent?(.touchEnded)
        }
        if let first = contacts.first {
            trackedIdentifier = first.identifier
            onEvent?(.touch(first.frame))
        }
    }
}
