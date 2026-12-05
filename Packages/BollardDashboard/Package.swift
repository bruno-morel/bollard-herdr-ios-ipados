// swift-tools-version: 6.0
import PackageDescription

let package = Package(
    name: "BollardDashboard",
    platforms: [.iOS(.v18), .macOS(.v15)],
    products: [.library(name: "BollardDashboard", targets: ["BollardDashboard"])],
    targets: [
        .target(name: "BollardDashboard"),
        .testTarget(name: "BollardDashboardTests", dependencies: ["BollardDashboard"])
    ]
)
