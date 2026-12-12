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

/// Turn the luminance of painted spaces into clustered ink dots on a tinted
/// sheet. Sliding the angled print screen by one period makes a complete loop.
struct Halftone: CellLayerKernel {
  let angle: Double
  private static let ink = Color(hexRGB: 0x15273b)
  private static let sheet = Color(hexRGB: 0xf9e6c2)

  func shade(at point: CellPoint, in source: CellLayer, context: CellEffectContext) -> CellSample {
    let original = source.sample(at: point)
    guard case .glyph(var glyph) = original, glyph.character == " ", glyph.link == nil,
      glyph.paint.background != .default
    else { return original }

    let colors = context.resolvedColors(for: glyph.paint, emphasis: glyph.emphasis)
    let coverage = 1 - sqrt(max(0, min(1, colors.background.relativeLuminance)))
    var dots = BrailleCell()
    for row in 0..<4 {
      for column in 0..<2 {
        let u = Double(point.x) * 2 + Double(column)
        let v = Double(point.y) * 4 + Double(row)
        let screen = 0.5 + 0.25 * (cos(1.15 * u + 0.65 * v + angle) + cos(1.15 * v - 0.65 * u))
        if coverage >= 1 || (coverage > 0 && coverage > screen) { dots.set(x: column, y: row) }
      }
    }
    glyph.character = dots.mask == 0 ? " " : dots.glyph
    let paper = colors.background.interpolated(to: Self.sheet, progress: 0.73, method: .encodedRGB)
    let ink = colors.background.interpolated(to: Self.ink, progress: 0.79, method: .encodedRGB)
    let reversed = glyph.emphasis.contains(.reverse)
    glyph.paint.foreground = .color(reversed ? paper : ink)
    glyph.paint.background = .color(reversed ? ink : paper)
    return .glyph(glyph)
  }
}
