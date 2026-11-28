import SwiftTUI
@_spi(Testing) import SwiftTUITestSupport
import Testing

@testable import SwiftTUIEffects

@MainActor
@Suite("Overlapping water ripples")
struct RippleOverlapTests {
  @Test("Retriggering preserves the old origin and age, and each drop expires on its own")
  func liveDrops() throws {
    typealias Host = RunLoopTestHarness<RippleControl>
    let size = CellSize(width: 33, height: 5)
    let both = try Host(size: size) { RippleControl() }
    let left = try Host(size: size) { RippleControl() }
    let right = try Host(size: size) { RippleControl() }
    let hosts = [both, left, right]
    defer { for host in hosts { host.shutdown() } }
    let plain = both.frame.cells
    func tick() throws { for host in hosts { try host.press(KeyPress(.character("t"))) } }
    for host in [both, left] { try host.press(KeyPress(.character("a"))) }
    try tick()
    try tick()
    for host in [both, right] { try host.press(KeyPress(.character("b"))) }
    // The second wave starts at zero slope. The left pulse is already 200 ms old.
    #expect(both.frame.cells == left.frame.cells)
    #expect(both.frame.cells != plain)
    try tick()
    #expect(both.frame.cells != left.frame.cells && both.frame.cells != right.frame.cells)
    try tick()
    try tick()
    #expect(right.frame.cells == plain)
    #expect(both.frame.cells == left.frame.cells && both.frame.cells != plain)
    for _ in 0..<5 { try tick() }
    #expect(both.frame.cells == plain)
    #expect(try both.advance(by: .seconds(1)) == 0)
  }

  @Test("Reduced motion clears an in-flight burst and suppresses new drops")
  func reducedMotion() throws {
    let host = try RunLoopTestHarness(size: .init(width: 33, height: 5)) { RippleControl() }
    defer { host.shutdown() }
    let plain = host.frame.cells
    func press(_ key: Character) throws { try host.press(KeyPress(.character(key))) }
    try press("a")
    try press("t")
    try press("b")
    try press("t")
    #expect(host.frame.cells != plain)
    try press("r")
    #expect(host.frame.cells == plain)
    try press("a")
    try press("r")
    try press("t")
    #expect(host.frame.cells == plain)
  }

  @Test("Coincident pulses reinforce and opposing slopes cancel before the surface is shaded")
  func interference() {
    let size = CellSize(width: 41, height: 9)
    let subject = VStack(spacing: 0) {
      ForEach(0..<size.height, id: \.self) { _ in Text(String(repeating: "X", count: size.width)) }
    }.background(Color(hexRGB: 0x31545e))

    func raster(_ waves: [RippleWave]) -> [[RasterCell]] {
      let view = FeedbackEffect.ripple.frame(for: subject, progress: 0, enabled: true, waves: waves)
      return DefaultRenderer().render(view, proposal: .init(width: size.width, height: size.height))
        .rasterSurface.cells
    }
    var water = RippleConfiguration()
    water.origin = .init(x: 0.25, y: 0.5)
    water.lightAzimuth = 0
    let first = RippleWave(water, progress: 0.34)
    water.amplitude *= 2
    let doubled = RippleWave(water, progress: 0.34)
    #expect(raster([first, first]) == raster([doubled]))
    #expect(raster([first]) != raster([doubled]))

    water.amplitude /= 2
    water.origin.x = 0.75
    let opposite = RippleWave(water, progress: 0.34)
    let plain = raster([])
    let single = raster([first])
    let crossed = raster([first, opposite])
    #expect(single[4][20] != plain[4][20])
    #expect(crossed[4][20] == plain[4][20])
    #expect(crossed != plain)
  }

  @Test("A gallery burst scrubs across both launches and the longer drop sets its endpoint")
  func scrubBurst() {
    var history = RippleTimeline()
    var water = RippleConfiguration()
    water.duration = .seconds(1)
    history.launch(water, at: .zero)
    water.origin = .topLeading
    water.duration = .milliseconds(300)
    let second = MonotonicInstant.zero.advanced(by: .milliseconds(200))
    history.launch(water, at: second)
    #expect(history.duration == .seconds(1))
    #expect(history.position(at: second) == 0.2)
    #expect(history.waves(at: history.instant(at: 0.1)).map(\.origin) == [.center])
    #expect(history.waves(at: history.instant(at: 0.4)).map(\.origin) == [.center, .topLeading])
    #expect(history.waves(at: history.instant(at: 0.6)).map(\.origin) == [.center])
    #expect(history.waves(at: history.instant(at: 1)).isEmpty)
  }
}

private struct RippleControl: View {
  @State private var water = RippleConfiguration()
  @State private var instant = MonotonicInstant.zero
  @State private var trigger = 0
  @State private var reduced = false

  var body: some View {
    let panel = VStack(spacing: 0) {
      ForEach(0..<5, id: \.self) { _ in Text("ABCDEFGHIJKLMNOPQRSTUVWXYZ1234567") }
    }.foregroundStyle(.cyan).background(.blue)
    FeedbackPlayback(
      subject: panel, effect: .ripple(water), trigger: trigger, sampleInstant: instant
    )
    .environment(\.accessibilityReduceMotion, reduced)
    .focusable()
    .onKeyPress { key in
      switch key.key {
      case .character("a"), .character("b"):
        let isLeft = key.key == .character("a")
        water.origin = .init(x: isLeft ? 0.25 : 0.75, y: 0.5)
        water.duration = isLeft ? .seconds(1) : .milliseconds(300)
        trigger += 1
      case .character("t"): instant = instant.advanced(by: .milliseconds(100))
      case .character("r"): reduced.toggle()
      default: return .ignored
      }
      return .handled
    }
  }
}
