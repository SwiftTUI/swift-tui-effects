public import SwiftTUIViews

/// A one-shot effect played on a mounted view when a value changes.
public enum FeedbackEffect: Equatable, Sendable {
  /// The view jumps upward, lands, and bounces once before settling.
  case jump
  /// The view shakes from side to side and settles back into place.
  case shake
  /// A diagonal band of light travels across the painted glyphs.
  case shine
  /// A fountain of seeded Braille sparks bursts around the subject.
  case sparkBurst(seed: UInt64 = 1)
  /// A pressure pulse refracts the subject and reflects light off its moving slopes.
  case ripple(RippleConfiguration)
  /// A centered ripple with the default wave, water depth and lighting.
  public static var ripple: Self { .ripple(RippleConfiguration()) }
  /// Colored copies of the subject briefly separate and reunite.
  case chromaticEcho
  /// The subject squashes and springs back into shape.
  case jelly
  /// Concentric rings radiate around the subject.
  case focusRings

  @_spi(Gallery) public var duration: Duration {
    switch self {
    case .jump: .milliseconds(750)
    case .shake: .milliseconds(600)
    case .shine: .milliseconds(700)
    case .sparkBurst: .milliseconds(900)
    case .ripple(let configuration): configuration.playbackDuration
    case .chromaticEcho: .milliseconds(600)
    case .jelly: .milliseconds(850)
    case .focusRings: .milliseconds(950)
    }
  }

  private var sampleOffset: CellSampleOffset {
    switch self {
    case .jump: .cells(x: 0, y: FeedbackTranslation.jumpHeight)
    case .shake: .cells(x: FeedbackTranslation.shakeWidth, y: 0)
    case .shine, .sparkBurst, .focusRings: .zero
    case .chromaticEcho: .cells(x: ChromaticEcho.horizontalReach, y: 1)
    case .jelly: .cells(x: 4, y: 2)
    case .ripple: WaterRipple.sampleOffset
    }
  }

  @MainActor
  func frame(for view: some View, progress: Double, enabled: Bool, waves: [RippleWave]? = nil)
    -> some View
  {
    let sample = progress.isFinite ? min(1, max(0, progress)) : 0
    return view.layerEffect(
      shader(at: sample, waves: waves), maxSampleOffset: sampleOffset,
      isEnabled: enabled && (waves.map { !$0.isEmpty } ?? (sample > 0 && sample < 1)))
  }
}

/// A repeating visual effect for a mounted view.
public enum AmbientEffect: Equatable, Sendable {
  /// Drifting ribbons of auroral light pass through the view.
  case aurora
  /// A rotating radar sweep leaves a fading phosphor trail.
  case radar
  /// A moving caustic pattern refracts the lower paint behind the subject.
  case caustics
  /// Rising pockets of hot air bend the columns of the subject.
  case heatHaze
  /// A scanning beam lights a CRT-style phosphor screen.
  case phosphor
  /// Drifting stars join into a network of fine Braille lines behind the labels.
  case constellation(seed: UInt64 = 1)
  /// Seeded rain streaks move across the subject.
  case rain(seed: UInt64 = 1)
  /// Seeded tongues of flame rise through the subject.
  case fire(seed: UInt64 = 1)
  /// A moving halftone screen breaks the subject into dots.
  case halftone

  @_spi(Gallery) public var period: Duration {
    switch self {
    case .aurora: .seconds(6)
    case .radar: .seconds(3)
    case .caustics: .seconds(5)
    case .heatHaze: .seconds(4)
    case .phosphor: .seconds(3)
    case .constellation: .seconds(12)
    case .rain: .seconds(3)
    case .fire: .seconds(4)
    case .halftone: .seconds(6)
    }
  }

  private var sourceOffset: CellSampleOffset {
    switch self {
    case .heatHaze: .cells(x: 2, y: 0)
    default: .zero
    }
  }

  private func shader(at phase: Double) -> CellLayerShader {
    let angle = phase * 2 * Double.pi
    return switch self {
    case .aurora, .radar: CellLayerShader(AmbientLight(radarSweep: self == .radar, angle: angle))
    case .caustics: CellLayerShader(WaterSurface(angle: angle))
    case .heatHaze: CellLayerShader(HeatHaze(phase: phase))
    case .phosphor: CellLayerShader(Phosphor(phase: phase))
    case .constellation(let seed): CellLayerShader.region(Constellation(seed: seed, phase: phase))
    case .rain(let seed): CellLayerShader(Rain(seed: seed, phase: phase))
    case .fire(let seed): CellLayerShader(Fire(seed: seed, angle: angle))
    case .halftone: CellLayerShader(Halftone(angle: angle))
    }
  }

