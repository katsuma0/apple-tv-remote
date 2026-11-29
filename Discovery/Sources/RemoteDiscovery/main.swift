// RemoteDiscovery
//
// Step 1 of the Siri Remote mouse project. This logs everything the remote
// sends, from two angles at once:
//
//   1. IOHIDManager: every element value and every raw input report.
//   2. GameController: whatever GCController / GCMicroGamepad exposes.
//
// Nothing here is filtered or interpreted beyond naming a few well known
// usages. The point is to see the truth before building on top of it.
//
// Usage:
//   swift run RemoteDiscovery          listen to likely remotes only
//   swift run RemoteDiscovery --all    listen to every HID device (noisy)
//   Add --elements to also dump report descriptors and element lists.
//
// A third probe asks the private MultitouchSupport framework for touch
// frames, since macOS may claim the remote's touch surface for itself.
//
// Type a note and press Return at any time to drop a marker into the log.

import AppKit
import Foundation
import GameController
import IOKit
import IOKit.hid

let dumpDetails = CommandLine.arguments.contains("--elements")

// MARK: - Logging

final class Log {
    static let shared = Log()

    let path: String
    private let handle: FileHandle?
    private let start = Date()

    private init() {
        path = FileManager.default.currentDirectoryPath + "/discovery-log.txt"
        FileManager.default.createFile(atPath: path, contents: nil)
        handle = FileHandle(forWritingAtPath: path)
        setvbuf(stdout, nil, _IOLBF, 0)
    }

    func line(_ text: String) {
        let stamp = String(format: "%8.3f", Date().timeIntervalSince(start))
        let out = "[\(stamp)] \(text)\n"
        fputs(out, stdout)
        if let data = out.data(using: .utf8) {
            handle?.write(data)
        }
    }
}

func log(_ text: String) {
    Log.shared.line(text)
}

func hex(_ value: Int, width: Int = 4) -> String {
    let digits = String(value, radix: 16, uppercase: true)
    let padding = String(repeating: "0", count: max(0, width - digits.count))
    return "0x" + padding + digits
}

func hexBytes(_ pointer: UnsafePointer<UInt8>, count: Int) -> String {
    var parts: [String] = []
    parts.reserveCapacity(count)
    for index in 0..<count {
        let digits = String(pointer[index], radix: 16, uppercase: true)
        parts.append(digits.count == 1 ? "0" + digits : digits)
    }
    return parts.joined(separator: " ")
}

// MARK: - Usage names

func usagePageName(_ page: Int) -> String {
    switch page {
    case 0x01: return "GenericDesktop"
    case 0x06: return "GenericDeviceControls"
    case 0x07: return "Keyboard"
    case 0x08: return "LED"
    case 0x09: return "Button"
    case 0x0B: return "Telephony"
    case 0x0C: return "Consumer"
    case 0x0D: return "Digitizer"
    case 0x20: return "Sensor"
    case 0xFF00...0xFFFF: return "VendorSpecific"
    default: return "Unknown"
    }
}

