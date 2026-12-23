import SwiftTUIRuntime
import Testing

@testable import SwiftTUIEffects

@MainActor
@Suite("Water ripple sampling")
struct RippleSamplingTests {
  /// Red identifies the source column, green the row. The middle stripe
  /// lets a displaced letter and a split space draw over the same paper.
  private func frame(_ waves: [RippleWave], reversed: Bool = false) -> [[RasterCell]] {
    let board = Text(" ").frame(width: 9, height: 5).background(.black)
      .layerEffect(maxSampleOffset: .zero) { point, _, _ in
        let color = Color(red: Double(point.x) / 8, green: Double(point.y) / 4, blue: 0.3)
        let paint = CellPaint(
          foreground: .color(reversed ? color : .white),
          background: .color(reversed ? .white : color))
        let character: Character = point.y == 2 ? "R" : " "
        return .glyph(CellGlyph(character, paint: paint, emphasis: reversed ? .reverse : []))
      }
    let view = FeedbackEffect.ripple.frame(for: board, progress: 0, enabled: true, waves: waves)
    let result = DefaultRenderer().render(view, proposal: .init(width: 9, height: 5))
    #expect(result.diagnostics.runtime.issues.isEmpty)
    return result.rasterSurface.cells
  }

  @Test("Refraction clamps both halves to the edges and moves a whole letter over mixed paper")
  func clampedSamples() {
    let cells = frame([RippleWave(.init(), progress: 0.54)])
    // These are the displayed sRGB bytes from the four-tap bilinear sampler.
    func check(_ x: Int, _ y: Int, _ glyph: Character, _ ink: String, _ paper: String) {
      let cell = cells[y][x]
      #expect(cell.character == glyph)
      #expect(cell.style?.foregroundColor?.hexString() == ink)
      #expect(cell.style?.backgroundColor?.hexString() == paper)
    }

    check(0, 0, "▀", "#000049", "#000049")
    check(8, 0, "▀", "#FC004C", "#FD004C")
    check(0, 4, "▀", "#00FC4C", "#00FD4C")
    check(8, 4, "▀", "#FDFE6A", "#FDFE69")
    check(2, 1, "▀", "#58505A", "#72856D")
    check(3, 1, "R", "#FDFEFF", "#807D69")
    check(8, 2, "R", "#FFFFFF", "#FF8354")
  }

  @Test("Reverse video exchanges the stored channels while preserving every displayed sample")
  func reverseVideo() {
    let waves = [RippleWave(.init(), progress: 0.28)]
    let regular = frame(waves)
    let reversed = frame(waves, reversed: true)
    for (a, b) in zip(regular.joined(), reversed.joined()) {
      #expect(a.character == b.character)
      #expect(b.style?.emphasis.contains(.reverse) == true)
      #expect(a.style?.foregroundColor == b.style?.backgroundColor)
      #expect(a.style?.backgroundColor == b.style?.foregroundColor)
    }
  }

  @Test("An off-center zero-amplitude drop leaves overlapping waves of different ages unchanged")
  func coincidentWaves() {
    let first = RippleWave(.init(), progress: 0.53)
    let second = RippleWave(.init(amplitude: 2, wake: 1.5), progress: 0.23)
    let flat = RippleWave(.init(amplitude: 0, wavelength: 4), origin: .topLeading, progress: 0.12)
    let together = frame([first, second])
    #expect(together != frame([first]))
    #expect(together != frame([second]))
    #expect(together == frame([first, second, flat]))
  }
}
