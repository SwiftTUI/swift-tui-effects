import Foundation
import SwiftTUIViews

/// A radial wave packet on a height field, observed straight down through air.
struct WaterRipple: CellLayerKernel {
  let configuration: RippleConfiguration
  let progress: Double
  private let lightX: Double
  private let lightY: Double
  private let lightZ: Double
  private let halfVectorLength: Double
  private let gloss: Double
  private let flatReflection: Double
  private let gain: Double

  init(configuration: RippleConfiguration, progress: Double) {
    let water = configuration.resolved
    self.configuration = water
    self.progress = progress
    let azimuth = water.lightAzimuth * .pi / 180
    let elevation = water.lightElevation * .pi / 180
    lightX = cos(azimuth) * cos(elevation)
    lightY = sin(azimuth) * cos(elevation)
    lightZ = sin(elevation)
    halfVectorLength = sqrt(2 + 2 * lightZ)
    gloss = max(1, 2 / (water.roughness * water.roughness) - 2)
    flatReflection = pow((1 + lightZ) / halfVectorLength, gloss)
    func fade(_ value: Double) -> Double {
      let t = min(1, max(0, value))
      return t * t * (3 - 2 * t)
    }
    gain = water.amplitude * fade(progress / 0.07) * fade((1 - progress) / 0.18)
  }

  private struct Optics {
    var dx = 0.0
    var dy = 0.0
    var light = 0.0
  }

  func shade(at point: CellPoint, in source: CellLayer, context: CellEffectContext) -> CellSample {
    let original = source.sample(at: point)
    guard gain > 0, case .glyph(var glyph) = original else { return original }
    let water = configuration
    let bounds = context.sourceBounds
    let aspect = max(RippleConfiguration.minimumAspect, context.cellPixelMetrics.aspectRatio)
    let width = Double(bounds.size.width)
    let height = Double(bounds.size.height) * aspect
    let cx = width * water.origin.x
    let cy = height * water.origin.y
    let reach = hypot(max(cx, width - cx), max(cy, height - cy))
    let radius = progress * (reach + 0.65 * water.wavelength)
    let x = Double(point.x - bounds.origin.x) + Double(glyph.width) / 2 - cx
    let y = (Double(point.y - bounds.origin.y) + 0.5) * aspect - cy

    let ray = optics(x: x, y: y, radius: radius, aspect: aspect)
    let dx = Int(ray.dx.rounded())
    let dy = Int(ray.dy.rounded())
    if dx != 0 || dy != 0, glyph.width == 1, glyph.link == nil,
      case .glyph(let neighbor) = source.sample(at: .init(x: point.x + dx, y: point.y + dy)),
      neighbor.width == 1, neighbor.link == nil
    {
      glyph = neighbor
    }
    if glyph.width == 1, glyph.link == nil, let paper = glyph.opaquePaper {
      let reversed = glyph.emphasis.contains(.reverse)
      let inkKey = reversed ? \CellPaint.background : \CellPaint.foreground
      let paperKey = reversed ? \CellPaint.foreground : \CellPaint.background
      // An undecorated painted space can carry two independently lit samples.
      // Use its ink for the upper half only where the two display colors differ.
      if glyph.character == " ", glyph.emphasis.subtracting(.reverse).isEmpty,
        glyph.underline == nil, glyph.strikethrough == nil
      {
        func halfColor(_ half: Int) -> Color {
          let offsetY = (Double(half) - 0.5) * 0.5 * aspect
          let sample = optics(x: x, y: y + offsetY, radius: radius, aspect: aspect)
          let base = refractedPaper(paper, at: point, ray: sample, half: half, source: source)
          if sample.light == 0 { return base }
          return base.mixed(
            with: sample.light > 0 ? water.lightColor : .black,
            amount: abs(sample.light), method: .linearLight)
        }
        let top = halfColor(0)
        let bottom = halfColor(1)
        if top != bottom {
          glyph.character = "▀"
          glyph.paint[keyPath: inkKey] = .color(top)
        }
        glyph.paint[keyPath: paperKey] = .color(bottom)
        return .glyph(glyph)
      }
      // Letterforms snap to a whole glyph. Interpolate the paper beneath them.
      glyph.paint[keyPath: paperKey] = .color(
        refractedPaper(paper, at: point, ray: ray, source: source))
    }
    if ray.light != 0 {
      glyph.illuminate(
        with: ray.light > 0 ? water.lightColor : .black,
        ink: abs(ray.light), paper: abs(ray.light), in: context)
    }
    return .glyph(glyph)
  }