func usageName(page: Int, usage: Int) -> String {
    switch (page, usage) {
    case (0x01, 0x30): return "X"
    case (0x01, 0x31): return "Y"
    case (0x01, 0x32): return "Z"
    case (0x01, 0x38): return "Wheel"
    case (0x01, 0x86): return "SystemAppMenu"
    case (0x01, 0x89): return "SystemMenuSelect"
    case (0x01, 0x8A): return "SystemMenuRight"
    case (0x01, 0x8B): return "SystemMenuLeft"
    case (0x01, 0x8C): return "SystemMenuUp"
    case (0x01, 0x8D): return "SystemMenuDown"
    case (0x0C, 0x04): return "Microphone"
    case (0x0C, 0x30): return "Power"
    case (0x0C, 0x40): return "Menu"
    case (0x0C, 0x41): return "MenuPick"
    case (0x0C, 0x42): return "MenuUp"
    case (0x0C, 0x43): return "MenuDown"
    case (0x0C, 0x44): return "MenuLeft"
    case (0x0C, 0x45): return "MenuRight"
    case (0x0C, 0x60): return "DataOnScreen"
    case (0x0C, 0xB0): return "Play"
    case (0x0C, 0xB1): return "Pause"
    case (0x0C, 0xB3): return "FastForward"
    case (0x0C, 0xB4): return "Rewind"
    case (0x0C, 0xCD): return "PlayPause"
    case (0x0C, 0xCF): return "VoiceCommand"
    case (0x0C, 0xE2): return "Mute"
    case (0x0C, 0xE9): return "VolumeUp"
    case (0x0C, 0xEA): return "VolumeDown"
    case (0x0C, 0x223): return "ACHome"
    case (0x0C, 0x224): return "ACBack"
    case (0x0D, 0x22): return "Finger"
    case (0x0D, 0x30): return "TipPressure"
    case (0x0D, 0x33): return "Touch"
    case (0x0D, 0x42): return "TipSwitch"
    case (0x0D, 0x47): return "TouchValid"
    case (0x0D, 0x48): return "Width"
    case (0x0D, 0x49): return "Height"
    case (0x0D, 0x51): return "ContactID"
    case (0x0D, 0x54): return "ContactCount"
    case (0x0D, 0x56): return "ScanTime"
    default: return ""
    }
}

func elementTypeName(_ raw: Int) -> String {
    switch raw {
    case 1: return "input.misc"
    case 2: return "input.button"
    case 3: return "input.axis"
    case 4: return "input.scancodes"
    case 129: return "output"
    case 257: return "feature"
    case 513: return "collection"
    default: return "type(\(raw))"
    }
}

// MARK: - HID

final class DeviceContext {
    let name: String
    let buffer: UnsafeMutablePointer<UInt8>
    let bufferSize: Int

    init(name: String, bufferSize: Int) {
        self.name = name
        self.bufferSize = bufferSize
        self.buffer = UnsafeMutablePointer<UInt8>.allocate(capacity: bufferSize)
        self.buffer.initialize(repeating: 0, count: bufferSize)
    }
}

func intProperty(_ device: IOHIDDevice, _ key: String) -> Int? {
    (IOHIDDeviceGetProperty(device, key as CFString) as? NSNumber)?.intValue
}

func stringProperty(_ device: IOHIDDevice, _ key: String) -> String? {
    IOHIDDeviceGetProperty(device, key as CFString) as? String
}

let hidValueCallback: IOHIDValueCallback = { context, _, _, value in
    guard let context else { return }
    let device = Unmanaged<DeviceContext>.fromOpaque(context).takeUnretainedValue()
    let element = IOHIDValueGetElement(value)
    let page = Int(IOHIDElementGetUsagePage(element))
    let usage = Int(IOHIDElementGetUsage(element))
    let length = IOHIDValueGetLength(value)

    var rendered: String
    if length > 8 {
        rendered = "bytes[\(length)]=" + hexBytes(IOHIDValueGetBytePtr(value), count: length)
    } else {
        rendered = "value=\(IOHIDValueGetIntegerValue(value))"
    }

    let name = usageName(page: page, usage: usage)
    let label = name.isEmpty ? "" : " (\(name))"
    let range = "[\(IOHIDElementGetLogicalMin(element))...\(IOHIDElementGetLogicalMax(element))]"
    log("HID VALUE  \(device.name) | page=\(hex(page)) \(usagePageName(page))"
        + " usage=\(hex(usage))\(label) \(rendered) range=\(range)")
}

let hidReportCallback: IOHIDReportCallback = { context, _, _, _, reportID, report, length in
    guard let context else { return }
    let device = Unmanaged<DeviceContext>.fromOpaque(context).takeUnretainedValue()
    log("HID REPORT \(device.name) | id=\(reportID) len=\(length) | "
        + hexBytes(report, count: length))
}

final class HIDProbe {
    private let manager = IOHIDManagerCreate(kCFAllocatorDefault, IOOptionBits(kIOHIDOptionsTypeNone))
    private let listenToEverything: Bool
    private var contexts: [UnsafeMutableRawPointer: DeviceContext] = [:]

