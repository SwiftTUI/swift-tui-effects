// swift-tools-version: 6.4
import PackageDescription

let package = Package(
  name: "swift-tui-effects",
  platforms: [.macOS(.v15), .iOS(.v18)],
  products: [
    .library(name: "SwiftTUIEffects", targets: ["SwiftTUIEffects"])
  ],
  dependencies: [
    .package(url: "https://github.com/SwiftTUI/swift-tui-core.git", exact: "1.0.0-alpha.12"),
    .package(url: "https://github.com/swiftlang/swift-docc-plugin.git", from: "1.5.0"),
  ],
  targets: [
    .target(
      name: "SwiftTUIEffects",
      dependencies: [.product(name: "SwiftTUIViews", package: "swift-tui-core")]),
    .testTarget(
      name: "SwiftTUIEffectsTests",
      dependencies: [
        "SwiftTUIEffects",
        .product(name: "SwiftTUIRuntime", package: "swift-tui-core"),
        .product(name: "SwiftTUITestSupport", package: "swift-tui-core"),
      ]),
  ]
)
