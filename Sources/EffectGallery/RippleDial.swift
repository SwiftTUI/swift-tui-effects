import Foundation
import SwiftTUIEffects

extension RippleConfiguration {
  fileprivate var seconds: Double {
    get { duration.totalSeconds }
    set { duration = .seconds(newValue) }
  }
}

@MainActor
struct RippleDial {
  let name: String
  private let key: WritableKeyPath<RippleConfiguration, Double>
  private let range: ClosedRange<Double>
  private let step: Double

  private init(
    _ name: String, _ key: WritableKeyPath<RippleConfiguration, Double>,
    _ range: ClosedRange<Double>, _ step: Double
  ) {
    self.name = name
    self.key = key
    self.range = range
    self.step = step
  }

  static let all = [
    Self("Amplitude", \.amplitude, 0...8, 0.1),
    Self("Wavelength", \.wavelength, 2...64, 0.5),
    Self("Wake", \.wake, 0.15...4, 0.1),
    Self("Dispersion", \.dispersion, 0...1, 0.02),
    Self("Damping", \.damping, 0...4, 0.025),
    Self("Depth", \.depth, 0...64, 1),
    Self("Specular", \.specular, 0...1, 0.05),
    Self("Roughness", \.roughness, 0.05...1, 0.025),
    Self("Shading", \.shading, 0...1, 0.05),
    Self("Azimuth °", \.lightAzimuth, 0...360, 5),
    Self("Elevation °", \.lightElevation, 0...90, 5),
    Self("Light red", \.lightColor.red, 0...1, 0.05),
    Self("Light green", \.lightColor.green, 0...1, 0.05),
    Self("Light blue", \.lightColor.blue, 0...1, 0.05),
    Self("Origin X", \.origin.x, 0...1, 0.05),
    Self("Origin Y", \.origin.y, 0...1, 0.05),
    Self("Duration s", \.seconds, 0.15...6, 0.1),
  ]

  func value(in water: RippleConfiguration) -> String {
    water[keyPath: key].formatted(.number.precision(.fractionLength(0...3)))
  }

  func adjust(_ water: inout RippleConfiguration, by steps: Int) {
    water[keyPath: key] = min(
      range.upperBound, max(range.lowerBound, water[keyPath: key] + Double(steps) * step))
  }
}
