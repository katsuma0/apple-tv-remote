import Foundation
import IOKit
import IOKit.hid

/// Reads the remote's buttons with IOHIDManager.
///
/// The remote exposes several HID interfaces. Buttons live on the consumer
/// control one (usage page 0x0C, usage 0x01), in input report 251.
final class HIDButtonSource: RemoteInputSource {
    static let appleBluetoothVendorID = 0x004C

    var onEvent: ((RemoteInputEvent) -> Void)?

    /// When true the source tries to seize the buttons so macOS stops
    /// handling volume and play/pause itself. Falls back to sharing.
    var wantsExclusiveAccess: Bool

    private var manager: IOHIDManager?
    private var openDevices: [UnsafeMutableRawPointer: IOHIDDevice] = [:]
    private var exclusiveDevices: Set<UnsafeMutableRawPointer> = []
    private var pressed: Set<RemoteButton> = []

    init(wantsExclusiveAccess: Bool) {
        self.wantsExclusiveAccess = wantsExclusiveAccess
    }

    func start() {
        guard manager == nil else { return }
        let manager = IOHIDManagerCreate(kCFAllocatorDefault, IOOptionBits(kIOHIDOptionsTypeNone))
        self.manager = manager

        let match: [String: Any] = [kIOHIDVendorIDKey: HIDButtonSource.appleBluetoothVendorID]
        IOHIDManagerSetDeviceMatching(manager, match as CFDictionary)

        let context = Unmanaged.passUnretained(self).toOpaque()
        IOHIDManagerRegisterDeviceMatchingCallback(manager, { context, _, _, device in
            guard let context else { return }
            Unmanaged<HIDButtonSource>.fromOpaque(context).takeUnretainedValue().deviceArrived(device)
        }, context)
        IOHIDManagerRegisterDeviceRemovalCallback(manager, { context, _, _, device in
            guard let context else { return }
            Unmanaged<HIDButtonSource>.fromOpaque(context).takeUnretainedValue().deviceLeft(device)
        }, context)
        IOHIDManagerScheduleWithRunLoop(manager, CFRunLoopGetMain(), CFRunLoopMode.commonModes.rawValue)
    }

    func stop() {
        guard let manager else { return }
        for device in openDevices.values {
            IOHIDDeviceRegisterInputValueCallback(device, nil, nil)
            IOHIDDeviceClose(device, IOOptionBits(kIOHIDOptionsTypeNone))
        }
        let wasConnected = !openDevices.isEmpty
        openDevices.removeAll()
        exclusiveDevices.removeAll()
        pressed.removeAll()
        IOHIDManagerUnscheduleFromRunLoop(manager, CFRunLoopGetMain(), CFRunLoopMode.commonModes.rawValue)
        self.manager = nil
        if wasConnected { onEvent?(.disconnected) }
    }

    // MARK: - Devices

    private func intProperty(_ device: IOHIDDevice, _ key: String) -> Int? {
        (IOHIDDeviceGetProperty(device, key as CFString) as? NSNumber)?.intValue
    }

    private func stringProperty(_ device: IOHIDDevice, _ key: String) -> String? {
        IOHIDDeviceGetProperty(device, key as CFString) as? String
    }

    private func isRemoteButtonInterface(_ device: IOHIDDevice) -> Bool {
        let transport = stringProperty(device, kIOHIDTransportKey) ?? ""
        guard transport.lowercased().contains("bluetooth") else { return false }
        guard intProperty(device, kIOHIDVendorIDKey) == HIDButtonSource.appleBluetoothVendorID else {
            return false
        }
        return intProperty(device, kIOHIDPrimaryUsagePageKey) == 0x0C
            && intProperty(device, kIOHIDPrimaryUsageKey) == 0x01
    }

    private func deviceArrived(_ device: IOHIDDevice) {
        guard isRemoteButtonInterface(device) else { return }
        let key = Unmanaged.passUnretained(device).toOpaque()
        guard openDevices[key] == nil else { return }

        var exclusive = false
        var result = kIOReturnError
        if wantsExclusiveAccess {
            result = IOHIDDeviceOpen(device, IOOptionBits(kIOHIDOptionsTypeSeizeDevice))
            exclusive = result == kIOReturnSuccess
        }
        if result != kIOReturnSuccess {
            result = IOHIDDeviceOpen(device, IOOptionBits(kIOHIDOptionsTypeNone))
        }
        guard result == kIOReturnSuccess else {
            NSLog("RemotePointer: could not open the remote's buttons (0x%08X)", UInt32(bitPattern: result))
            return
        }

        openDevices[key] = device
        if exclusive { exclusiveDevices.insert(key) }

        let context = Unmanaged.passUnretained(self).toOpaque()
        IOHIDDeviceRegisterInputValueCallback(device, { context, _, _, value in
            guard let context else { return }
            Unmanaged<HIDButtonSource>.fromOpaque(context).takeUnretainedValue().valueChanged(value)
        }, context)

        onEvent?(.connected(exclusive: exclusiveDevices.count == openDevices.count))
    }

    private func deviceLeft(_ device: IOHIDDevice) {
        let key = Unmanaged.passUnretained(device).toOpaque()
        guard openDevices.removeValue(forKey: key) != nil else { return }
        exclusiveDevices.remove(key)
        if openDevices.isEmpty {
            pressed.removeAll()
            onEvent?(.disconnected)
        }
    }

    private func valueChanged(_ value: IOHIDValue) {
        let element = IOHIDValueGetElement(value)
        let page = Int(IOHIDElementGetUsagePage(element))
        let usage = Int(IOHIDElementGetUsage(element))
        guard let button = RemoteButton.from(usagePage: page, usage: usage) else { return }
        let isDown = IOHIDValueGetIntegerValue(value) != 0
        if isDown {
            guard pressed.insert(button).inserted else { return }
        } else {
            guard pressed.remove(button) != nil else { return }
        }
        onEvent?(.button(button, pressed: isDown))
    }
}
