import SwiftTUI
import SwiftTUIEffects
import Testing

@Suite("Weather and stained glass") @MainActor
struct WeatherShaderTests {
  private let size = ProposedSize(width: 40, height: 14)
  private var field: some View {
    Text(" ").frame(width: 40, height: 14).background(.black)
  }

  private func draw(_ view: some View, proposal: ProposedSize? = nil) -> [[RasterCell]] {
    let result = DefaultRenderer().render(view, proposal: proposal ?? size)
    #expect(result.diagnostics.runtime.issues.isEmpty)
    return result.rasterSurface.cells
  }

  @Test("Each painted field repeats its seeded cycle and keeps a linked wide label intact")
  func cycleAndMetadata() {
    let subject = Link(
      Text("水 Pond").bold().underline(), destination: LinkDestination("https://example.com/pond")
    )
    .frame(width: 40, height: 14)
    let plain = draw(subject)
    for (a, b) in [
      (AmbientEffect.rain(seed: 23), AmbientEffect.rain(seed: 91)),
      (.fire(seed: 23), .fire(seed: 91)),
      (.stainedGlass(seed: 23), .stainedGlass(seed: 91)),
    ] {
      let phase = draw(subject.ambientEffect(a, phase: 0.375))
      #expect(phase == draw(subject.ambientEffect(a, phase: -0.625)))
      #expect(phase != draw(subject.ambientEffect(a, phase: 0.625)))
      #expect(phase != draw(subject.ambientEffect(b, phase: 0.375)))
      for (expected, actual) in zip(plain.joined(), phase.joined()) where expected.hyperlink != nil
      {
        #expect(expected.character == actual.character)
        #expect(expected.spanWidth == actual.spanWidth)
        #expect(expected.continuationLeadX == actual.continuationLeadX)
        #expect(expected.style?.emphasis == actual.style?.emphasis)
        #expect(expected.hyperlink == actual.hyperlink)
      }
    }
  }

  @Test("Rain draws sparse subcell streaks and rebound droplets along the floor")
  func rain() {
    let seed: UInt64 = 7
    let full = draw(field.ambientEffect(.rain(seed: seed), phase: 0.25))
    let taller = draw(
      Text(" ").frame(width: 40, height: 24).background(.black)
        .ambientEffect(.rain(seed: seed), phase: 0.25),
      proposal: .init(width: 40, height: 24))
    let cells = full.flatMap { $0 }
    let dots = cells.filter { (0x2801...0x28ff).contains($0.character.unicodeScalars.first!.value) }
    #expect(dots.count > 30 && dots.count < cells.count / 2)
    // Lowering the floor changes only the impact and its two rebound arcs.
    let shortGlyphs = full.map { String($0.map(\.character)) }
    let tallGlyphs = taller.map { String($0.map(\.character)) }
    #expect(shortGlyphs[..<12] == tallGlyphs[..<12])
    #expect(shortGlyphs[12..<14] != tallGlyphs[12..<14])
  }

  @Test("Fire produces distinct plumes with a dense, bright base and a broken upper edge")
  func fire() {
    let cells = draw(field.ambientEffect(.fire(seed: 81), phase: 0.125))
    let flame: Set<Character> = ["░", "▒", "▓", "█"]
    #expect(cells.last!.allSatisfy { flame.contains($0.character) })
    #expect(cells.first!.contains { $0.character == " " })
    let plumeHeights = cells[0].indices.map { x in
      cells.filter { flame.contains($0[x].character) }.count
    }
    #expect(Set(plumeHeights).count >= 4)
    #expect(flame.isSubset(of: Set(cells.joined().map(\.character))))
  }

  @Test("Stained glass draws colored panes divided by lead seams in multiple directions")
  func stainedGlass() {
    let cells = draw(field.ambientEffect(.stainedGlass(seed: 3), phase: 0.25)).flatMap { $0 }
    let marks = Set(cells.map(\.character))
    #expect(Set<Character>(["│", "─", "╱", "╲"]).isSubset(of: marks))
    let panes = cells.filter { $0.character == " " }
    #expect(panes.count > cells.count / 2)
    let colors = panes.compactMap { $0.style?.backgroundColor }
    #expect(colors.contains { $0.red > $0.green && $0.blue > $0.green })
    #expect(colors.contains { $0.green > $0.red })
  }
}
