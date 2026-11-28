import Foundation
import SwiftTUIViews

extension FeedbackEffect {
  func shader(at progress: Double) -> CellLayerShader {
    switch self {
    case .chromaticEcho:
      CellLayerShader.region(ChromaticEcho(progress: progress)).drawing(in: .outset(x: 5, y: 1))
    case .jelly:
      CellLayerShader.region(Jelly(progress: progress)).drawing(in: .outset(x: 4, y: 2))
    case .focusRings:
      CellLayerShader(FocusRings(progress: progress)).drawing(in: .outset(x: 8, y: 4))
    case .shine:
      CellLayerShader(Shine(progress: progress))
    case .ripple:
      CellLayerShader(Ripple(progress: progress))
    case .sparkBurst(let seed):
      CellLayerShader.region(SparkBurst(seed: seed, progress: progress))
        .drawing(in: .outset(x: 5, y: 4))
    }
  }
}

private struct Shine: CellLayerKernel {
  let progress: Double
  private static let glint = Color(hexRGB: 0xfff4cf)
  private static let edge = Color(hexRGB: 0x8dcffe)

  func shade(at point: CellPoint, in source: CellLayer, context: CellEffectContext) -> CellSample {
    let original = source.sample(at: point)
    guard progress > 0, progress < 1, case .glyph(var glyph) = original else { return original }
    let bounds = context.sourceBounds
    let tilt = 0.65 * context.cellPixelMetrics.aspectRatio
    let extent = Double(bounds.size.width) + tilt * Double(bounds.size.height)
    let band = min(7, max(1.4, extent * 0.16))
    let x = Double(point.x - bounds.origin.x) + Double(glyph.width) / 2
    let y = Double(point.y - bounds.origin.y) + 0.5
    let center = progress * (extent + 2 * band) - band
    let distance = abs(x + tilt * y - center) / band
    guard distance < 1 else { return original }

    let light = Self.edge.mixed(
      with: Self.glint, amount: max(0, 1 - 2 * distance), method: .linearLight)
    glyph.illuminate(with: light, ink: 1 - distance, paper: 0.28 * (1 - distance), in: context)
    if distance < 0.23 { glyph.emphasis.insert(.bold) }
    return .glyph(glyph)
  }
}

private struct Ripple: CellLayerKernel {
  let progress: Double
  private static let crest = Color(hexRGB: 0xadefff)

  func shade(at point: CellPoint, in source: CellLayer, context: CellEffectContext) -> CellSample {
    let original = source.sample(at: point)
    guard progress > 0, progress < 1, case .glyph(var glyph) = original else { return original }
    let bounds = context.sourceBounds
    let aspect = context.cellPixelMetrics.aspectRatio
    let x = Double(point.x - bounds.origin.x) + 0.5 - Double(bounds.size.width) / 2
    let y = (Double(point.y - bounds.origin.y) + 0.5 - Double(bounds.size.height) / 2) * aspect
    let distance = hypot(x, y)
    let radius = hypot(Double(bounds.size.width), Double(bounds.size.height) * aspect) / 2
    let band = min(5, max(1.5, radius * 0.35))
    let offset = (distance - (progress * (radius + 2 * band) - band)) / band
    guard abs(offset) < 1 else { return original }

    // Opposing slopes of the same crest compress and stretch the reflected text.
    let envelope = 1 - offset * offset
    let slope = envelope * sin(.pi * offset)
    if distance > 0, glyph.width == 1, glyph.link == nil {
      let dx = Int((2 * slope * x / distance).rounded())
      let dy = Int((slope * y / distance).rounded())
      let sampled = source.sample(at: .init(x: point.x - dx, y: point.y - dy))
      if case .glyph(let neighbor) = sampled, neighbor.width == 1, neighbor.link == nil {
        glyph = neighbor
      }
    }
    glyph.illuminate(with: Self.crest, ink: 0.6 * envelope * envelope, in: context)
    return .glyph(glyph)
  }
}

