import SwiftTUIViews

#if canImport(Darwin)
  import Darwin
#elseif canImport(Glibc)
  import Glibc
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

  /// Coincident drops of the same wavelength share this geometry at a given ray.
  fileprivate struct Geometry {
    let delta: SIMD2<Double>
    let distance: Double
    let radialDistance: Double
    let travelLimit: Double

    init(_ wave: RippleWave, at point: SIMD2<Double>, size: SIMD2<Double>) {
      let center = SIMD2(wave.origin.x, wave.origin.y) * size
      delta = point - center
      let reach = hypot(max(center.x, size.x - center.x), max(center.y, size.y - center.y))
      travelLimit = reach + 0.65 * wave.wavelength
      // A finite-size impact has a horizontal tangent at the origin.
      let core = 0.16 * wave.wavelength
      distance = sqrt(delta.x * delta.x + delta.y * delta.y + core * core)
      radialDistance = distance - core
    }
  }

  fileprivate func slope(in geometry: Geometry) -> SIMD2<Double> {
    let radius = progress * geometry.travelLimit
    let offset = geometry.radialDistance - radius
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
    return derivative * geometry.delta / geometry.distance
  }
}

/// One water surface and light for all the disturbances on a mounted view.
struct WaterRipple: CellLayerKernel {
  let waves: [RippleWave]
  private let sharedOrigin: RippleWave?

