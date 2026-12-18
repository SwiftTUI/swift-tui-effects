public import SwiftTUIViews

/// Shared by live triggers and the gallery's externally controlled clock.
@_spi(Gallery) public struct RippleTimeline {
  private struct Drop {
    let settings: RippleConfiguration
    let origin: UnitPoint
    let start: MonotonicInstant
    var end: MonotonicInstant { start.advanced(by: settings.playbackDuration) }
  }

  private var drops: [Drop] = []
  @_spi(Gallery) public init() {}

  @_spi(Gallery) public var isEmpty: Bool { drops.isEmpty }
  @_spi(Gallery) public var count: Int { drops.count }
  private var start: MonotonicInstant { drops.first?.start ?? .zero }
  @_spi(Gallery) public var duration: Duration {
    start.duration(to: drops.lazy.map(\.end).max() ?? start)
  }

  @_spi(Gallery) public func instant(at position: Double) -> MonotonicInstant {
    start.advanced(by: duration * position)
  }

  @_spi(Gallery) public func position(at instant: MonotonicInstant) -> Double {
    guard !isEmpty else { return 0 }
    return start.duration(to: instant).totalSeconds / duration.totalSeconds
  }

  // Key cleanup by deadline so expirations on consecutive ticks are both observed.
  func expiration(at instant: MonotonicInstant, includingActive: Bool) -> MonotonicInstant? {
    drops.first { includingActive || $0.end <= instant }?.end
  }

  mutating func removeExpired(at instant: MonotonicInstant) {
    drops.removeAll { $0.end <= instant }
  }

  @_spi(Gallery) public mutating func launch(
    _ settings: RippleConfiguration = .init(), origin: UnitPoint = .center,
    at instant: MonotonicInstant
  ) {
    removeExpired(at: instant)
    drops.append(Drop(settings: settings, origin: origin, start: instant))
  }

  func waves(at instant: MonotonicInstant, curve: (Double) -> Double = { $0 }) -> [RippleWave] {
    drops.compactMap { drop in
      guard drop.start < instant, instant < drop.end else { return nil }
      let position =
        drop.start.duration(to: instant).totalSeconds / drop.settings.playbackDuration.totalSeconds
      return RippleWave(drop.settings, origin: drop.origin, progress: curve(position))
    }
  }

  /// Draws a gallery sample. Before the first launch the scrubber inspects one drop.
  @MainActor
  @_spi(Gallery) public func frame(
    for view: some View, position: Double,
    curve: (Double) -> Double
  ) -> some View {
    let samples =
      position.isFinite && !isEmpty ? waves(at: instant(at: position), curve: curve) : nil
    let phase = position.isFinite ? curve(position) : 0
    return EnvironmentReader(\.accessibilityReduceMotion) { reduced in
      FeedbackEffect.ripple.frame(
        for: view, progress: phase,
        enabled: !reduced && position.isFinite, waves: samples)
    }
  }
}
