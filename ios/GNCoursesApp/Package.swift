// swift-tools-version: 5.10
import PackageDescription
import AppleProductTypes

let package = Package(
    name: "GNCoursesApp",
    platforms: [.iOS("17.0")],
    products: [
        .iOSApplication(
            name: "GN Courses",
            targets: ["GNCoursesApp"],
            bundleIdentifier: "nl.golfnutrition.gncourses",
            displayVersion: "0.1.0",
            bundleVersion: "1",
            appIcon: .placeholder(icon: .running),
            accentColor: .presetColor(.green),
            supportedDeviceFamilies: [.pad, .phone],
            supportedInterfaceOrientations: [.portrait, .landscapeLeft, .landscapeRight],
            capabilities: [
                .bluetoothAlways(purposeString: "GN Courses gebruikt Bluetooth om verbinding te maken met je Garmin Approach R10 en slagen te ontvangen.")
            ]
        )
    ],
    dependencies: [
        .package(url: "https://github.com/OSSGolf/unofficial-r10-ios-sdk", branch: "main")
    ],
    targets: [
        .executableTarget(
            name: "GNCoursesApp",
            dependencies: [.product(name: "R10Kit", package: "unofficial-r10-ios-sdk")],
            path: "Sources",
            resources: [.process("Resources")]
        )
    ]
)
