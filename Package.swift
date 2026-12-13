// swift-tools-version: 6.4
import PackageDescription

let package = Package(
  name: "swift-tui-effects",
  platforms: [.macOS(.v15), .iOS(.v18)],
  products: [
    .library(name: "SwiftTUIEffects", targets: ["SwiftTUIEffects"]),
    .executable(name: "effect-gallery", targets: ["EffectGallery"]),
  ],
  dependencies: [
    .package(url: "https://github.com/SwiftTUI/swift-tui.git", branch: "1.0.0-dev"),
    .package(url: "https://github.com/swiftlang/swift-docc-plugin.git", from: "1.5.0"),
  ],
  targets: [
    .target(
      name: "SwiftTUIEffects",
      dependencies: [.product(name: "SwiftTUIViews", package: "swift-tui")]),
    .executableTarget(
      name: "EffectGallery",
      dependencies: ["SwiftTUIEffects", .product(name: "SwiftTUI", package: "swift-tui")]),
    .testTarget(
      name: "SwiftTUIEffectsTests",
      dependencies: [
        "SwiftTUIEffects", "EffectGallery",
        .product(name: "SwiftTUI", package: "swift-tui"),
        .product(name: "SwiftTUITestSupport", package: "swift-tui"),
      ]),
  ]
)
