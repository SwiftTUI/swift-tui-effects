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

/// Moves a painted view as a unit, including its background and wide glyphs.
struct FeedbackTranslation: CellLayerKernel {
  static let shakeWidth = 4
  static let jumpHeight = 4
  let offset: CellPoint

  static func shake(at progress: Double) -> Self {
    let swing = sin(6 * .pi * progress) * (1 - progress)
    return Self(offset: .init(x: Int((Double(shakeWidth) * swing).rounded()), y: 0))
  }

  static func jump(at progress: Double) -> Self {
    // Under the same gravity, a bounce lasting half as long rises a quarter as high.
    let t = 3 * progress
    let arc = t < 2 ? t * (2 - t) : (t - 2) * (3 - t)
    let rows = Int((Double(jumpHeight) * arc).rounded())
    return Self(offset: .init(x: 0, y: -rows))
  }

  func shade(at point: CellPoint, in source: CellLayer, context: CellEffectContext) -> CellSample {
    source.sample(at: CellPoint(x: point.x - offset.x, y: point.y - offset.y))
  }
}

/// Two impressions of the subject's ink slide apart behind the original.
struct ChromaticEcho: CellRegionKernel {
  let progress: Double
  private static let horizontalAmplitude = 2.5
  static let horizontalReach = Int(horizontalAmplitude.rounded())
  private static let cyan = Color(hexRGB: 0x65f4ef)
  private static let rose = Color(hexRGB: 0xff6798)

  func apply(source: CellLayer, to buffer: inout CellEffectBuffer, context: CellEffectContext) {
    let pulse = sin(.pi * progress)
    let dx = Int((Self.horizontalAmplitude * pulse).rounded())
    guard dx > 0, !source.readableBounds.isEmpty else { return }
    let dy = Int(pulse.rounded())
    let copies = [(dx, dy, Self.rose), (-dx, -dy, Self.cyan)]
    let bounds = source.readableBounds
    for y in bounds.origin.y..<bounds.maxY {
      for x in bounds.origin.x..<bounds.maxX {
        guard case .glyph(let glyph) = source.sample(at: .init(x: x, y: y)),
          glyph.character != " ", glyph.width > 0
        else { continue }
        for (offsetX, offsetY, color) in copies {
          let target = CellPoint(x: x + offsetX, y: y + offsetY)
          // Write a complete copy only where the original has a hole or an unlinked space.
          let spanIsClear = (0..<glyph.width).allSatisfy { offset in
            let point = CellPoint(x: target.x + offset, y: target.y)
            guard buffer.bounds.contains(point) else { return false }
            switch buffer.sample(at: point) {
            case .empty: return true
            case .glyph(let under): return under.character == " " && under.link == nil
            case .continuation: return false
            }
          }
          guard spanIsClear,
            var echo = decorativeGlyph(glyph.character, ink: color, over: source.sample(at: target))
          else { continue }
          echo.paint.coverage *= glyph.paint.coverage * (0.25 + 0.75 * pulse)
          buffer.set(echo, at: target)
        }
      }
    }
  }
}

/// Resample the subject about its lower edge. Each rebound crosses the rest shape
/// with less energy. The largest deformation is eight columns wide and two rows tall.
struct Jelly: CellRegionKernel {
  let progress: Double

  func apply(source: CellLayer, to buffer: inout CellEffectBuffer, context: CellEffectContext) {
    let bounds = context.sourceBounds
    guard !bounds.isEmpty else { return }
    let width = bounds.size.width
    let height = bounds.size.height
    let spring = sin(4.5 * .pi * progress) * pow(1 - progress, 1.6)
    let dw = Int((spring * min(8, max(2, Double(width) * 0.42))).rounded())
    let dh = Int((-spring * min(2, max(1, Double(height) * 0.55))).rounded())
    let w = max(1, width + dw)
    let h = max(1, height + dh)
    guard w != width || h != height else { return }
    let left = bounds.origin.x + (width - w) / 2
    let top = bounds.maxY - h
    let target = CellRect(origin: .init(x: left, y: top), size: .init(width: w, height: h))
    let output = buffer.bounds
    buffer = CellEffectBuffer(bounds: output)
    guard let visible = target.intersection(output) else { return }

    // Each original glyph owns the destination interval between its two
    // projected edges. A squeezed interval can omit a glyph, but can never
    // contribute just the trailing column of a wide character.
    func edge(_ x: Int) -> Int {
      left + Int((Double(x - bounds.origin.x) / Double(width) * Double(w)).rounded())
    }
    let readable = source.readableBounds
    guard !readable.isEmpty else { return }
    for y in visible.origin.y..<visible.maxY {
      let sourceY =
        bounds.origin.y + min(height - 1, Int((Double(y - top) + 0.5) / Double(h) * Double(height)))
      for x in readable.origin.x..<readable.maxX {
        guard case .glyph(let glyph) = source.sample(at: .init(x: x, y: sourceY)), glyph.width > 0
        else { continue }
        var targetX = edge(x)
        let end = edge(x + glyph.width)
        while targetX + glyph.width <= end {
          buffer.set(glyph, at: .init(x: targetX, y: y))
          targetX += glyph.width
        }
      }
    }
  }
}

/// Traces two rounded rectangles on a 2 × 4 Braille grid outside the subject.
struct FocusRings: CellLayerKernel {
  let progress: Double
  private static let mint = Color(hexRGB: 0x79f8c7)
  private static let blue = Color(hexRGB: 0x86a9ff)

  func shade(at point: CellPoint, in source: CellLayer, context: CellEffectContext) -> CellSample {
    let bounds = context.sourceBounds
    guard !bounds.contains(point), !bounds.isEmpty else { return source.sample(at: point) }
    let aspect = max(0.5, min(4, context.cellPixelMetrics.aspectRatio))
    let reach = min(7.5, 3.75 * aspect)
    let x = Double(point.x - bounds.origin.x)
    let y = Double(point.y - bounds.origin.y)
    let width = Double(bounds.size.width)
    let height = Double(bounds.size.height)
    for (delay, color) in [(0.0, Self.mint), (0.29, Self.blue)] {
      let age = (progress - delay) / 0.71
      guard age >= 0, age < 1 else { continue }
      let radius = 0.5 + (reach - 0.5) * (1 - (1 - age) * (1 - age))
      var dots = BrailleCell()
      for dotY in 0..<4 {
        let sy = y + (Double(dotY) + 0.5) / 4
        let dy = max(-sy, sy - height, 0) * aspect
        for dotX in 0..<2 {
          let sx = x + (Double(dotX) + 0.5) / 2
          let dx = max(-sx, sx - width, 0)
          if abs(hypot(dx, dy) - radius) <= 0.43 { dots.set(x: dotX, y: dotY) }
        }
      }
      if dots.mask != 0 {
        let paint = CellPaint(foreground: .color(color), coverage: 1 - age * age)
        return .glyph(CellGlyph(dots.glyph, paint: paint))
      }
    }
    return .empty
  }
}
