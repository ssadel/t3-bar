// swift-tools-version: 5.10
import PackageDescription

let package = Package(
    name: "T3Bar",
    platforms: [
        .macOS(.v14)
    ],
    products: [
        .executable(name: "T3Bar", targets: ["T3Bar"])
    ],
    targets: [
        .executableTarget(
            name: "T3Bar",
            path: "Sources/T3Bar",
            linkerSettings: [
                .linkedLibrary("sqlite3")
            ]
        ),
        .testTarget(
            name: "T3BarTests",
            dependencies: ["T3Bar"],
            path: "Tests/T3BarTests"
        )
    ]
)
