// swift-tools-version: 5.10
import PackageDescription

let package = Package(
    name: "WindowOrganizer",
    platforms: [
        .macOS(.v13)
    ],
    products: [
        .executable(
            name: "WindowOrganizerApp",
            targets: ["WindowOrganizerApp"]
        )
    ],
    targets: [
        .executableTarget(
            name: "WindowOrganizerApp"
        ),
        .testTarget(
            name: "WindowOrganizerAppTests",
            dependencies: ["WindowOrganizerApp"]
        )
    ]
)
