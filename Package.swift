// swift-tools-version:5.9
import PackageDescription

let package = Package(
    name: "GeoClusteringSDK",
    platforms: [.iOS(.v16), .macOS(.v13)],
    products: [
        .library(name: "GeoClusteringSDK", targets: ["GeoClusteringSDK"])
    ],
    targets: [
        .target(
            name: "GeoClusteringSDK",
            dependencies: ["KDTreeInternal"],
            resources: [.process("Resources")]
        ),
        .target(
            name: "KDTreeInternal",
            path: "Dependencies/KDTree"
        )
    ]
)