  private func optics(x: Double, y: Double, radius: Double, aspect: Double) -> Optics {
    let water = configuration
    // A finite-size impact has a horizontal tangent at the origin.
    let core = 0.16 * water.wavelength
    let distance = sqrt(x * x + y * y + core * core)
    let offset = distance - core - radius
    let sigma = water.wavelength * (offset > 0 ? 0.44 : water.wake)
    let z = offset / sigma
    guard abs(z) < 3.5 else { return Optics() }

    // h = A exp(-z²/2) cos(phase). Differentiate both the envelope and
    // the carrier. The crests advance through their slower-moving packet.
    // Geometric spreading and damping reduce the launch amplitude with travel.
    let travel = radius / water.wavelength
    let amplitude = gain * exp(-0.5 * z * z - water.damping * travel) / sqrt(1 + 0.32 * travel)
    let k = 2 * Double.pi / water.wavelength
    let phase = k * (offset - water.dispersion * radius)
    let derivative = -amplitude * (k * sin(phase) + z / sigma * cos(phase))
    let sx = derivative * x / distance
    let sy = derivative * y / distance
    let nz = 1 / sqrt(1 + sx * sx + sy * sy)
    let nDotL = (lightZ - sx * lightX - sy * lightY) * nz
    let nDotH = max(0, (nDotL + nz) / halfVectorLength)
    // Remove the reflection of the undisturbed plane from the feedback pass.
    let glint = pow(nDotH, gloss) - flatReflection
    let light = water.shading * (nDotL - lightZ) + water.specular * glint

    // Snell's law for an incident vertical ray from air into water (n = 1.333).
    // Intersect the transmitted ray with the plane at the configured depth.
    let eta = 1 / 1.333
    let bend = sqrt(1 - eta * eta * (1 - nz * nz)) - eta * nz
    let scale = water.depth * bend * nz / (eta + bend * nz)
    return Optics(dx: scale * sx, dy: scale * sy / aspect, light: min(1, max(-1, light)))
  }

  private func refractedPaper(
    _ original: Color, at point: CellPoint, ray: Optics, half: Int? = nil, source: CellLayer
  ) -> Color {
    guard ray.dx != 0 || ray.dy != 0 else { return original }
    let sampleY = half.map { Double($0) + 2 * ray.dy } ?? ray.dy
    let left = Int(floor(ray.dx))
    let top = Int(floor(sampleY))
    func color(_ x: Int, _ y: Int) -> Color {
      let row = half == nil ? y : y >> 1
      let bounds = source.bounds
      let sample = CellPoint(
        x: min(bounds.maxX - 1, max(bounds.origin.x, point.x + x)),
        y: min(bounds.maxY - 1, max(bounds.origin.y, point.y + row)))
      guard case .glyph(let glyph) = source.sample(at: sample), glyph.width == 1, glyph.link == nil,
        let paper = glyph.opaquePaper
      else { return original }
      return paper
    }
    func mix(_ a: Color, _ b: Color, _ amount: Double) -> Color {
      a == b ? a : a.mixed(with: b, amount: amount, method: .linearLight)
    }
    let u = ray.dx - Double(left)
    let v = sampleY - Double(top)
    let a = mix(color(left, top), color(left + 1, top), u)
    let b = mix(color(left, top + 1), color(left + 1, top + 1), u)
    return mix(a, b, v)
  }
}

extension CellGlyph {
  fileprivate var opaquePaper: Color? {
    let paper = emphasis.contains(.reverse) ? paint.foreground : paint.background
    guard paint.coverage == 1, case .color(let color) = paper, color.alpha == 1 else { return nil }
    return color
  }
}
