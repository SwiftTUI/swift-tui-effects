import SwiftTUIEffects
import SwiftTUIRuntime
import Testing

@MainActor @Suite("Halftone screen")
struct HalftoneTests {
  @Test("Dark paper takes more ink than light paper while lettering keeps its shape")
  func toneAndPhase() {
    func printStrip(phase: Double) -> [RasterCell] {
      let strip = HStack(spacing: 0) {
        Text("    ").background(.black)
        Text("    ").background(Color(white: 0.5))
        Text("    ").background(.white)
        Text("印").background(.black)
      }
      return DefaultRenderer().render(
        strip.ambientEffect(.halftone, phase: phase), proposal: .init(width: 14, height: 1)
      ).rasterSurface.cells[0]
    }
    let fixed = printStrip(phase: 0)
    #expect(fixed[0..<4].allSatisfy { $0.character == "⣿" })
    #expect(fixed[8..<12].allSatisfy { $0.character == " " })
    #expect(fixed[12].character == "印")
    #expect(fixed[12].spanWidth == 2 && fixed[13].continuationLeadX == 12)
    #expect(Array(fixed[4..<8]) != Array(printStrip(phase: 0.5)[4..<8]))
    #expect(fixed == printStrip(phase: 1))
  }
}
