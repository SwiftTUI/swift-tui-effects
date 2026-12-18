import SwiftTUIEffects
import SwiftTUIRuntime
import Testing

@Suite("Ambient lighting") @MainActor
struct AmbientShaderTests {
  private let size = ProposedSize(width: 21, height: 11)

  private func draw(_ view: some View) -> [[RasterCell]] {
    let frame = DefaultRenderer().render(view, proposal: size)
    #expect(frame.diagnostics.runtime.issues.isEmpty)
    return frame.rasterSurface.cells
  }

  @Test("A quarter turn carries the radar beam from north to east")
  func beamPosition() {
    let field = Text(" ").frame(width: 21, height: 11).background(.black)
    func green(_ frame: [[RasterCell]], x: Int, y: Int) -> Double {
      frame[y][x].style?.backgroundColor?.green ?? 0
    }
    let north = draw(field.ambientEffect(.radar, phase: 0))
    let east = draw(field.ambientEffect(.radar, phase: 0.25))
    #expect(green(north, x: 10, y: 2) > green(east, x: 10, y: 2) + 0.2)
    #expect(green(east, x: 16, y: 5) > green(north, x: 16, y: 5) + 0.2)
  }

  @Test("Caustics refracts the lower chart while the foreground label stays sharp")
  func caustics() {
    func tank(active: Bool) -> some View {
      ZStack {
        VStack(spacing: 0) {
          ForEach(0..<7, id: \.self) { _ in Text("012345678901234567890") }
        }
        .foregroundStyle(.white).background(.blue)
        if active {
          Text("BUOY").bold().background(.black).frame(width: 15, height: 5)
            .ambientEffect(.caustics, phase: 0.25)
        } else {
          Text("BUOY").bold().background(.black).frame(width: 15, height: 5)
        }
      }
    }

    let plain = draw(tank(active: false))
    let lit = draw(tank(active: true))
    var displaced = 0
    for y in plain.indices {
      for x in plain[y].indices {
        let original = plain[y][x]
        if "BUOY".contains(original.character) || x < 3 || x > 17 {
          #expect(lit[y][x] == original)
        } else if lit[y][x].character != original.character {
          #expect(lit[y][x].character.isNumber && original.character.isNumber)
          displaced += 1
        }
      }
    }
    #expect(displaced > 0)
  }

  @Test("Ambient lighting follows painted glyphs, preserving holes, links and wide tails")
  func glyphsAndHoles() {
    let destination = LinkDestination("https://example.com/ridge")
    let label = Link(Text("Ridge 界").bold().underline(), destination: destination)
      .frame(width: 17, height: 7)
    let plain = draw(label)
    for effect in [AmbientEffect.aurora, .radar] {
      let lit = draw(label.ambientEffect(effect, phase: 0.125))
      #expect(lit != plain)
      for y in plain.indices {
        for x in plain[y].indices {
          let cell = lit[y][x]
          let original = plain[y][x]
          #expect(cell.character == original.character)
          #expect(cell.spanWidth == original.spanWidth)
          #expect(cell.continuationLeadX == original.continuationLeadX)
          #expect(cell.hyperlink == original.hyperlink)
          #expect(cell.style?.emphasis == original.style?.emphasis)
          if original.style == nil && original.hyperlink == nil {
            #expect(cell == original)
          }
        }
      }
      #expect(lit.flatMap { $0 }.contains { $0.spanWidth == 2 && $0.hyperlink != nil })
    }
  }
}