extension CellGlyph {
  /// Light the displayed ink, including reverse video. Keep transparent paper transparent.
  fileprivate mutating func illuminate(
    with light: Color, ink: Double, paper: Double = 0, in context: CellEffectContext
  ) {
    let reversed = emphasis.contains(.reverse)
    let colors = context.resolvedColors(for: paint, emphasis: emphasis)
    let inkKey = reversed ? \CellPaint.background : \CellPaint.foreground
    let paperKey = reversed ? \CellPaint.foreground : \CellPaint.background
    paint[keyPath: inkKey] = .color(
      colors.foreground.mixed(with: light, amount: ink, method: .linearLight))
    if paper > 0, paint[keyPath: paperKey] != .default {
      paint[keyPath: paperKey] = .color(
        colors.background.mixed(with: light, amount: paper, method: .linearLight))
    }
  }
}

/// Draws decorative ink into a hole or an unlinked space, preserving its displayed paper.
func decorativeGlyph(_ character: Character, ink: Color, over sample: CellSample) -> CellGlyph? {
  switch sample {
  case .empty:
    return CellGlyph(character, paint: .init(foreground: .color(ink)))
  case .glyph(var space) where space.character == " " && space.link == nil:
    space.character = character
    space.emphasis.formIntersection(.reverse)
    space.underline = nil
    space.strikethrough = nil
    let inkKey = space.emphasis.contains(.reverse) ? \CellPaint.background : \CellPaint.foreground
    space.paint[keyPath: inkKey] = .color(ink)
    return space
  default:
    return nil
  }
}

private struct SparkBurst: CellRegionKernel {
  let seed: UInt64
  let progress: Double
  private static let colors = [0xffc95c, 0xff8975, 0xcc9dff, 0x82e0ed].map { Color(hexRGB: $0) }

  private struct Spark {
    var dots = BrailleCell()
    var color: Color
  }

  func apply(source: CellLayer, to buffer: inout CellEffectBuffer, context: CellEffectContext) {
    guard progress > 0, progress < 1 else { return }
    let bounds = context.sourceBounds
    guard bounds.size.width > 0, bounds.size.height > 0 else { return }
    let width = Double(bounds.size.width)
    let height = Double(bounds.size.height)
    let originX = Double(bounds.origin.x) + width / 2
    let originY = Double(bounds.origin.y) + height / 2
    let spread = min(14, width / 2 + 4)
    let rise = min(8, height / 2 + 3.8)
    var sparks: [CellPoint: Spark] = [:]

    // Stagger launch and burnout. Evaluating each arc from its seed and phase
    // keeps the same frame reproducible after skipped ticks or a resize.
    for particle in 0..<24 {
      let birth = 0.16 * fraction(4 * particle)
      let life = 0.65 + 0.18 * fraction(4 * particle + 1)
      let age = (progress - birth) / life
      guard age > 0, age < 1 else { continue }
      let drift = (2 * fraction(4 * particle + 2) - 1) * spread
      let lift = (0.55 + 0.45 * fraction(4 * particle + 3)) * rise
      let color = Self.colors[particle % Self.colors.count]
      for trail in 0..<3 {
        let time = max(0, age - 0.022 * Double(trail))
        let x = originX + drift * time
        let y = originY - 4 * lift * time * (1 - time) + 0.55 * rise * time * time
        let point = CellPoint(x: Int(floor(x)), y: Int(floor(y)))
        guard buffer.bounds.contains(point) else { continue }
        var spark = sparks[point] ?? Spark(color: color)
        spark.dots.set(x: Int(2 * (x - floor(x))), y: Int(4 * (y - floor(y))))
        sparks[point] = spark
      }
    }

    for (point, spark) in sparks {
      // Keep labels, wide glyphs and links readable under the fountain.
      if let glyph = decorativeGlyph(
        spark.dots.glyph, ink: spark.color, over: source.sample(at: point))
      {
        buffer.set(glyph, at: point)
      }
    }
  }

  private func fraction(_ index: Int) -> Double {
    effectFraction(seed: seed, index: UInt64(index))
  }
}

/// A coordinate in a SplitMix64 stream, independently addressable by seed and index.
func effectFraction(seed: UInt64, index: UInt64) -> Double {
  var word = seed &+ ((index &+ 1) &* 0x9e37_79b9_7f4a_7c15)
  word = (word ^ (word >> 30)) &* 0xbf58_476d_1ce4_e5b9
  word = (word ^ (word >> 27)) &* 0x94d0_49bb_1331_11eb
  return Double((word ^ (word >> 31)) >> 11) / 9_007_199_254_740_992
}
