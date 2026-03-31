// swift-tools-version: 6.2
import PackageDescription

let package = Package(
    name: "MacOS",
    defaultLocalization: "en",
    platforms: [
        .macOS(.v26),
    ],
    products: [
        .executable(name: "MacOS", targets: ["MacOS"]),
    ],
    targets: [
        .executableTarget(
            name: "MacOS",
            exclude: ["Resources/Info.plist"],
            linkerSettings: [
                .unsafeFlags([
                    "-Xlinker", "-sectcreate",
                    "-Xlinker", "__TEXT",
                    "-Xlinker", "__info_plist",
                    "-Xlinker", "Sources/MacOS/Resources/Info.plist",
                ]),
            ]
        ),
    ],
    swiftLanguageModes: [.v5]
)
