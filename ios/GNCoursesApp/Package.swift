// swift-tools-version: 5.10
import PackageDescription
import AppleProductTypes

let package = Package(
    name: "GNGolfBridge",
    platforms: [.iOS("17.0")],
    products: [
        .iOSApplication(
            name: "GN Golf Bridge",
            targets: ["GNCoursesApp"],
            bundleIdentifier: "nl.golfnutrition.gngolfbridge",
            displayVersion: "0.2.0",
            bundleVersion: "1",
            appIcon: .placeholder(icon: .running),
            accentColor: .presetColor(.green),
            supportedDeviceFamilies: [.pad, .phone],
            supportedInterfaceOrientations: [.portrait, .landscapeLeft, .landscapeRight],
            capabilities: [
                .bluetoothAlways(purposeString: "GN Golf Bridge gebruikt Bluetooth om verbinding te maken met je Garmin Approach R10 en slagen te ontvangen.")
            ]
        )
    ],
    dependencies: [
        .package(url: "https://github.com/OSSGolf/unofficial-r10-ios-sdk", revision: "c89c89b1d8fc55129bc56f7dd0c6809dc1f1ec33")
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
