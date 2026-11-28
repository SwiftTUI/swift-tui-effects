import Foundation
import SwiftTUIViews

/// Stable random access to a lane or pane. Each byte supplies a distinct field of its seed.
private func weatherHash(_ x: Int, _ y: Int, seed: UInt64) -> UInt64 {
  var word = seed &+ UInt64(bitPattern: Int64(x)) &* 0x9e37_79b9_7f4a_7c15
  word ^= UInt64(bitPattern: Int64(y)) &* 0xd1b5_4a32_d192_ed03
  word = (word ^ (word >> 30)) &* 0xbf58_476d_1ce4_e5b9
  word = (word ^ (word >> 27)) &* 0x94d0_49bb_1331_11eb
  return word ^ (word >> 31)
}

private func unitByte(_ bits: UInt64, at shift: Int) -> Double {
  Double((bits >> shift) & 255) / 256
}

private func wrapped(_ value: Double, by period: Double) -> Double {
  value - floor(value / period) * period
}

/// A decoration may write into a hole or an unlinked space. All existing text,
/// spans, attributes, and hyperlink destinations continue to belong to the source.
private func weatherGlyph(_ original: CellSample) -> CellGlyph? {
  switch original {
  case .glyph(let glyph): glyph
  case .empty: CellGlyph(" ")
  case .continuation: nil
  }
}

struct Rain: CellLayerKernel {
  let seed: UInt64
  let phase: Double
  private static let spray = Color(hexRGB: 0x91dfff)

  func shade(at point: CellPoint, in source: CellLayer, context: CellEffectContext) -> CellSample {
    let original = source.sample(at: point)
    guard var glyph = weatherGlyph(original) else { return original }
    let x = Double(point.x - context.sourceBounds.origin.x)
    let y = Double(point.y - context.sourceBounds.origin.y)
    let floorY = Double(context.sourceBounds.size.height) - 0.125
    let wind = 0.48
    let pitch = 3.7
    let nearestLane = Int(floor((x - wind * y) / pitch))
    var dots = BrailleCell()

    // Parallel diagonal tracks have independent spacing and speed. Only the
    // three tracks close enough to reach this cell (including spray) can mark it.
    for lane in (nearestLane - 1)...(nearestLane + 1) {
      let bits = weatherHash(lane, 7, seed: seed)
      let startX = pitch * (Double(lane) + unitByte(bits, at: 0))
      let spacing = 5 + 4 * unitByte(bits, at: 8)
      let head = spacing * (phase * Double(2 + (bits >> 16) % 3) + unitByte(bits, at: 24))
      let length = 0.55 + unitByte(bits, at: 32)
      for subrow in 0..<4 {
        let row = y + (Double(subrow) + 0.5) / 4
        let dx = startX + wind * row - x
        if dx >= 0, dx < 1, wrapped(head - row, by: spacing) < length {
          dots.set(x: Int(2 * dx), y: subrow)
        }
      }

      // After the head reaches the floor, two droplets rebound outwards.
      let age = wrapped(head - floorY, by: spacing) / 2.2
      if age < 1 {
        let dy = floorY - 4 * age * (1 - age) * 0.9 - y
        if dy >= 0, dy < 1 {
          let impact = startX + wind * floorY - x
          for dx in [impact - 1.8 * age, impact + 1.8 * age] where dx >= 0 && dx < 1 {
            dots.set(x: Int(2 * dx), y: Int(4 * dy))
          }
        }
      }
    }
    guard dots.mask != 0 else { return original }
    if glyph.character == " " && glyph.link == nil { glyph.character = dots.glyph }
    if glyph.emphasis.contains(.reverse) {
      glyph.paint.background = .color(Self.spray)
    } else {
      glyph.paint.foreground = .color(Self.spray)
    }
    return .glyph(glyph)
  }
}

struct Fire: CellLayerKernel {
  let seed: UInt64
  let angle: Double
  private static let embers: [Color] =
    [0xb03635, 0xf75c2a, 0xff9e37, 0xffdc6a, 0xfff4bb].map { Color(hexRGB: $0) }
  private static let density: [Character] = ["░", "▒", "▓", "▓", "█"]

