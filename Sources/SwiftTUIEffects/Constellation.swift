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

/// Orbiting nodes connect to their nearest neighbors. Rasterizing the stars
/// separately lets them glow more brightly than their connecting threads.
struct Constellation: CellRegionKernel {
  let seed: UInt64
  let phase: Double

  func apply(source: CellLayer, to buffer: inout CellEffectBuffer, context: CellEffectContext) {
    let visible = buffer.bounds
    guard visible.size.width > 0, visible.size.height > 0 else { return }
    let nodes = stars(in: context.sourceBounds, visible: visible)
    var threads = BrailleCanvas(width: visible.size.width, height: visible.size.height)
    var lights = BrailleCanvas(width: visible.size.width, height: visible.size.height)

    for index in nodes.indices {
      let star = nodes[index]
      // Compare physical distances. A Braille dot spans half a column and
      // a quarter of a row, so the usual 2:1 cell has square dots.
      let rowScale = 0.5 * context.cellPixelMetrics.aspectRatio
      var neighbors: [(index: Int, distance: Double)] = []
      for other in nodes.indices where other != index {
        let dx = Double(nodes[other].x) - Double(star.x)
        let dy = (Double(nodes[other].y) - Double(star.y)) * rowScale
        neighbors.append((other, dx * dx + dy * dy))
      }
      neighbors.sort { $0.distance < $1.distance }
      for neighbor in neighbors.prefix(2) {
        threads.line(from: star, to: nodes[neighbor.index])
      }
      lights.fillCircle(centerX: star.x, centerY: star.y, radius: 1)
    }

    for row in 0..<visible.size.height {
      for column in 0..<visible.size.width {
        let light = lights.cell(x: column, y: row)
        let mask = light.mask | threads.cell(x: column, y: row).mask
        guard mask != 0 else { continue }
        let point = CellPoint(x: visible.origin.x + column, y: visible.origin.y + row)
        var glyph: CellGlyph
        switch source.sample(at: point) {
        case .empty: glyph = CellGlyph(" ")
        case .glyph(let original) where original.character == " " && original.link == nil:
          glyph = original
        default: continue
        }
        glyph.character = BrailleCell(mask: mask).glyph
        let color = light.mask == 0 ? Color(hexRGB: 0x637fbe) : Color(hexRGB: 0xd2ebff)
        glyph.paint[
          keyPath: glyph.emphasis.contains(.reverse) ? \CellPaint.background : \CellPaint.foreground
        ] =
          .color(color)
        buffer.set(glyph, at: point)
      }
    }
  }

  private func stars(in subject: CellRect, visible: CellRect) -> [(x: Int, y: Int)] {
    (0..<12).map { index in
      let key = UInt64(index * 4)
      let a = effectFraction(seed: seed, index: key)
      let b = effectFraction(seed: seed, index: key + 1)
      let turn = 2 * Double.pi * (phase + effectFraction(seed: seed, index: key + 2))
      let tilt = 2 * Double.pi * effectFraction(seed: seed, index: key + 3)
      let x = 0.1 + 0.8 * a + 0.09 * cos(turn)
      let y = 0.14 + 0.72 * b + 0.12 * sin(turn + tilt)
      let dx =
        (Double(subject.origin.x) - Double(visible.origin.x)) + x * Double(subject.size.width)
      let dy =
        (Double(subject.origin.y) - Double(visible.origin.y)) + y * Double(subject.size.height)
      // Very large, mostly offscreen views still have a representable dot
      // coordinate for the clipped line rasterizer.
      let limit = Double(Int.max / 4)
      return (Int(min(limit, max(-limit, 2 * dx))), Int(min(limit, max(-limit, 4 * dy))))
    }
  }
}
