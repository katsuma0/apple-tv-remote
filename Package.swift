// swift-tools-version:5.9
// This package exists so the pure logic can be built and tested with
// `swift test`, including on Linux. The app itself is built from
// RemotePointer.xcodeproj.
import PackageDescription

let package = Package(
    name: "RemoteCore",
    platforms: [.macOS(.v14)],
    targets: [
        .target(name: "RemoteCore", path: "RemotePointer/Core"),
        .testTarget(name: "RemoteCoreTests", dependencies: ["RemoteCore"], path: "RemotePointerTests"),
    ]
)
