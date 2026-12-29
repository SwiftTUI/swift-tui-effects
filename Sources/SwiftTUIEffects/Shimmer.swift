public import SwiftTUIViews

extension View {
  /// Sweeps a band of light across the displayed ink, preserving the background,
  /// glyph widths, decorations, links and input regions.
  ///
  /// `width` is the full band width in cells. `speed` is its travel in cells per
  /// second. The center reaches `tone`. Matching views share the host clock, so
  /// late arrivals join the sweep already in progress. Nonpositive or nonfinite
  /// widths or speeds, reduced motion, stable output and hosts with at most
  /// sixteen colors leave the text unchanged and schedule no ticks.
  ///
  /// ```swift
  /// Text("Fetching workspaces…").shimmer(width: 8, speed: 14, tone: .white)
  /// ```
  public func shimmer(width: Double = 9, speed: Double = 18, tone: Color = .white) -> some View {
    ShimmerPlayback(subject: self, width: width, speed: speed, tone: tone)
  }
}

private struct ShimmerPlayback<Subject: View>: View {
  let subject: Subject
  let width: Double
  let speed: Double
  let tone: Color
  @Environment(\.motionLevel) private var motion
  @Environment(\.colorLevel) private var colors

  var body: some View {
    let active =
      motion == .full && (colors == .trueColor || colors == .ansi256)
      && width.isFinite && width > 0 && speed.isFinite && speed > 0
    TimelineView(.animation(paused: !active)) { tick in
      subject.layerEffect(
        CellLayerShader(
          ShimmerBand(
            width: width, travel: tick.instant.offset.totalSeconds * speed, tone: tone)),
        maxSampleOffset: .cells(x: 0, y: 0), isEnabled: active && tick.cadence == .normal)
    }
  }
}

struct ShimmerBand: CellLayerKernel {
  let width: Double
  let travel: Double
  let tone: Color

  func shade(at point: CellPoint, in source: CellLayer, context: CellEffectContext) -> CellSample {
    let sample = source.sample(at: point)
    guard travel.isFinite, width > 0, case .glyph(var glyph) = sample, glyph.character != " "
    else { return sample }
    let bounds = context.sourceBounds
    let period = Double(bounds.size.width) + width
    let center = travel.truncatingRemainder(dividingBy: period) - width / 2
    let x = Double(point.x - bounds.origin.x) + Double(glyph.width) / 2
    let intensity = 1 - abs(x - center) / (width / 2)
    guard intensity > 0 else { return sample }
    let colors = context.resolvedColors(for: glyph.paint, emphasis: glyph.emphasis)
    let highlight = colors.foreground.interpolated(
      to: tone, progress: intensity * intensity * (3 - 2 * intensity), method: .perceptual)
    if glyph.emphasis.contains(.reverse) {
      glyph.paint.background = .color(highlight)
    } else {
      glyph.paint.foreground = .color(highlight)
    }
    return .glyph(glyph)
  }
}
