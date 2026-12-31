// swift-tools-version: 6.4
import PackageDescription

let package = Package(
  name: "EffectGallery",
  platforms: [.macOS(.v15), .iOS(.v18)],
  products: [.executable(name: "effect-gallery", targets: ["EffectGallery"])],
  dependencies: [
    .package(name: "swift-tui-effects", path: ".."),
    .package(url: "https://github.com/SwiftTUI/swift-tui.git", exact: "1.0.0-alpha.11"),
    .package(url: "https://github.com/SwiftTUI/swift-tui-core.git", exact: "1.0.0-alpha.12"),
  ],
  targets: [
    .executableTarget(
      name: "EffectGallery",
      dependencies: [
        .product(name: "SwiftTUIEffects", package: "swift-tui-effects"),
        .product(name: "SwiftTUI", package: "swift-tui"),
      ]),
    .testTarget(
      name: "EffectGalleryTests",
      dependencies: [
        "EffectGallery",
        .product(name: "SwiftTUIEffects", package: "swift-tui-effects"),
        .product(name: "SwiftTUI", package: "swift-tui"),
        .product(name: "SwiftTUITestSupport", package: "swift-tui-core"),
      ]),
  ]
)
