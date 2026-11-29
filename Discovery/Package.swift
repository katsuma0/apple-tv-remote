// swift-tools-version:5.9
import PackageDescription

let package = Package(
    name: "RemoteDiscovery",
    platforms: [.macOS(.v13)],
    targets: [
        .executableTarget(
            name: "RemoteDiscovery",
            path: "Sources/RemoteDiscovery",
            linkerSettings: [
                .linkedFramework("IOKit"),
                .linkedFramework("GameController"),
                .linkedFramework("AppKit"),
            ]
        )
    ]
)