  @MainActor
  fileprivate func frame(for view: some View, phase: Double, enabled: Bool) -> some View {
    let sample = phase.isFinite ? phase - phase.rounded(.down) : 0
    let active = enabled && phase.isFinite
    let shader = shader(at: sample)
    return
      view
      .layerEffect(shader, maxSampleOffset: sourceOffset, isEnabled: active && self != .caustics)
      .backdropEffect(
        shader, in: .source, maxSampleOffset: .cells(x: 2, y: 1),
        isEnabled: active && self == .caustics)
  }

  fileprivate func phase(at instant: MonotonicInstant) -> Double {
    instant.offset.totalSeconds / period.totalSeconds
  }
}

extension View {
  /// Plays the effect once per observed trigger change. The initial appearance is quiet.
  ///
  /// Each ripple trigger adds a wave at the center of the view. Waves travel and expire independently
  /// on one surface. Other effects restart on a second change. The subject keeps its focus
  /// and input handlers throughout playback. Reduced motion suppresses playback.
  public func feedbackEffect(_ effect: FeedbackEffect, trigger: some Equatable) -> some View {
    FeedbackPlayback(subject: self, effect: effect, trigger: trigger)
  }

  /// Draws a specific feedback frame without starting a clock.
  ///
  /// Values at or outside the ends of the unit interval and nonfinite values show the
  /// ordinary view. Reduced motion also shows the ordinary view.
  public func feedbackEffect(_ effect: FeedbackEffect, progress: Double) -> some View {
    EnvironmentReader(\.accessibilityReduceMotion) { reduceMotion in
      effect.frame(for: self, progress: progress, enabled: !reduceMotion)
    }
  }

  /// Repeats an effect on the host's animation timeline while active.
  ///
  /// Inactive effects and hosts requesting reduced motion show the ordinary view.
  /// Instances of the same effect share a phase determined by the monotonic clock.
  public func ambientEffect(_ effect: AmbientEffect, isActive: Bool = true) -> some View {
    TimelineView(.animation(paused: !isActive)) { tick in
      effect.frame(
        for: self, phase: effect.phase(at: tick.instant),
        enabled: isActive && tick.cadence == .normal)
    }
  }

  /// Draws a specific ambient frame without starting a clock.
  ///
  /// One unit is one cycle. Fractional negative and positive phases wrap. Nonfinite
  /// values and reduced motion show the ordinary view.
  public func ambientEffect(_ effect: AmbientEffect, phase: Double) -> some View {
    EnvironmentReader(\.accessibilityReduceMotion) { reduceMotion in
      effect.frame(for: self, phase: phase, enabled: !reduceMotion)
    }
  }
}

struct FeedbackPlayback<Subject: View, Trigger: Equatable>: View {
  let subject: Subject
  let effect: FeedbackEffect
  let trigger: Trigger
  /// An externally stepped timeline uses the same trigger and completion logic as a live host.
  let sampleInstant: MonotonicInstant?

  @State private var start: MonotonicInstant?
  @State private var ripples = RippleTimeline()

  init(
    subject: Subject, effect: FeedbackEffect, trigger: Trigger,
    sampleInstant: MonotonicInstant? = nil
  ) {
    self.subject = subject
    self.effect = effect
    self.trigger = trigger
    self.sampleInstant = sampleInstant
  }

  var body: some View {
    TimelineView(.animation(paused: (start == nil && ripples.isEmpty) || sampleInstant != nil)) {
      tick in
      let now = sampleInstant ?? tick.instant
      let progress = (start?.duration(to: now).totalSeconds ?? 0) / effect.duration.totalSeconds
      let allowsMotion = tick.cadence == .normal
      let waves: [RippleWave]? = if case .ripple = effect { ripples.waves(at: now) } else { nil }
      let clearRipples = !allowsMotion || waves == nil
      effect.frame(for: subject, progress: progress, enabled: allowsMotion, waves: waves)
        .onChange(of: start != nil && (!allowsMotion || waves != nil || progress >= 1)) { _, done in
          if done { start = nil }
        }
        .onChange(of: ripples.expiration(at: now, includingActive: clearRipples)) { _, deadline in
          guard deadline != nil else { return }
          if clearRipples { ripples = RippleTimeline() } else { ripples.removeExpired(at: now) }
        }
        .onChange(of: trigger) {
          guard allowsMotion else { return }
          let instant = sampleInstant ?? .now()
          if case .ripple(let water) = effect {
            start = nil
            ripples.launch(water, at: instant)
          } else {
            ripples = RippleTimeline()
            start = instant
          }
        }
    }
  }
}