    init(listenToEverything: Bool) {
        self.listenToEverything = listenToEverything
    }

    func start() {
        reportAccess()

        if listenToEverything {
            IOHIDManagerSetDeviceMatching(manager, nil)
        } else {
            // 0x004C is Apple's Bluetooth SIG company ID, 0x05AC its USB vendor ID.
            // The remote can show up under either depending on the OS release.
            let matches: [[String: Any]] = [
                [kIOHIDVendorIDKey: 0x004C],
                [kIOHIDVendorIDKey: 0x05AC],
            ]
            IOHIDManagerSetDeviceMatchingMultiple(manager, matches as CFArray)
        }

        let context = Unmanaged.passUnretained(self).toOpaque()
        IOHIDManagerRegisterDeviceMatchingCallback(manager, { context, _, _, device in
            guard let context else { return }
            Unmanaged<HIDProbe>.fromOpaque(context).takeUnretainedValue().deviceArrived(device)
        }, context)
        IOHIDManagerRegisterDeviceRemovalCallback(manager, { context, _, _, device in
            guard let context else { return }
            Unmanaged<HIDProbe>.fromOpaque(context).takeUnretainedValue().deviceLeft(device)
        }, context)

        IOHIDManagerScheduleWithRunLoop(manager, CFRunLoopGetMain(), CFRunLoopMode.defaultMode.rawValue)
        let result = IOHIDManagerOpen(manager, IOOptionBits(kIOHIDOptionsTypeNone))
        if result == kIOReturnSuccess {
            log("HID manager open: OK")
        } else {
            log("HID manager open FAILED: \(hex(Int(UInt32(bitPattern: result)), width: 8))."
                + " If this is 0xE00002E2 (not permitted), grant Input Monitoring to your terminal"
                + " in System Settings > Privacy & Security > Input Monitoring, then quit and reopen it.")
        }
    }

    private func reportAccess() {
        let access = IOHIDCheckAccess(kIOHIDRequestTypeListenEvent)
        if access == kIOHIDAccessTypeGranted {
            log("Input Monitoring: granted")
        } else {
            log("Input Monitoring: NOT granted yet. Requesting it now."
                + " macOS attaches the permission to your terminal app, not to this tool.")
            let granted = IOHIDRequestAccess(kIOHIDRequestTypeListenEvent)
            log("Input Monitoring request result: \(granted ? "granted" : "not granted (approve it, then restart the terminal and run again)")")
        }
    }

    private func isCandidate(vendor: Int, name: String, transport: String) -> Bool {
        if listenToEverything { return true }
        let lowered = name.lowercased()
        if lowered.contains("remote") { return true }
        if vendor == 0x004C { return true }
        let isBluetooth = transport.lowercased().contains("bluetooth")
        let isOrdinaryInput = ["keyboard", "trackpad", "mouse"].contains { lowered.contains($0) }
        return isBluetooth && !isOrdinaryInput
    }

