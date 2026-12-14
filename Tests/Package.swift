// swift-tools-version: 6.2

import PackageDescription

let package = Package(
    name: "AppleTests",
    platforms: [.macOS(.v13)],
    products: [
        .executable(name: "t_apple", targets: ["AppleTestFlows"]),
        .executable(name: "numberstest", targets: ["AppleNumbersTestFlows"]),
    ],
    dependencies: [
        .package(url: "https://github.com/swift-tooling/TestFlows.git", branch: "master"),
        .package(path: ".."),
        .package(url: "https://github.com/weichsel/ZIPFoundation.git", exact: "0.9.20"),
    ],
    targets: [
        .executableTarget(
            name: "AppleTestFlows",
            dependencies: [
                .product(name: "AppleTime", package: "Apple"),
                .product(name: "TestFlows", package: "TestFlows"),
            ]
        ),

        .executableTarget(
            name: "AppleNumbersTestFlows",
            dependencies: [
                .product(name: "AppleNumbers", package: "Apple"),
                .product(name: "TestFlows", package: "TestFlows"),
                .product(name: "ZIPFoundation", package: "ZIPFoundation"),
            ]
        ),
    ],
    swiftLanguageModes: [.v6]
)

for target in package.targets {
    switch target.type {
    case .regular, .executable, .test, .macro:
        var settings = target.swiftSettings ?? []
        settings.append(.treatAllWarnings(as: .error))
        settings.append(.unsafeFlags(["-continue-building-after-errors"]))
        target.swiftSettings = settings
    case .plugin, .system, .binary:
        break
    @unknown default:
        break
    }
}
