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

/// One wave packet sampled at a specific age. The slope of the height field
/// is a vector so disturbances from different origins can interfere.
struct RippleWave: Equatable, Sendable {
  let origin: UnitPoint
  let progress: Double
  let wavelength: Double
  let wake: Double
  let gain: Double

  init(_ configuration: RippleConfiguration, origin: UnitPoint = .center, progress: Double) {
    let water = configuration.resolved
    self.origin = origin
    wavelength = water.wavelength
    wake = water.wake
    self.progress = progress
    func fade(_ value: Double) -> Double {
      let t = min(1, max(0, value))
      return t * t * (3 - 2 * t)
    }
    gain = water.amplitude * fade(progress / 0.07) * fade((1 - progress) / 0.18)
  }

  func slope(at point: SIMD2<Double>, size: SIMD2<Double>) -> SIMD2<Double> {
    let center = SIMD2(origin.x, origin.y) * size
    let delta = point - center
    let reach = hypot(max(center.x, size.x - center.x), max(center.y, size.y - center.y))
    let radius = progress * (reach + 0.65 * wavelength)
    // A finite-size impact has a horizontal tangent at the origin.
    let core = 0.16 * wavelength
    let distance = sqrt(delta.x * delta.x + delta.y * delta.y + core * core)
    let offset = distance - core - radius
    let sigma = wavelength * (offset > 0 ? 0.44 : wake)
    let z = offset / sigma
    guard abs(z) < 3.5 else { return .zero }

    // Differentiate both the envelope and carrier of h = A exp(-z²/2) cos(phase).
    let damping = 0.25
    let travel = radius / wavelength
    let amplitude = gain * exp(-0.5 * z * z - damping * travel) / sqrt(1 + 0.32 * travel)
    let k = 2 * Double.pi / wavelength
    let phase = k * offset  // Zero dispersion keeps crests moving with the envelope.
    let derivative = -amplitude * (k * sin(phase) + z / sigma * cos(phase))
    return derivative * delta / distance
  }
}

/// One water surface and light for all the disturbances on a mounted view.
struct WaterRipple: CellLayerKernel {
  let waves: [RippleWave]

  private static let depth = 15.0
  private static let specular = 0.06
  private static let roughness = 0.17
  private static let shading = 0.21
  private static let lightColor = Color(red: 0.886, green: 0.969, blue: 1)
  private static let azimuth = 225 * Double.pi / 180
  private static let elevation = 48 * Double.pi / 180
  private static let lightX = cos(azimuth) * cos(elevation)
  private static let lightY = sin(azimuth) * cos(elevation)
  private static let lightZ = sin(elevation)
  private static let halfVectorLength = sqrt(2 + 2 * lightZ)
  private static let gloss = 2 / (roughness * roughness) - 2
  private static let flatReflection = pow((1 + lightZ) / halfVectorLength, gloss)

  // Include the bilinear footprint at the greatest refraction depth and smallest cell aspect.
  private static let minimumAspect = 0.25
  static let sampleOffset = CellSampleOffset.cells(
    x: Int(depth.rounded(.up)) + 1, y: Int((depth / minimumAspect).rounded(.up)) + 1)

  private struct Optics {
    var dx = 0.0
    var dy = 0.0
    var light = 0.0
  }

  func shade(at point: CellPoint, in source: CellLayer, context: CellEffectContext) -> CellSample {
    let original = source.sample(at: point)
    guard !waves.isEmpty, case .glyph(var glyph) = original else { return original }
    let bounds = context.sourceBounds
    let aspect = max(Self.minimumAspect, context.cellPixelMetrics.aspectRatio)
    let size = SIMD2(Double(bounds.size.width), Double(bounds.size.height) * aspect)
    let center = SIMD2(
      Double(point.x - bounds.origin.x) + Double(glyph.width) / 2,
      (Double(point.y - bounds.origin.y) + 0.5) * aspect)
    let ray = optics(at: center, size: size, aspect: aspect)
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
          let sample = optics(at: center + SIMD2(0, offsetY), size: size, aspect: aspect)
          let base = refractedPaper(paper, at: point, ray: sample, half: half, source: source)
          if sample.light == 0 { return base }
          return base.mixed(
            with: sample.light > 0 ? Self.lightColor : .black,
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
        with: ray.light > 0 ? Self.lightColor : .black,
        ink: abs(ray.light), paper: abs(ray.light), in: context)
    }
    return .glyph(glyph)
  }

  private func optics(at point: SIMD2<Double>, size: SIMD2<Double>, aspect: Double) -> Optics {
    var slope = SIMD2<Double>.zero
    for wave in waves { slope += wave.slope(at: point, size: size) }
    guard slope != .zero else { return Optics() }
    let sx = slope.x
    let sy = slope.y
    let nz = 1 / sqrt(1 + sx * sx + sy * sy)
    let nDotL = (Self.lightZ - sx * Self.lightX - sy * Self.lightY) * nz
    let nDotH = max(0, (nDotL + nz) / Self.halfVectorLength)
    // Remove the reflection of the undisturbed plane from the feedback pass.
    let glint = pow(nDotH, Self.gloss) - Self.flatReflection
    let light = Self.shading * (nDotL - Self.lightZ) + Self.specular * glint

    // Snell's law for an incident vertical ray from air into water (n = 1.333).
    // Intersect the transmitted ray with the plane at the water depth.
    let eta = 1 / 1.333
    let bend = sqrt(1 - eta * eta * (1 - nz * nz)) - eta * nz
    let scale = Self.depth * bend * nz / (eta + bend * nz)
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
