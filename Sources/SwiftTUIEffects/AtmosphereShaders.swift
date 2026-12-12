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

/// Two rising currents pull horizontal samples in opposite directions. The
/// narrow crests catch a little warm light even on a solid block of color.
struct HeatHaze: CellLayerKernel {
  let phase: Double

  func shade(at point: CellPoint, in source: CellLayer, context: CellEffectContext) -> CellSample {
    let original = source.sample(at: point)
    guard case .glyph(var glyph) = original else { return original }
    let turn = phase * 2 * .pi
    let x = Double(point.x - context.sourceBounds.origin.x)
    let y = Double(point.y - context.sourceBounds.origin.y) * context.cellPixelMetrics.aspectRatio
    let plume = sin(x * 0.31 + 1.45 * sin(y * 0.23 + turn))
    let curl = sin(y * 0.62 + 2 * turn + plume)
    let displacement = Int((2 * plume * curl).rounded())
    if displacement != 0, glyph.width == 1, glyph.link == nil {
      let sample = source.sample(at: .init(x: point.x + displacement, y: point.y))
      if case .glyph(let neighbor) = sample, neighbor.width == 1, neighbor.link == nil {
        glyph = neighbor
      }
    }
    let colors = context.resolvedColors(for: glyph.paint, emphasis: glyph.emphasis)
    let warmth = 0.12 + 0.23 * pow(max(0, curl), 4)
    let light = Color(hexRGB: 0xffbb6d)
    let ink = colors.foreground.interpolated(to: light, progress: warmth, method: .encodedRGB)
    let reversed = glyph.emphasis.contains(.reverse)
    glyph.paint[keyPath: reversed ? \CellPaint.background : \CellPaint.foreground] = .color(ink)
    let paperKey = reversed ? \CellPaint.foreground : \CellPaint.background
    if glyph.paint[keyPath: paperKey] != .default {
      glyph.paint[keyPath: paperKey] = .color(
        colors.background.interpolated(to: light, progress: warmth * 0.55, method: .encodedRGB))
    }
    return .glyph(glyph)
  }
}

/// The bright scan head moves down the screen. Earlier rows decay
/// exponentially, with alternating scanlines modulating the phosphor intensity.
struct Phosphor: CellLayerKernel {
  let phase: Double

  func shade(at point: CellPoint, in source: CellLayer, context: CellEffectContext) -> CellSample {
    let original = source.sample(at: point)
    guard case .glyph(var glyph) = original else { return original }
    let row = point.y - context.sourceBounds.origin.y
    let scanPosition = (Double(row) + 0.5) / Double(max(1, context.sourceBounds.size.height))
    let delay = phase - scanPosition
    let afterglow = exp(-7 * (delay - floor(delay)))
    let gain = (row.isMultiple(of: 2) ? 1.0 : 0.79) * (0.73 + 0.27 * afterglow)
    let colors = context.resolvedColors(for: glyph.paint, emphasis: glyph.emphasis)
    let ink = phosphor(colors.foreground, gain: gain, glow: afterglow)
    let paper = phosphor(colors.background, gain: gain, glow: afterglow)
    let reversed = glyph.emphasis.contains(.reverse)
    let paperKey = reversed ? \CellPaint.foreground : \CellPaint.background
    glyph.paint[keyPath: reversed ? \CellPaint.background : \CellPaint.foreground] = .color(ink)
    if glyph.paint[keyPath: paperKey] != .default { glyph.paint[keyPath: paperKey] = .color(paper) }
    return .glyph(glyph)
  }

  private func phosphor(_ color: Color, gain: Double, glow: Double) -> Color {
    let rgb = color.profile == .sRGB ? color : color.converted(to: .sRGB)
    let luma = 0.2126 * rgb.red + 0.7152 * rgb.green + 0.0722 * rgb.blue
    let energy = min(1, max(0, pow(max(0, luma), 0.8) * gain + 0.14 * glow))
    return Color(
      red: 0.018 + 0.46 * energy, green: 0.045 + 0.95 * energy, blue: 0.027 + 0.57 * energy)
  }
}
