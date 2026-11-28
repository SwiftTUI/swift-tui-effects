import SwiftTUI
@_spi(Testing) import SwiftTUITestSupport
import Testing

@testable import EffectGallery

@Suite("Gallery controls") @MainActor
struct GalleryTests {
  private typealias Terminal = RunLoopTestHarness<GalleryScreen>

  private func gallery(width: Int = 90, height: Int = 32) throws -> Terminal {
    try Terminal(size: .init(width: width, height: height)) { GalleryScreen(initial: .aurora) }
  }

  private func click(_ text: String, in terminal: Terminal) throws {
    let row = try #require(terminal.lines.firstIndex { $0.contains(text) })
    let line = terminal.lines[row]
    let range = try #require(line.range(of: text))
    let column = line.distance(from: line.startIndex, to: range.lowerBound)
    let point = Point(x: Double(column), y: Double(row))
    try terminal.send(MouseEvent(kind: .down(.primary), location: point))
    try terminal.send(MouseEvent(kind: .up(.primary), location: point))
  }

  @Test("Arrow keys browse every stage and wrap in both directions")
  func browse() throws {
    let terminal = try gallery()
    defer { terminal.shutdown() }
    for effect in GalleryEffect.allCases {
      #expect(terminal.lines.contains { $0.contains(effect.caption) })
      try terminal.press(KeyPress(.arrowDown))
    }
    #expect(terminal.lines.contains { $0.contains(GalleryEffect.aurora.caption) })
    try terminal.press(KeyPress(.arrowUp))
    #expect(terminal.lines.contains { $0.contains(GalleryEffect.ripple.caption) })
  }

  @Test("Scrub holds a sample, speed is selectable, and the stage resumes or stops")
  func transportControls() throws {
    let terminal = try gallery()
    defer { terminal.shutdown() }
    func shows(_ text: String) -> Bool { terminal.lines.contains { $0.contains(text) } }

    try terminal.press(KeyPress(.arrowRight))
    #expect(shows("HOLD"))
    let phaseLine = try #require(terminal.lines.first { $0.contains("PHASE") })
    try terminal.press(KeyPress(.arrowRight))
    #expect(!terminal.lines.contains(phaseLine))
    try click("2×", in: terminal)
    #expect(shows("[2×]"))
    try terminal.press(KeyPress(.space))
    #expect(shows("PLAYING"))
    try click("NORTH RIDGE", in: terminal)
    #expect(shows("STOPPED"))

    try click("Jelly", in: terminal)
    try terminal.press(KeyPress(.character("c")))
    #expect(shows("[easeIn]"))
    try terminal.press(KeyPress(.arrowLeft))
    let held = try #require(terminal.lines.first { $0.contains("PHASE") })
    try click("easeOut", in: terminal)
    #expect(shows("[easeOut]"))
    #expect(terminal.lines.contains(held))
  }

  @Test("The phase track holds a dragged sample and a short catalog can scroll to Ripple")
  func pointerControls() throws {
    let terminal = try gallery(width: 80, height: 16)
    defer { terminal.shutdown() }
    let row = try #require(terminal.lines.firstIndex { $0.contains("PHASE") })
    let cells = terminal.frame.cells[row]
    let track = cells.indices.filter { "━●─".contains(cells[$0].character) }
    let first = try #require(track.first)
    let last = try #require(track.last)
    let begin = Point(x: Double(first), y: Double(row))
    let end = Point(x: Double(last), y: Double(row))
    try terminal.send(MouseEvent(kind: .down(.primary), location: begin))
    try terminal.send(MouseEvent(kind: .dragged(.primary), location: end))
    try terminal.send(MouseEvent(kind: .up(.primary), location: end))
    #expect(terminal.lines[row].contains("100%"))
    #expect(terminal.lines.contains { $0.contains("HOLD") })
    try terminal.send(
      MouseEvent(kind: .scrolled(deltaX: 0, deltaY: 12), location: Point(x: 4, y: 5)))
    try click("Ripple", in: terminal)
    #expect(terminal.lines.contains { $0.contains(".ripple") })
  }

  @Test("The seat map starts flat, tuning preserves rest, and a seat can enter and leave")
  func rippleStage() throws {
    let terminal = try Terminal(size: .init(width: 80, height: 24)) {
      GalleryScreen(initial: .ripple)
    }
    defer { terminal.shutdown() }
    func shows(_ text: String) -> Bool { terminal.lines.contains { $0.contains(text) } }
    let seatRow = try #require(terminal.lines.firstIndex { $0.contains("A1") })
    let baseline = terminal.frame.cells[seatRow]
    #expect(shows("STOPPED") && shows("0%"))
    try terminal.press(KeyPress(.character(".")))
    #expect(shows("STOPPED") && terminal.frame.cells[seatRow] == baseline)
    try terminal.press(KeyPress(.character("]")))
    #expect(shows("Wavelength"))
    try terminal.press(KeyPress(.character("r")))
    try click("A1", in: terminal)
    #expect(shows("PLAYING"))
    // Hold the endpoint so the reservation transition can settle independently.
    let trackRow = try #require(terminal.lines.firstIndex { $0.contains("PHASE") })
    let end = try #require(
      terminal.frame.cells[trackRow].lastIndex { "━●─".contains($0.character) })
    func holdEndpoint() throws {
      let point = Point(x: Double(end), y: Double(trackRow))
      try terminal.send(MouseEvent(kind: .down(.primary), location: point))
      try terminal.send(MouseEvent(kind: .up(.primary), location: point))
      try terminal.advance(by: .milliseconds(400))
    }
    try holdEndpoint()
    #expect(shows("100%") && shows("✓ A1"))
    try terminal.press(KeyPress(.space))
    try holdEndpoint()
    #expect(!shows("✓ A1"))
    #expect(terminal.frame.cells[seatRow] == baseline)
    for _ in 0..<10 { try terminal.press(KeyPress(.arrowLeft)) }
    let refracted = terminal.frame.cells[seatRow]
    #expect(refracted != baseline)
    try terminal.press(KeyPress(.character(".")))
    #expect(shows("50%") && terminal.frame.cells[seatRow] != refracted)
  }

  @Test("A small terminal keeps the stage, scrubber and browse keys")
  func narrow() throws {
    let terminal = try gallery(width: 46, height: 16)
    defer { terminal.shutdown() }
    #expect(!terminal.lines.contains { $0.contains("EFFECT CATALOG") })
    #expect(terminal.lines.contains { $0.contains("PHASE") })
    #expect(terminal.lines.contains { $0.contains("q quit") })
    try terminal.press(KeyPress(.arrowDown))
    #expect(terminal.lines.contains { $0.contains(".radar") })
  }

  @Test("A pointer selection and the next keyboard command reach the same stage")
  func selectWithMouse() throws {
    let terminal = try gallery()
    defer { terminal.shutdown() }
    try click("Radar", in: terminal)
    #expect(terminal.lines.contains { $0.contains(".radar") })
    try terminal.press(KeyPress(.arrowDown))
    #expect(terminal.lines.contains { $0.contains(".caustics") })
  }
}
