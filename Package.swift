// swift-tools-version: 6.2
import PackageDescription

let package = Package(
    name: "Carbon",
    platforms: [.macOS(.v26)],
    products: [.executable(name: "Carbon", targets: ["CarbonApp"])],
    dependencies: [.package(url: "https://github.com/mstallone/menuhub", exact: "0.5.4")],
    targets: [
        // Not "Carbon": the module would shadow Apple's Carbon framework, which the hot keys import.
        .executableTarget(
            name: "CarbonApp",
            dependencies: [
                .product(name: "MenuHub", package: "menuhub"),
                .product(name: "MenuHubSparkle", package: "menuhub"),
            ],
            path: "Sources/Carbon",
            swiftSettings: [.swiftLanguageMode(.v6)],
            linkerSettings: [
                .linkedFramework("Carbon"),
                .linkedFramework("ServiceManagement"),
            ]
        ),
        .testTarget(name: "CarbonTests", dependencies: ["CarbonApp"], swiftSettings: [.swiftLanguageMode(.v6)]),
    ]
)
