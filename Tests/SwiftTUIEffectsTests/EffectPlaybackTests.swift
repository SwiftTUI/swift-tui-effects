import SwiftTUIRuntime
@_spi(Testing) import SwiftTUITestSupport
import Testing

@_spi(Gallery) @testable import SwiftTUIEffects

@MainActor
@Suite("Effect playback on mounted views")
struct EffectPlaybackTests {
  private let size = CellSize(width: 26, height: 5)

  private var board: some View {
    VStack(spacing: 0) {
      Text("DEPARTURES   TRACK")
      Text("Osaka 界     12:40").underline()
      Text("Kyoto 京都   12:55")
    }
    .foregroundStyle(.cyan)
    .padding(1)
    .background(.blue)
  }

  private func paint(_ view: some View) -> [[RasterCell]] {
    DefaultRenderer().render(view, proposal: .init(width: size.width, height: size.height))
      .rasterSurface.cells
  }

  @Test("Shimmer repeats on the shared clock and preserves the glyphs, paper and width")
  func shimmer() {
    let subject = Text("Loading 界").foregroundStyle(.blue).background(.red)
    let plain = paint(subject)
    func sample(_ travel: Double) -> [[RasterCell]] {
      paint(
        subject.layerEffect(
          CellLayerShader(ShimmerBand(width: 6, travel: travel, tone: .white)),
          maxSampleOffset: .cells(x: 0, y: 0)))
    }
    let lit = sample(3.5)
    #expect(lit != plain)
    #expect(lit == sample(19.5))
    #expect(lit[0].map(\.character) == plain[0].map(\.character))
    #expect(lit[0].map { $0.style?.backgroundColor } == plain[0].map { $0.style?.backgroundColor })
    #expect(paint(subject.shimmer().environment(\.colorLevel, .ansi16)) == plain)
    #expect(
      paint(subject.shimmer().environment(\.accessibilityPreferences.reduceMotion, true)) == plain)
    #expect(paint(subject.shimmer(speed: .infinity)) == plain)
  }

  @Test("Feedback endpoints, invalid samples and reduced motion bypass the effect")
  func feedbackBypass() {
    let plain = paint(board)
    for effect in [
      FeedbackEffect.jump, .shake, .shine, .ripple, .sparkBurst(seed: 7), .jelly, .chromaticEcho,
      .focusRings,
    ] {
      for value: Double in [-1, 0, 1, 2, .infinity, -.infinity, .nan] {
        #expect(paint(board.feedbackEffect(effect, progress: value)) == plain)
      }
      #expect(
        paint(
          board.feedbackEffect(effect, progress: 0.4).environment(
            \.accessibilityPreferences.reduceMotion, true)
        )
          == plain)
    }
  }

  @Test("Ambient samples repeat by whole cycles, and inactive or reduced playback bypasses paint")
  func ambientCycle() {
    let plain = paint(board)
    for effect in [AmbientEffect.aurora, .radar, .heatHaze, .phosphor, .constellation()] {
      let active = paint(board.ambientEffect(effect, phase: 0.25))
      #expect(active != plain)
      #expect(paint(board.ambientEffect(effect, phase: -0.75)) == active)
      #expect(paint(board.ambientEffect(effect, phase: 8.25)) == active)
      #expect(paint(board.ambientEffect(effect, phase: .nan)) == plain)
      #expect(paint(board.ambientEffect(effect, phase: .infinity)) == plain)
      #expect(paint(board.ambientEffect(effect, isActive: false)) == plain)
      #expect(
        paint(
          board.ambientEffect(effect).environment(\.accessibilityPreferences.reduceMotion, true))
          == plain)
      #expect(
        paint(
          board.ambientEffect(effect, phase: 0.25).environment(
            \.accessibilityPreferences.reduceMotion, true))
          == plain)
    }
  }

  @Test(
    "Feedback starts on a change, accepts another input mid-run, and settles on its original view",
    arguments: [FeedbackEffect.shine, .shake, .jump])
  func triggeredPlayback(effect: FeedbackEffect) throws {
    let log = MountLog()
    let host = try RunLoopTestHarness(size: size) {
      FeedbackControl(log: log, effect: effect)
    }
    defer { host.shutdown() }
    let baseline = host.frame.cells

    func press(_ key: Character) throws { try host.press(KeyPress(.character(key))) }
    try press("t")
    #expect(host.frame.cells == baseline)
    try press("p")
    try press("t")
    let quarterSecond = host.frame.cells
    #expect(quarterSecond != baseline)

    try press("p")
    #expect(host.frame.cells == baseline)
    try press("t")
    #expect(host.frame.cells == quarterSecond)
    try press("t")
    try press("t")
    #expect(host.frame.cells == baseline)
    #expect(try host.advance(by: .seconds(1)) == 0)
    #expect(log.taps == 2)
    #expect(log.appeared == 1)
    #expect(log.disappeared == 0)
  }

  @Test("A wrapped subtree can still animate a child's insertion")
  func keepsChildTransition() throws {
    struct Subject: View {
      @State private var shown = false

      var body: some View {
        VStack(alignment: .leading, spacing: 0) {
          Text("Insert").focusable().onKeyPress(.space) { _ in
            withAnimation(.linear(duration: .milliseconds(800))) { shown = true }
            return .handled
          }
          if shown { Text("X").transition(.offset(x: 10)) }
        }
        .frame(width: 20, height: 3, alignment: .topLeading)
        .feedbackEffect(.shine, trigger: 0)
      }
    }
    let host = try RunLoopTestHarness(size: .init(width: 20, height: 3)) { Subject() }
    defer { host.shutdown() }
    try host.press(KeyPress(.space))
    try host.advance(by: .milliseconds(300))
    let middle = try #require(host.frame.cells[1].firstIndex { $0.character == "X" })
    #expect((1..<10).contains(middle))
    try host.advance(by: .seconds(1))
    #expect(host.frame.cells[1][0].character == "X")
  }

}

@MainActor
private final class MountLog {
  var taps = 0
  var appeared = 0
  var disappeared = 0
}

private struct FeedbackControl: View {
  @State private var trigger = 0
  @State private var instant = MonotonicInstant.zero
  let log: MountLog
  let effect: FeedbackEffect

  var body: some View {
    let subject = Text("ABCDEFGHIJKLMN 界")
      .padding(1)
      .background(.blue)
      .focusable()
      .onKeyPress(.character("p")) { _ in
        trigger += 1
        log.taps += 1
        return .handled
      }
      .onKeyPress(.character("t")) { _ in
        instant = instant.advanced(by: .milliseconds(250))
        return .handled
      }
      .onAppear { log.appeared += 1 }
      .onDisappear { log.disappeared += 1 }
    FeedbackPlayback(subject: subject, effect: effect, trigger: trigger, sampleInstant: instant)
      .ambientEffect(.radar, isActive: false)
  }
}
