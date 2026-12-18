import SwiftTUIEffects
import SwiftTUIRuntime
import Testing

@MainActor
@Suite("Atmospheric effects")
struct AtmosphereTests {
  private func draw(_ view: some View, width: Int, height: Int) -> [[RasterCell]] {
    let frame = DefaultRenderer().render(view, proposal: .init(width: width, height: height))
    #expect(frame.diagnostics.runtime.issues.isEmpty)
    return frame.rasterSurface.cells
  }

  @Test("Heat haze bends rows in opposite directions within a two-column read")
  func bendingColumns() {
    let rows = VStack(alignment: .leading, spacing: 0) {
      ForEach(0..<8, id: \.self) { _ in Text("ABCDEFGHIJKLMNOPQRSTUVWX") }
    }
    let a = draw(rows.ambientEffect(.heatHaze, phase: 0.2), width: 24, height: 8)
    let b = draw(rows.ambientEffect(.heatHaze, phase: 0.7), width: 24, height: 8)
    let alphabet = Array("ABCDEFGHIJKLMNOPQRSTUVWX")
    var shifts: Set<Int> = []
    for row in a {
      for (column, cell) in row.enumerated() {
        let index = alphabet.firstIndex(of: cell.character)
        #expect(index != nil)
        if let index { shifts.insert(index - column) }
      }
    }
    #expect(shifts == [-2, -1, 0, 1, 2])
    #expect(a.map { $0.map(\.character) } != b.map { $0.map(\.character) })
  }

  @Test("A moving beam excites and fades alternate rows of green phosphor")
  func scanHead() throws {
    let panel = VStack(spacing: 0) {
      ForEach(0..<8, id: \.self) { _ in Text("MONITOR") }
    }.foregroundStyle(.white).background(.black)
    let first = draw(panel.ambientEffect(.phosphor, phase: 2.5 / 8), width: 7, height: 8)
    let later = draw(panel.ambientEffect(.phosphor, phase: 6.5 / 8), width: 7, height: 8)
    let head = try #require(first[2][0].style?.foregroundColor)
    let after = try #require(later[2][0].style?.foregroundColor)
    let dimLine = try #require(first[1][0].style?.foregroundColor)
    #expect(head.green > after.green && head.green > dimLine.green)
    #expect(head.green > head.red && head.green > head.blue)
    #expect(first[2][0].character == "M" && later[2][0].character == "M")
  }

  @Test("Seeded stars and connecting threads drift through the openings around a linked label")
  func constellationField() {
    let label = Link(
      Text("TRACK 界").bold(), destination: LinkDestination("https://example.com/track")
    )
    .frame(width: 31, height: 11)
    let plain = draw(label, width: 31, height: 11)
    func sky(seed: UInt64, phase: Double) -> [[RasterCell]] {
      draw(label.ambientEffect(.constellation(seed: seed), phase: phase), width: 31, height: 11)
    }
    let frame = sky(seed: 9, phase: 0.25)
    #expect(frame == sky(seed: 9, phase: 1.25))
    #expect(frame != sky(seed: 9, phase: 0.5))
    #expect(frame != sky(seed: 17, phase: 0.25))
    var starCells = 0
    var threadCells = 0
    for y in frame.indices {
      for x in frame[y].indices {
        let cell = frame[y][x]
        if plain[y][x].hyperlink != nil {
          #expect(cell == plain[y][x])
        } else if let scalar = cell.character.unicodeScalars.first,
          (0x2801...0x28ff).contains(scalar.value)
        {
          if cell.style?.foregroundColor == Color(hexRGB: 0xd2ebff) { starCells += 1 }
          if cell.style?.foregroundColor == Color(hexRGB: 0x637fbe) { threadCells += 1 }
        }
      }
    }
    #expect(starCells >= 6)
    #expect(threadCells > 8)
  }
}
