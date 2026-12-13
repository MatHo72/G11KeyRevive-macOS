// swift-tools-version:5.9
import PackageDescription

let package = Package(
    name: "G11KeyRevive",
    platforms: [.macOS(.v13)],
    targets: [
        // Protokoll, config och motor – delas av kommandoraden och appen.
        .target(
            name: "G11Core",
            linkerSettings: [
                .linkedFramework("IOKit"),
                .linkedFramework("CoreGraphics"),
                .linkedFramework("AppKit"),
            ]
        ),
        .executableTarget(
            name: "g11ctl",
            dependencies: ["G11Core"],
            path: "Sources/g11ctl"
        ),
        // Menyradsappen. Paketeras till G11 KeyRevive.app av scripts/build-app.sh.
        .executableTarget(
            name: "G11KeyRevive",
            dependencies: ["G11Core"],
            linkerSettings: [
                .linkedFramework("Carbon"),
                .linkedFramework("ServiceManagement"),
            ]
        ),
        .testTarget(name: "G11CoreTests", dependencies: ["G11Core"]),
    ]
)