  init(waves: [RippleWave]) {
    self.waves = waves
    if let first = waves.first, waves.count > 1,
      waves.dropFirst().allSatisfy({
        $0.origin == first.origin && $0.wavelength == first.wavelength
      })
    {
      sharedOrigin = first
    } else {
      sharedOrigin = nil
    }
  }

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
    var slope = SIMD2<Double>.zero
    var nz = 1.0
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
    var paperPoint = point
    var centerPaper: Color?
    if dx != 0 || dy != 0, glyph.width == 1, glyph.link == nil {
      let target = CellPoint(x: point.x + dx, y: point.y + dy)
      if case .glyph(let neighbor) = source.sample(at: target), neighbor.width == 1,
        neighbor.link == nil
      {
        centerPaper = glyph.opaquePaper
        paperPoint = target
        glyph = neighbor
      }
    }
    if glyph.width == 1, glyph.link == nil, let paper = glyph.opaquePaper {
      let reversed = glyph.emphasis.contains(.reverse)
      let samples = Paper(
        point: point, center: centerPaper ?? paper, target: paperPoint, fallback: paper)
      // An undecorated painted space can carry two independently lit samples.
      // Use its ink for the upper half only where the two display colors differ.
      if glyph.character == " ", glyph.emphasis.subtracting(.reverse).isEmpty,
        glyph.underline == nil, glyph.strikethrough == nil
      {
        func halfColor(_ half: Int) -> Color {
          let offsetY = (Double(half) - 0.5) * 0.5 * aspect
          let sample = optics(at: center + SIMD2(0, offsetY), size: size, aspect: aspect)
          let base = samples.refracted(ray: sample, half: half, source: source)
          let light = illumination(sample)
          if light == 0 { return base }
          // Specular reflection adds light energy in proportion to illumination.
          return base.interpolated(
            to: light > 0 ? Self.lightColor : .black,
            progress: abs(light), method: .linearLight)
        }
        let top = halfColor(0)
        let bottom = halfColor(1)
        if top != bottom {
          glyph.character = "▀"
          if reversed {
            glyph.paint.background = .color(top)
          } else {
            glyph.paint.foreground = .color(top)
          }
        }
        if reversed {
          glyph.paint.foreground = .color(bottom)
        } else {
          glyph.paint.background = .color(bottom)
        }
        return .glyph(glyph)
      }
      // Letterforms snap to a whole glyph. Interpolate the paper beneath them.
      let base = samples.refracted(ray: ray, source: source)
      if reversed {
        glyph.paint.foreground = .color(base)
      } else {
        glyph.paint.background = .color(base)
      }
    }
    let light = illumination(ray)
    if light != 0 {
      glyph.illuminate(
        with: light > 0 ? Self.lightColor : .black,
        ink: abs(light), paper: abs(light), in: context)
    }
    return .glyph(glyph)
  }

  private func optics(at point: SIMD2<Double>, size: SIMD2<Double>, aspect: Double) -> Optics {
    var slope = SIMD2<Double>.zero
    let common = sharedOrigin.map { RippleWave.Geometry($0, at: point, size: size) }
    for wave in waves {
      slope += wave.slope(in: common ?? RippleWave.Geometry(wave, at: point, size: size))
    }
    guard slope != .zero else { return Optics() }
    let sx = slope.x
    let sy = slope.y
    let nz = 1 / sqrt(1 + sx * sx + sy * sy)
    // Snell's law for an incident vertical ray from air into water (n = 1.333).
    // Intersect the transmitted ray with the plane at the water depth.
    let eta = 1 / 1.333
    let bend = sqrt(1 - eta * eta * (1 - nz * nz)) - eta * nz
    let scale = Self.depth * bend * nz / (eta + bend * nz)
    return Optics(dx: scale * sx, dy: scale * sy / aspect, slope: slope, nz: nz)
  }

  // Painted spaces use the center ray only to choose a glyph. Light just the two visible halves.
  private func illumination(_ ray: Optics) -> Double {
    guard ray.slope != .zero else { return 0 }
    let sx = ray.slope.x
    let sy = ray.slope.y
    let nz = ray.nz
    let nDotL = (Self.lightZ - sx * Self.lightX - sy * Self.lightY) * nz
    let nDotH = max(0, (nDotL + nz) / Self.halfVectorLength)
    // Remove the reflection of the undisturbed plane from the feedback pass.
    let glint = pow(nDotH, Self.gloss) - Self.flatReflection
    let light = Self.shading * (nDotL - Self.lightZ) + Self.specular * glint
    return min(1, max(-1, light))
  }

  /// The center and displaced glyph are already known in this immutable layer.
  private struct Paper {
    let point: CellPoint
    let center: Color
    let target: CellPoint
    let fallback: Color

    func refracted(ray: Optics, half: Int? = nil, source: CellLayer) -> Color {
      guard ray.dx != 0 || ray.dy != 0 else { return fallback }
      let sampleY = half.map { Double($0) + 2 * ray.dy } ?? ray.dy
      let left = Int(floor(ray.dx))
      let top = Int(floor(sampleY))
      let u = ray.dx - Double(left)
      let v = sampleY - Double(top)
      let bounds = source.bounds
      func column(_ x: Int) -> Int {
        min(bounds.maxX - 1, max(bounds.origin.x, point.x + x))
      }
      func row(_ y: Int) -> Int {
        min(bounds.maxY - 1, max(bounds.origin.y, point.y + (half == nil ? y : y >> 1)))
      }
      func color(_ x: Int, _ y: Int) -> Color {
        let sample = CellPoint(x: x, y: y)
        if sample == point { return center }
        if sample == target { return fallback }
        guard case .glyph(let glyph) = source.sample(at: sample), glyph.width == 1,
          glyph.link == nil, let paper = glyph.opaquePaper
        else { return fallback }
        return paper
      }
      // Bilinear resampling averages pixel energy across reflected rays.
      func mix(_ a: Color, _ b: Color, _ amount: Double) -> Color {
        a == b ? a : a.interpolated(to: b, progress: amount, method: .linearLight)
      }
      // A pair of half rows can occupy one cell. Clamping can also collapse either axis.
      let x0 = column(left)
      let x1 = column(left + 1)
      func horizontal(_ y: Int) -> Color {
        let a = color(x0, y)
        if u == 0 || x0 == x1 { return a }
        return mix(a, color(x1, y), u)
      }
      let y0 = row(top)
      let y1 = row(top + 1)
      let a = horizontal(y0)
      if v == 0 || y0 == y1 { return a }
      return mix(a, horizontal(y1), v)
    }
  }
}

extension CellGlyph {
  fileprivate var opaquePaper: Color? {
    let paper = emphasis.contains(.reverse) ? paint.foreground : paint.background
    guard paint.coverage == 1, case .color(let color) = paper, color.alpha == 1 else { return nil }
    return color
  }
}
