// swift-tools-version: 6.0
import PackageDescription

let package = Package(
    name: "ScoutModules",
    platforms: [.iOS(.v17)],
    products: [
        .library(name: "ScoutDomain", targets: ["ScoutDomain"]),
        .library(name: "ScoutData", targets: ["ScoutData"]),
        .library(name: "ScoutDesignSystem", targets: ["ScoutDesignSystem"]),
        .library(name: "ScoutFeatures", targets: ["ScoutFeatures"])
    ],
    dependencies: [.package(url: "https://github.com/supabase/supabase-swift.git", exact: "2.55.8")],
    targets: [
        .target(name: "ScoutDomain", path: "Core/Domain"),
        .target(name: "ScoutData", dependencies: ["ScoutDomain", .product(name: "Auth", package: "supabase-swift"), .product(name: "Realtime", package: "supabase-swift")], path: "Core/Data"),
        .target(name: "ScoutDesignSystem", path: "Core/DesignSystem", exclude: ["README.md"], resources: [.process("Resources")]),
        .target(name: "ScoutFeatures", dependencies: ["ScoutDomain", "ScoutDesignSystem"], path: "Features")
    ]
)
