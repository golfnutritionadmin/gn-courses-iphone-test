// swift-tools-version: 5.10
import PackageDescription
import AppleProductTypes
import Foundation

let packageDirectory = URL(fileURLWithPath: #filePath).deletingLastPathComponent()
let exPuttFrameworkPath = packageDirectory.appendingPathComponent("GNExPutt.xcframework").path
let includesExPutt = FileManager.default.fileExists(atPath: exPuttFrameworkPath)

var appCapabilities: [ProductSetting.IOSAppInfo.Capability] = [
    .bluetoothAlways(purposeString: "GN Golf Bridge gebruikt Bluetooth om verbinding te maken met je Garmin Approach R10 en slagen te ontvangen.")
]
var appTargets: [Target] = []
var appDependencies: [Target.Dependency] = [
    .product(name: "R10Kit", package: "unofficial-r10-ios-sdk")
]

if includesExPutt {
    appTargets.append(.binaryTarget(name: "GNExPutt", path: "GNExPutt.xcframework"))
    appDependencies.append(.target(name: "GNExPutt"))
    appCapabilities.append(
        .localNetwork(purposeString: "GN Golf Bridge zoekt op je lokale wifi-netwerk naar de ExPutt RG en ontvangt puttmetingen.")
    )
}

appTargets.append(
    .executableTarget(
        name: "GNCoursesApp",
        dependencies: appDependencies,
        path: "Sources",
        resources: [.process("Resources")]
    )
)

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
            capabilities: appCapabilities
        )
    ],
    dependencies: [
        .package(url: "https://github.com/OSSGolf/unofficial-r10-ios-sdk", revision: "c89c89b1d8fc55129bc56f7dd0c6809dc1f1ec33")
    ],
    targets: appTargets
)
