import SwiftTUIViews

#if canImport(Darwin)
  import Darwin
#elseif canImport(Glibc)
  import Glibc
#elseif canImport(Android)
  import Android
#elseif canImport(Musl)
  import Musl
#elseif canImport(WASILibc)
  import WASILibc
#elseif canImport(ucrt)
  import ucrt
#endif

/// Light falls on the cells already painted by the subject. Sampling just the
/// lead column keeps a wide character and its attributes together.
struct AmbientLight: CellLayerKernel {
  let radarSweep: Bool
  let angle: Double

  func shade(at point: CellPoint, in source: CellLayer, context: CellEffectContext) -> CellSample {
    let sample = source.sample(at: point)
    guard case .glyph(var glyph) = sample else { return sample }
    let bounds = context.sourceBounds
    let x = Double(point.x - bounds.origin.x) + 0.5
    let y = Double(point.y - bounds.origin.y) + 0.5
    let width = Double(max(1, bounds.size.width))
    let height = Double(max(1, bounds.size.height))
    let light: (color: Color, strength: Double)
    if radarSweep {
      light = radar(
        dx: x - width / 2, dy: (y - height / 2) * context.cellPixelMetrics.aspectRatio)
    } else {
      light = aurora(x: x / width, y: y / height)
    }
    guard light.strength > 0.005 else { return sample }
    // Blend in display order, then restore the stored order for reverse video.
    let reversed = glyph.emphasis.contains(.reverse)
    let colors = context.resolvedColors(for: glyph.paint, emphasis: glyph.emphasis)
    let ink = colors.foreground.interpolated(
      to: light.color, progress: 0.29 * light.strength, method: .encodedRGB)
    let paper = colors.background.interpolated(
      to: light.color, progress: 0.62 * light.strength, method: .encodedRGB)
    glyph.paint.foreground = .color(reversed ? paper : ink)
    glyph.paint.background = .color(reversed ? ink : paper)
    return .glyph(glyph)
  }

  private func aurora(x: Double, y: Double) -> (Color, Double) {
    // A narrow violet fold moves behind a wider green curtain. The fine
    // vertical streaks and folds travel at different speeds around the loop.
    let greenRidge = 0.55 + 0.18 * sin(5 * x + angle) + 0.08 * cos(11 * x - angle)
    let violetRidge = 0.33 + 0.17 * cos(6 * x - angle)
    let green = exp(-5.5 * abs(y - greenRidge))
    let violet = 0.77 * exp(-7 * abs(y - violetRidge))
    let rays = 0.74 + 0.26 * pow(cos(34 * x + 2 * angle + sin(6 * x - angle)), 2)
    let color = Color(hexRGB: 0x23eeb3).interpolated(
      to: Color(hexRGB: 0xbb72ff), progress: violet / (green + violet), method: .encodedRGB)
    return (color, max(green, violet) * rays)
  }

  private func radar(dx: Double, dy: Double) -> (Color, Double) {
    // Start at twelve o'clock. Physical cell aspect keeps the sweep and
    // range rings round on terminals with tall glyphs.
    let turn = 2 * Double.pi
    var lag = (angle - atan2(dx, -dy)).truncatingRemainder(dividingBy: turn)
    if lag < 0 { lag += turn }
    let trail = exp(-2.3 * lag)
    let range = hypot(dx, dy)
    let nearestRing = (range / 6).rounded() * 6
    let ring = max(0, 1 - abs(range - nearestRing) / 0.7)
    return (Color(hexRGB: 0x75ff9a), min(1, 0.11 * ring + trail * (0.83 + 0.17 * ring)))
  }
}

/// Bending the lower cell layer leaves the foreground label sharp. Three
/// crossing wave trains form narrow caustic ridges where their slopes meet.
struct WaterSurface: CellLayerKernel {
  let angle: Double

  func shade(at point: CellPoint, in source: CellLayer, context: CellEffectContext) -> CellSample {
    let original = source.sample(at: point)
    guard case .glyph(var glyph) = original else { return original }
    let x = Double(point.x) * 0.31
    let y = Double(point.y) * 0.31 * context.cellPixelMetrics.aspectRatio
    let swell = sin(x + angle + 0.7 * sin(y - angle))
    let cross = cos(0.6 * x + y - angle)
    if glyph.width == 1 && glyph.link == nil {
      let from = CellPoint(
        x: point.x + Int((1.2 * swell + 0.65 * cross).rounded()),
        y: point.y + Int(cross.rounded()))
      if case .glyph(let neighbor) = source.sample(at: from), neighbor.width == 1,
        neighbor.link == nil
      {
        glyph = neighbor
      }
    }
    let ridge = max(0, 1 - abs(swell + cross + 0.36 * sin(2 * y + angle)) * 1.8)
    let colors = context.resolvedColors(for: glyph.paint, emphasis: glyph.emphasis)
    let ink = colors.foreground.interpolated(
      to: Color(hexRGB: 0xc0ffee), progress: 0.40 * ridge, method: .encodedRGB)
    let paper = colors.background.interpolated(
      to: Color(hexRGB: 0x3ccac7), progress: 0.07 + 0.46 * ridge * ridge, method: .encodedRGB)
    let reversed = glyph.emphasis.contains(.reverse)
    glyph.paint.foreground = .color(reversed ? paper : ink)
    glyph.paint.background = .color(reversed ? ink : paper)
    return .glyph(glyph)
  }
}
