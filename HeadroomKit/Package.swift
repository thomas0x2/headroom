// swift-tools-version: 6.0
import PackageDescription

let package = Package(
    name: "HeadroomKit",
    platforms: [.iOS(.v18), .macOS(.v15)],
    products: [.library(name: "HeadroomKit", targets: ["HeadroomKit"])],
    targets: [
        .target(name: "HeadroomKit"),
        .testTarget(name: "HeadroomKitTests", dependencies: ["HeadroomKit"]),
    ]
)
