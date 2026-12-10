// swift-tools-version:5.10
import Foundation
import PackageDescription

// MiyuCore  — search core (fuzzy matching, index, ranking, frecency, calculator). Foundation only.
// MiyuCast  — the macOS app (AppKit UI, app scanning, Spotlight, hotkey, menu bar).
// CMiyuCore — C API of the Rust port in core-rs/, only used by `MiyuCast --bench-core`.
//             build.sh runs `cargo build --release` first.
let root = URL(fileURLWithPath: #filePath).deletingLastPathComponent().path
let rustLib = root + "/core-rs/target/release"
let fast: [SwiftSetting] = [.unsafeFlags(["-Ounchecked", "-wmo"], .when(configuration: .release))]

let package = Package(
    name: "MiyuCast",
    platforms: [.macOS(.v13)],
    targets: [
        .target(name: "MiyuCore", path: "Sources/MiyuCore", swiftSettings: fast),
        .systemLibrary(name: "CMiyuCore", path: "core-rs/include"),
        .executableTarget(
            name: "MiyuCast",
            dependencies: ["MiyuCore", "CMiyuCore"],
            path: "Sources/MiyuCast",
            swiftSettings: fast,
            linkerSettings: [
                .unsafeFlags(["-L", rustLib]),
                .linkedFramework("AppKit"),
                .linkedFramework("Carbon"),
                .linkedFramework("CoreServices"),
                .linkedFramework("ServiceManagement"),
                .linkedLibrary("sqlite3"),
            ]
        ),
        .testTarget(name: "MiyuCoreTests", dependencies: ["MiyuCore"], path: "Tests/MiyuCoreTests"),
    ]
)
