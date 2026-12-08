// swift-tools-version:5.10
import PackageDescription

let package = Package(
    name: "MiyuCast",
    platforms: [.macOS(.v13)],
    targets: [
        .executableTarget(
            name: "MiyuCast",
            path: "Sources/MiyuCast",
            swiftSettings: [.unsafeFlags(["-Ounchecked", "-wmo"], .when(configuration: .release))],
            linkerSettings: [
                .linkedFramework("AppKit"),
                .linkedFramework("Carbon"),
                .linkedFramework("CoreServices"),
                .linkedFramework("ServiceManagement"),
            ]
        )
    ]
)
