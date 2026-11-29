/// A single pressure pulse on a water surface viewed from above.
/// Distances use the physical width of a terminal column on both axes.
/// Rendering clamps finite numeric inputs to their supported ranges and substitutes
/// the corresponding default for a nonfinite input.
public struct RippleConfiguration: Equatable, Sendable {
  /// Height at launch in column widths. Zero gives a flat surface.
  public var amplitude: Double
  /// Distance between successive crests in column widths.
  public var wavelength: Double
  /// Width of the trailing wave envelope in wavelengths. Higher values leave more rings.
  public var wake: Double
  /// Rest-to-rest time for triggered playback. Fixed progress is independent of duration.
  public var duration: Duration

  public init(
    amplitude: Double = 1.1, wavelength: Double = 8, wake: Double = 0.85,
    duration: Duration = .milliseconds(1650)
  ) {
    self.amplitude = amplitude
    self.wavelength = wavelength
    self.wake = wake
    self.duration = duration
  }

  var playbackDuration: Duration { max(.milliseconds(1), duration) }

  var resolved: Self {
    var result = self
    result.amplitude = bounded(\.amplitude, 0...8)
    result.wavelength = bounded(\.wavelength, 2...64)
    result.wake = bounded(\.wake, 0.15...4)
    return result
  }

  private func bounded(_ key: KeyPath<Self, Double>, _ range: ClosedRange<Double>) -> Double {
    let value = self[keyPath: key]
    return value.isFinite
      ? min(range.upperBound, max(range.lowerBound, value)) : Self()[keyPath: key]
  }
}
