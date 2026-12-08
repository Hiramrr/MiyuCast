// swift-tools-version:5.10
import PackageDescription
import Foundation

// El núcleo en Rust (core-rs) se compila con `cargo build --release` (build.sh lo hace)
// y se enlaza como librería estática.
let root = URL(fileURLWithPath: #filePath).deletingLastPathComponent().path
let rustLib = root + "/core-rs/target/release"

let package = Package(
    name: "MiyuCast",
    platforms: [.macOS(.v13)],
    targets: [
        .systemLibrary(name: "CMiyuCore", path: "core-rs/include"),
        .executableTarget(
            name: "MiyuCast",
            dependencies: ["CMiyuCore"],
            path: "Sources/MiyuCast",
            swiftSettings: [.unsafeFlags(["-Ounchecked", "-wmo"], .when(configuration: .release))],
            linkerSettings: [
                .unsafeFlags(["-L", rustLib]),
                .linkedFramework("AppKit"),
                .linkedFramework("Carbon"),
                .linkedFramework("CoreServices"),
                .linkedFramework("ServiceManagement"),
            ]
        )
    ]
)
