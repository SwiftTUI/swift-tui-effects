public import SwiftTUIViews

/// A single pressure pulse on a water surface viewed from above.
/// Distances use the physical width of a terminal column on both axes.
/// Rendering clamps finite numeric inputs to their supported ranges and substitutes
/// the corresponding default for a nonfinite input.
public struct RippleConfiguration: Equatable, Sendable {
  /// Impact position within the view, measured from its upper-left corner.
  public var origin: UnitPoint = .center
  /// Rest-to-rest time for triggered playback. Fixed progress is independent of duration.
  public var duration: Duration = .milliseconds(1650)
  /// Height at launch in column widths. Zero gives a flat surface.
  public var amplitude = 1.1
  /// Distance between successive crests in column widths.
  public var wavelength = 9.0
  /// Width of the trailing wave envelope in wavelengths. Higher values leave more rings.
  public var wake = 0.95
  /// Fraction by which individual crests outrun the wave envelope.
  public var dispersion = 0.16
  /// Additional exponential amplitude loss per wavelength traveled.
  public var damping = 0.075
  /// Apparent depth of the subject below the water in column widths. Zero disables refraction.
  public var depth = 11.0
  /// Direction toward the light, clockwise from screen right in degrees.
  public var lightAzimuth = 225.0
  /// Angle of the light above the water plane in degrees.
  public var lightElevation = 48.0
  /// Strength of broad directional shading on the two faces of each crest.
  public var shading = 0.21
  /// Strength of the reflected light on slopes facing the viewer.
  public var specular = 0.76
  /// Width of the reflected highlight. A smoother surface produces a tighter glint.
  public var roughness = 0.17
  /// Color of the incident light shared by the broad illumination and specular reflection.
  public var lightColor = Color(hexRGB: 0xe2f7ff)

  public init() {}

  var playbackDuration: Duration { max(.milliseconds(1), duration) }

  // Bound the optical reads even for a near-vertical face. The extra cell is the
  // bilinear footprint. One row is at least a quarter of a column in the model.
  static let minimumAspect = 0.25
  private var waterDepth: Double { bounded(\.depth, 0...64) }
  var sampleOffset: CellSampleOffset {
    guard waterDepth > 0 else { return .zero }
    return .cells(
      x: Int(waterDepth.rounded(.up)) + 1,
      y: Int((waterDepth / Self.minimumAspect).rounded(.up)) + 1)
  }

  var resolved: Self {
    var result = self
    result.origin.x = bounded(\.origin.x, 0...1)
    result.origin.y = bounded(\.origin.y, 0...1)
    result.amplitude = bounded(\.amplitude, 0...8)
    result.wavelength = bounded(\.wavelength, 2...64)
    result.wake = bounded(\.wake, 0.15...4)
    result.damping = bounded(\.damping, 0...4)
    result.dispersion = bounded(\.dispersion, 0...1)
    result.depth = waterDepth
    result.lightAzimuth =
      lightAzimuth.isFinite
      ? lightAzimuth.truncatingRemainder(dividingBy: 360) : Self().lightAzimuth
    result.lightElevation = bounded(\.lightElevation, 0...90)
    result.shading = bounded(\.shading, 0...1)
    result.specular = bounded(\.specular, 0...1)
    result.roughness = bounded(\.roughness, 0.05...1)
    return result
  }

  private func bounded(_ key: KeyPath<Self, Double>, _ range: ClosedRange<Double>) -> Double {
    let value = self[keyPath: key]
    return value.isFinite
      ? min(range.upperBound, max(range.lowerBound, value)) : Self()[keyPath: key]
  }
}