    private func deviceArrived(_ device: IOHIDDevice) {
        let vendor = intProperty(device, kIOHIDVendorIDKey) ?? -1
        let product = intProperty(device, kIOHIDProductIDKey) ?? -1
        let name = stringProperty(device, kIOHIDProductKey) ?? "(no name)"
        let transport = stringProperty(device, kIOHIDTransportKey) ?? "(no transport)"
        let primaryPage = intProperty(device, kIOHIDPrimaryUsagePageKey) ?? -1
        let primaryUsage = intProperty(device, kIOHIDPrimaryUsageKey) ?? -1
        let candidate = isCandidate(vendor: vendor, name: name, transport: transport)

        log("HID DEVICE \(candidate ? "LISTENING" : "skipped  ") | \"\(name)\""
            + " vendor=\(hex(vendor)) product=\(hex(product)) transport=\(transport)"
            + " primary=\(hex(primaryPage))/\(hex(primaryUsage))")
        guard candidate else { return }

        if dumpDetails {
            if let pairs = IOHIDDeviceGetProperty(device, kIOHIDDeviceUsagePairsKey as CFString) as? [[String: Any]] {
                let rendered = pairs.map { pair -> String in
                    let page = (pair[kIOHIDDeviceUsagePageKey] as? NSNumber)?.intValue ?? -1
                    let usage = (pair[kIOHIDDeviceUsageKey] as? NSNumber)?.intValue ?? -1
                    return "\(hex(page))/\(hex(usage))"
                }
                log("    usage pairs: " + rendered.joined(separator: ", "))
            }

            if let descriptor = IOHIDDeviceGetProperty(device, kIOHIDReportDescriptorKey as CFString) as? Data {
                let rendered = descriptor.map { byte -> String in
                    let digits = String(byte, radix: 16, uppercase: true)
                    return digits.count == 1 ? "0" + digits : digits
                }
                log("    report descriptor (\(descriptor.count) bytes): " + rendered.joined(separator: " "))
            } else {
                log("    report descriptor: not available")
            }
            dumpElements(of: device)
        }

        let tag = "\"\(name)\" \(hex(vendor)):\(hex(product))"
        let size = max(intProperty(device, kIOHIDMaxInputReportSizeKey) ?? 0, 64)
        let deviceContext = DeviceContext(name: tag, bufferSize: size)
        let key = Unmanaged.passUnretained(device).toOpaque()
        contexts[key] = deviceContext

        let pointer = Unmanaged.passUnretained(deviceContext).toOpaque()
        IOHIDDeviceRegisterInputValueCallback(device, hidValueCallback, pointer)
        IOHIDDeviceRegisterInputReportCallback(
            device, deviceContext.buffer, deviceContext.bufferSize, hidReportCallback, pointer)
        log("    max input report size: \(size) bytes. Waiting for input.")
    }

    private func deviceLeft(_ device: IOHIDDevice) {
        let name = stringProperty(device, kIOHIDProductKey) ?? "(no name)"
        log("HID DEVICE REMOVED | \"\(name)\"")
        // The context is kept alive on purpose. A late callback must never
        // touch freed memory, and this tool only runs for a few minutes.
    }

    private func dumpElements(of device: IOHIDDevice) {
        guard let elements = IOHIDDeviceCopyMatchingElements(
            device, nil, IOOptionBits(kIOHIDOptionsTypeNone)) as? [IOHIDElement]
        else {
            log("    elements: none readable")
            return
        }
        log("    elements: \(elements.count)")
        for element in elements {
            let page = Int(IOHIDElementGetUsagePage(element))
            let usage = Int(IOHIDElementGetUsage(element))
            let type = Int(IOHIDElementGetType(element).rawValue)
            let name = usageName(page: page, usage: usage)
            let label = name.isEmpty ? "" : " (\(name))"
            log("      \(elementTypeName(type)) page=\(hex(page)) \(usagePageName(page))"
                + " usage=\(hex(usage))\(label)"
                + " reportID=\(IOHIDElementGetReportID(element))"
                + " bits=\(IOHIDElementGetReportSize(element))x\(IOHIDElementGetReportCount(element))"
                + " logical=[\(IOHIDElementGetLogicalMin(element))...\(IOHIDElementGetLogicalMax(element))]")
        }
    }
}

// MARK: - GameController

final class GameControllerProbe {
    private var attached: Set<ObjectIdentifier> = []

    func start() {
        GCController.shouldMonitorBackgroundEvents = true

        NotificationCenter.default.addObserver(
            forName: .GCControllerDidConnect, object: nil, queue: .main
        ) { [weak self] note in
            if let controller = note.object as? GCController {
                self?.attach(controller)
            }
        }
        NotificationCenter.default.addObserver(
            forName: .GCControllerDidDisconnect, object: nil, queue: .main
        ) { [weak self] note in
            if let controller = note.object as? GCController {
                self?.attached.remove(ObjectIdentifier(controller))
                log("GC DISCONNECTED | \(controller.vendorName ?? "(no name)")")
            }
        }

        GCController.startWirelessControllerDiscovery(completionHandler: nil)

        let existing = GCController.controllers()
        log("GC controllers visible at launch: \(existing.count)")
        existing.forEach(attach)
    }