  func shade(at point: CellPoint, in source: CellLayer, context: CellEffectContext) -> CellSample {
    let original = source.sample(at: point)
    guard var glyph = weatherGlyph(original) else { return original }
    let x = Double(point.x - context.sourceBounds.origin.x) + 0.5
    let y = Double(point.y - context.sourceBounds.origin.y) + 0.5
    let height = Double(max(1, context.sourceBounds.size.height))
    let altitude = 1 - y / height
    // Each burner has its own height and flicker. The joined outline sways
    // farther at the tips, while traveling bands of hot gas rise from the base.
    let across = x / 6 + altitude * (0.5 * sin(angle + y * 0.36) + 0.23 * sin(2 * angle - y * 0.23))
    let burner = Int(floor(across))
    let fraction = across - floor(across)
    let ease = fraction * fraction * (3 - 2 * fraction)
    let left = flameHeight(burner)
    let right = flameHeight(burner + 1)
    let heightAtX = left + (right - left) * ease
    let heat = (heightAtX - altitude) / heightAtX + 0.09 * sin(y * 0.9 + x * 0.27 + 3 * angle)
    guard heat > 0 else { return original }
    let band = min(4, Int(heat * 5))
    let color = Self.embers[band]
    let reversed = glyph.emphasis.contains(.reverse)
    if glyph.character == " " && glyph.link == nil {
      glyph.character = Self.density[band]
      if reversed {
        glyph.paint.background = .color(color)
      } else {
        glyph.paint.foreground = .color(color)
      }
    } else {
      let colors = context.resolvedColors(for: glyph.paint, emphasis: glyph.emphasis)
      let light = colors.background.interpolated(
        to: color, progress: min(0.48, heat * 0.48), method: .encodedRGB)
      if reversed {
        glyph.paint.foreground = .color(light)
      } else {
        glyph.paint.background = .color(light)
      }
    }
    return .glyph(glyph)
  }

  private func flameHeight(_ burner: Int) -> Double {
    let bits = weatherHash(burner, 13, seed: seed)
    return 0.28 + 0.49 * unitByte(bits, at: 0)
      + 0.21 * sin(angle * Double(1 + (bits >> 8) % 3) + 2 * .pi * unitByte(bits, at: 16))
  }
}

struct StainedGlass: CellLayerKernel {
  let seed: UInt64
  let angle: Double
  private static let lead = Color(hexRGB: 0x192137)
  private static let silver = Color(hexRGB: 0x92a4b8)
  private static let jewels: [Color] =
    [0x186e82, 0x473686, 0x8b375e, 0x20756a, 0x9b6226, 0x364f97, 0x784585]
    .map { Color(hexRGB: $0) }

  func shade(at point: CellPoint, in source: CellLayer, context: CellEffectContext) -> CellSample {
    let original = source.sample(at: point)
    guard var glyph = weatherGlyph(original) else { return original }
    let x = (Double(point.x - context.sourceBounds.origin.x) + 0.5) / 7
    // Keep the panes legible when a host reports unusually tall or squat cells.
    let aspect = min(4, max(0.25, context.cellPixelMetrics.aspectRatio))
    let y = (Double(point.y - context.sourceBounds.origin.y) + 0.5) * aspect / 7
    let tx = Int(floor(x))
    let ty = Int(floor(y))
    var first = Double.infinity
    var second = Double.infinity
    var nearestX = 0.0
    var nearestY = 0.0
    var nextX = 0.0
    var nextY = 0.0
    var color = Self.jewels[0]
    // One site per lattice tile, with a seeded center and a small closed orbit.
    // The neighboring nine tiles give the pane and its closest lead boundary.
    for oy in -1...1 {
      for ox in -1...1 {
        let col = tx + ox
        let row = ty + oy
        let bits = weatherHash(col, row, seed: seed)
        let orbit = angle + 2 * .pi * unitByte(bits, at: 24)
        let dx = Double(col) + 0.27 + 0.46 * unitByte(bits, at: 0) + 0.16 * cos(orbit) - x
        let dy = Double(row) + 0.27 + 0.46 * unitByte(bits, at: 8) + 0.16 * sin(orbit) - y
        let distance = dx * dx + dy * dy
        if distance < first {
          second = first
          nextX = nearestX
          nextY = nearestY
          first = distance
          nearestX = dx
          nearestY = dy
          color = Self.jewels[Int((bits >> 32) % UInt64(Self.jewels.count))]
        } else if distance < second {
          second = distance
          nextX = dx
          nextY = dy
        }
      }
    }
    let nx = nextX - nearestX
    let ny = nextY - nearestY
    let seam = second - first < 0.14 * hypot(nx, ny)
    let colors = context.resolvedColors(for: glyph.paint, emphasis: glyph.emphasis)
    let paper = colors.background.interpolated(
      to: seam ? Self.lead : color, progress: seam ? 0.94 : 0.86 - 0.18 * min(1, first),
      method: .encodedRGB)
    let reversed = glyph.emphasis.contains(.reverse)
    if reversed {
      glyph.paint.foreground = .color(paper)
    } else {
      glyph.paint.background = .color(paper)
    }
    if seam, glyph.character == " ", glyph.link == nil {
      if abs(nx) > 2 * abs(ny) {
        glyph.character = "│"
      } else if abs(ny) > 2 * abs(nx) {
        glyph.character = "─"
      } else {
        glyph.character = nx * ny > 0 ? "╱" : "╲"
      }
      if reversed {
        glyph.paint.background = .color(Self.silver)
      } else {
        glyph.paint.foreground = .color(Self.silver)
      }
    }
    return .glyph(glyph)
  }
}