    private func attach(_ controller: GCController) {
        guard attached.insert(ObjectIdentifier(controller)).inserted else { return }

        log("GC CONNECTED | \(controller.vendorName ?? "(no name)")"
            + " category=\(controller.productCategory)"
            + " microGamepad=\(controller.microGamepad != nil)"
            + " extendedGamepad=\(controller.extendedGamepad != nil)")

        if let micro = controller.microGamepad {
            // Absolute values are what we want for a touch surface: the
            // position of the finger, not a virtual joystick offset.
            micro.reportsAbsoluteDpadValues = true
            micro.allowsRotation = false
        }

        let profile = controller.physicalInputProfile
        log("    elements: " + profile.elements.keys.sorted().joined(separator: ", "))

        profile.valueDidChangeHandler = { _, element in
            let name = element.localizedName ?? "(unnamed)"
            switch element {
            case let pad as GCControllerDirectionPad:
                log(String(format: "GC PAD    %@ | x=%+.4f y=%+.4f", name,
                           pad.xAxis.value, pad.yAxis.value))
            case let button as GCControllerButtonInput:
                log(String(format: "GC BUTTON %@ | pressed=%@ value=%.3f touched=%@", name,
                           button.isPressed ? "yes" : "no", button.value,
                           button.isTouched ? "yes" : "no"))
            case let axis as GCControllerAxisInput:
                log(String(format: "GC AXIS   %@ | value=%+.4f", name, axis.value))
            default:
                log("GC OTHER  \(name) | \(element)")
            }
        }
    }
}

// MARK: - Multitouch probe (private framework, discovery only)

struct MTPoint {
    var x: Float
    var y: Float
}

struct MTVector {
    var position: MTPoint
    var velocity: MTPoint
}

struct MTTouch {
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

typealias MTContactCallback = @convention(c) (
    UnsafeMutableRawPointer?, UnsafeMutableRawPointer?, Int32, Double, Int32) -> Int32
typealias MTCreateListFn = @convention(c) () -> UnsafeRawPointer?
typealias MTRegisterFn = @convention(c) (UnsafeRawPointer?, MTContactCallback) -> Void
typealias MTStartFn = @convention(c) (UnsafeRawPointer?, Int32) -> Int32
typealias MTIsBuiltInFn = @convention(c) (UnsafeRawPointer?) -> UInt8
typealias MTGetInt32Fn = @convention(c) (UnsafeRawPointer?, UnsafeMutablePointer<Int32>) -> Int32
typealias MTGetDimensionsFn = @convention(c) (
    UnsafeRawPointer?, UnsafeMutablePointer<Int32>, UnsafeMutablePointer<Int32>) -> Int32

var multitouchLabels: [UInt: String] = [:]

let multitouchCallback: MTContactCallback = { device, touches, count, _, frame in
    let key = UInt(bitPattern: device)
    var lines: [String] = []
    if let touches, count > 0 {
        let typed = touches.assumingMemoryBound(to: MTTouch.self)
        for index in 0..<Int(count) {
            let touch = typed[index]
            lines.append(String(
                format: "id=%d state=%d norm=(%.4f, %.4f) mm=(%.2f, %.2f) size=%.3f",
                touch.identifier, touch.state,
                touch.normalized.position.x, touch.normalized.position.y,
                touch.absolute.position.x, touch.absolute.position.y, touch.size))
        }
    }
    DispatchQueue.main.async {
        let label = multitouchLabels[key] ?? "unknown"
        if lines.isEmpty {
            log("MT FRAME \(label) frame=\(frame) touches=0")
        }
        for line in lines {
            log("MT TOUCH \(label) frame=\(frame) \(line)")
        }
    }
    return 0
}

final class MultitouchProbe {
    private let library = dlopen(
        "/System/Library/PrivateFrameworks/MultitouchSupport.framework/MultitouchSupport", RTLD_NOW)
    private var timer: Timer?
    private var lists: [CFArray] = []

    private func symbol<T>(_ name: String, as type: T.Type) -> T? {
        guard let library, let pointer = dlsym(library, name) else { return nil }
        return unsafeBitCast(pointer, to: type)
    }

    func start() {
        guard library != nil else {
            log("MT: MultitouchSupport could not be loaded.")
            return
        }
        scan()
        timer = Timer.scheduledTimer(withTimeInterval: 3, repeats: true) { [weak self] _ in
            self?.scan()
        }
    }

    private func scan() {
        guard let createList = symbol("MTDeviceCreateList", as: MTCreateListFn.self),
              let register = symbol("MTRegisterContactFrameCallback", as: MTRegisterFn.self),
              let startDevice = symbol("MTDeviceStart", as: MTStartFn.self) else {
            if multitouchLabels.isEmpty { log("MT: required symbols are missing.") }
            timer?.invalidate()
            return
        }
        guard let raw = createList() else { return }
        let list = Unmanaged<CFArray>.fromOpaque(raw).takeRetainedValue()
        var foundNew = false
        for index in 0..<CFArrayGetCount(list) {
            guard let device = CFArrayGetValueAtIndex(list, index) else { continue }
            let key = UInt(bitPattern: device)
            guard multitouchLabels[key] == nil else { continue }
            foundNew = true

            var builtIn = "?"
            if let isBuiltIn = symbol("MTDeviceIsBuiltIn", as: MTIsBuiltInFn.self) {
                builtIn = isBuiltIn(device) != 0 ? "yes" : "no"
            }
            var family: Int32 = -1
            if let getFamily = symbol("MTDeviceGetFamilyID", as: MTGetInt32Fn.self) {
                _ = getFamily(device, &family)
            }
            var width: Int32 = -1
            var height: Int32 = -1
            if let getSize = symbol("MTDeviceGetSensorSurfaceDimensions", as: MTGetDimensionsFn.self) {
                _ = getSize(device, &width, &height)
            }
            let label = "dev\(multitouchLabels.count)(family=\(family) builtIn=\(builtIn))"
            multitouchLabels[key] = label
            log("MT DEVICE \(label) surface=\(width)x\(height) (hundredths of mm)")
            register(device, multitouchCallback)
            let result = startDevice(device, 0)
            log("MT DEVICE \(label) started, result=\(result)")
        }
        if foundNew { lists.append(list) }
    }
}

// MARK: - Main

let listenToEverything = CommandLine.arguments.contains("--all")

log("RemoteDiscovery started. Log file: \(Log.shared.path)")
log("macOS \(ProcessInfo.processInfo.operatingSystemVersionString)")
log(listenToEverything
    ? "Mode: listening to EVERY HID device."
    : "Mode: listening to likely remotes. Run with --all if your remote shows up as skipped.")
print("""

  What to do, in this order. Pause about two seconds between steps.
  Type a note and press Return to drop a marker before each one.

    1. Rest a finger on the clickpad without moving, then lift.
    2. Swipe slowly left to right, then top to bottom.
    3. Circle a finger around the outer ring, twice clockwise.
    4. Press the clickpad center. Then press and hold for two seconds.
    5. Press the ring edges: up, down, left, right.
    6. Back, TV/Home, Play/Pause, Mute, Volume Up, Volume Down.
    7. Siri/mic button (side). Tap it, then hold it.
    8. Power button (top right).

  Press Ctrl+C when you're done, then send discovery-log.txt back.

""")

let application = NSApplication.shared
application.setActivationPolicy(.accessory)

let hidProbe = HIDProbe(listenToEverything: listenToEverything)
hidProbe.start()

let gameControllerProbe = GameControllerProbe()
gameControllerProbe.start()

let multitouchProbe = MultitouchProbe()
multitouchProbe.start()

FileHandle.standardInput.readabilityHandler = { handle in
    let data = handle.availableData
    guard !data.isEmpty, let text = String(data: data, encoding: .utf8) else {
        handle.readabilityHandler = nil
        return
    }
    let note = text.trimmingCharacters(in: .whitespacesAndNewlines)
    DispatchQueue.main.async {
        log("======== MARK: \(note.isEmpty ? "(blank)" : note) ========")
    }
}

application.run()
