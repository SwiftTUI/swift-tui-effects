import SwiftTUI
import SwiftTUIEffects

private enum Station {
  static let graphite = Color(hexRGB: 0x111b20)
  static let plate = Color(hexRGB: 0x18272d)
  static let field = Color(hexRGB: 0x0a171d)
  static let edge = Color(hexRGB: 0x38535a)
  static let copper = Color(hexRGB: 0xf1ac78)
  static let pale = Color(hexRGB: 0xe4f3e9)
  static let mint = Color(hexRGB: 0x9ddac8)
  static let muted = Color(hexRGB: 0x9aafb1)
}

private enum TransportMode {
  case playing, held, stopped
}

private enum Timing: String, CaseIterable {
  case linear, easeIn, easeOut, easeInOut

  func sample(_ position: Double) -> Double {
    let curve: UnitCurve =
      switch self {
      case .linear: .linear
      case .easeIn: .easeIn
      case .easeOut: .easeOut
      case .easeInOut: .easeInOut
      }
    return curve.value(at: position)
  }

  var next: Self {
    let index = Self.allCases.firstIndex(of: self) ?? 0
    return Self.allCases[(index + 1) % Self.allCases.count]
  }
}

/// The cursor is anchored to the host's monotonic clock while playing. Speed
/// changes reanchor at the displayed position, so the preview stays continuous.
private struct Transport {
  static let speeds = [0.25, 0.5, 1, 2, 4]
  static let speedLabels = ["¼×", "½×", "1×", "2×", "4×"]

  var mode = TransportMode.playing
  var speedIndex = 2
  var anchor = MonotonicInstant.now()
  var cursor = 0.0

  func position(
    at instant: MonotonicInstant, for playback: GalleryEffect.Playback, duration: Double
  ) -> Double {
    guard mode == .playing else { return cursor }
    let elapsed = max(0, anchor.duration(to: instant).totalSeconds)
    let value = cursor + elapsed * Self.speeds[speedIndex] / duration
    if case .ambient = playback { return value - value.rounded(.down) }
    return min(1, value)
  }

  mutating func set(_ mode: TransportMode, at value: Double, now: MonotonicInstant = .now()) {
    self.mode = mode
    cursor = min(1, max(0, value))
    anchor = now
  }
}

struct GalleryScreen: View {
  @Environment(\.terminalSize) private var size
  @Environment(\.accessibilityReduceMotion) private var reduceMotion
  @State private var selection: GalleryEffect
  @State private var transport: Transport
  @State private var timing: Timing = .linear
  @State private var listTop: Int?
  @State private var reservedSeat: CellPoint?
  @State private var water = RippleConfiguration()
  @State private var ripples = RippleTimeline()
  @State private var dialIndex = 0

  private static let stageSpace = "effect-stage"
  private static let listSpace = "effect-catalog"
  private let railWidth = 19

  init(initial: GalleryEffect) {
    _selection = State(initialValue: initial)
    _transport = State(initialValue: Transport(mode: initial == .ripple ? .stopped : .playing))
  }

  private var playback: GalleryEffect.Playback { selection.playback(ripple: water) }
  private func position(at now: MonotonicInstant = .now()) -> Double {
    let seconds =
      selection == .ripple && !ripples.isEmpty ? ripples.duration.totalSeconds : playback.seconds
    return transport.position(at: now, for: playback, duration: seconds)
  }

  private var dial: RippleDial { RippleDial.all[dialIndex] }
  private var index: Int { GalleryEffect.allCases.firstIndex(of: selection) ?? 0 }
  private var width: Int { max(1, size.width - 2) }
  private var hasRail: Bool { width >= 64 }
  private var roomy: Bool { size.height >= 17 }
  private var paneWidth: Int { max(1, width - (hasRail ? railWidth + 3 : 0)) }
  private var mainHeight: Int { max(1, size.height - (roomy ? 4 : 2)) }
  private var listHeight: Int { max(1, mainHeight - 1) }
  private var topRow: Int {
    let limit = max(0, GalleryEffect.allCases.count - listHeight)
    return min(limit, max(0, listTop ?? index - listHeight / 2))
  }

  var body: some View {
    VStack(alignment: .leading, spacing: 0) {
      HStack(spacing: 1) {
        Text("FIELD STATION").bold().foregroundStyle(Station.copper)
        if width >= 42 {
          Text("/  SwiftTUI Effects").foregroundStyle(Station.pale)
        } else if width >= 34 {
          Text("/ Effects").foregroundStyle(Station.pale)
        }
        Spacer(minLength: 1)
        Text("\(index + 1) / \(GalleryEffect.allCases.count)").foregroundStyle(Station.muted)
      }.frame(width: width)
      if roomy { rule }
      HStack(alignment: .top, spacing: 1) {
        if hasRail {
          catalog
          Text(String(repeating: "│\n", count: max(0, mainHeight - 1)) + "│")
            .foregroundStyle(Station.edge).frame(width: 1, height: mainHeight)
        }
        instrument
      }
      if roomy { rule }
      footer
    }
    .foregroundStyle(Station.pale)
    .padding(.horizontal, 1)
    .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
    .background(Station.graphite)
    .focusable()
    .onKeyPress { key in
      switch key.key {
      case .arrowUp: browse(-1)
      case .arrowDown: browse(1)
      case .arrowLeft: scrub(by: -0.05)
      case .arrowRight: scrub(by: 0.05)
      case .character("-"), .character("_"): changeSpeed(transport.speedIndex - 1)
      case .character("+"), .character("="): changeSpeed(transport.speedIndex + 1)
      case .character("c") where !selection.isAmbient: timing = timing.next
      case .character("[") where selection == .ripple: selectDial(-1)
      case .character("]") where selection == .ripple: selectDial(1)
      case .character(",") where selection == .ripple: tune(-1)
      case .character(".") where selection == .ripple: tune(1)
      case .character("r") where selection == .ripple: resetWater()
      case .space: play()
      default: return .ignored
      }
      return .handled
    }
  }

  private var rule: some View {
    Text(String(repeating: "─", count: width)).foregroundStyle(Station.edge).lineLimit(1)
  }

  private var catalog: some View {
    let all = GalleryEffect.allCases
    let before = all[..<index]
    let after = all[(index + 1)...]
    let offset = Binding(
      get: { ScrollCellOffset(x: 0, y: topRow) }, set: { listTop = $0.y })
    return VStack(alignment: .leading, spacing: 0) {
      Text("EFFECT CATALOG").bold().foregroundStyle(Station.muted)
      ScrollView(.vertical, position: offset) {
        VStack(alignment: .leading, spacing: 0) {
          if !before.isEmpty { Text(before.map { "  " + $0.title }.joined(separator: "\n")) }
          Text("▸ " + selection.title).bold()
            .foregroundStyle(Station.graphite)
            .frame(width: railWidth - 1, alignment: .leading)
            .background(Station.copper)
          if !after.isEmpty { Text(after.map { "  " + $0.title }.joined(separator: "\n")) }
        }
        .frame(width: railWidth - 1, alignment: .leading)
        .gesture(
          SpatialTapGesture(coordinateSpace: .named(Self.listSpace)).onEnded { tap in
            let row = topRow + Int(tap.location.y)
            if all.indices.contains(row) { select(all[row]) }
          })
      }
      .frame(width: railWidth, height: listHeight, alignment: .topLeading)
      .coordinateSpace(.named(Self.listSpace))
    }
    .frame(width: railWidth, height: mainHeight, alignment: .topLeading)
    .background(Station.plate)
  }

  private var code: [String] { selection.modifierLines(width: paneWidth) }
  private var captionRows: Int { roomy ? (selection.caption.count > paneWidth ? 2 : 1) : 0 }
  private var stageHeight: Int {
    max(
      1,
      mainHeight - 3 - code.count - captionRows - (selection.isAmbient ? 0 : 1)
        - (selection == .ripple ? 1 : 0))
  }

  private var instrument: some View {
    VStack(alignment: .leading, spacing: 0) {
      HStack(spacing: 1) {
        Text(selection.title).bold().foregroundStyle(Station.pale)
        Spacer(minLength: 1)
        Text(selection.isAmbient ? "AMBIENT" : "FEEDBACK").foregroundStyle(Station.copper)
      }.frame(width: paneWidth)
      if roomy {
        Text(selection.caption).foregroundStyle(Station.muted).lineLimit(captionRows)
          .frame(width: paneWidth, height: captionRows, alignment: .topLeading)
      }
      TimelineView(.animation(paused: transport.mode != .playing)) { tick in
        let position = self.position(at: tick.instant)
        let sampled = displayedPosition(position)
        let draws =
          transport.mode == .held || (transport.mode == .playing && tick.cadence == .normal)
        let phase = draws ? sampled : .nan
        VStack(alignment: .leading, spacing: 0) {
          stage(phase: phase, ripplePosition: draws ? position : .nan)
          Text(code.joined(separator: "\n")).foregroundStyle(Station.mint)
            .frame(width: paneWidth, height: code.count, alignment: .topLeading)
          phaseSlider(at: sampled)
        }
        .onChange(of: !selection.isAmbient && position >= 1 && transport.mode == .playing) {
          _, finished in
          if finished { transport.set(selection == .ripple ? .stopped : .held, at: 1) }
        }
      }
      speedBar
      if !selection.isAmbient { timingBar }
      if selection == .ripple { rippleBar }
    }.frame(width: paneWidth, height: mainHeight, alignment: .topLeading)
  }

  private var card: SignalCard {
    let height = stageHeight
    let margin = paneWidth >= 32 ? 5 : 1
    let cardWidth =
      selection == .ripple ? max(1, paneWidth - 2) : max(1, min(62, paneWidth - 2 * margin))
    let cardHeight =
      selection == .ripple ? max(1, height - 2) : max(1, min(15, height - (height >= 12 ? 4 : 2)))
    return SignalCard(
      effect: selection, width: cardWidth, height: cardHeight, reservedSeat: reservedSeat)
  }

  private func stage(phase: Double, ripplePosition: Double) -> some View {
    let card = self.card
    return ZStack {
      switch playback {
      case .ambient(.caustics):
        ZStack {
          card
          Text(" ◉ BUOY 7 ").bold()
            .foregroundStyle(Station.pale).background(Station.plate)
            .frame(width: card.width, height: card.height)
            .ambientEffect(.caustics, phase: phase)
        }
      case .ambient(let effect): card.ambientEffect(effect, phase: phase)
      case .feedback(.ripple(let surface)):
        ripples.frame(for: card, surface: surface, position: ripplePosition) { age in
          ripples.count > 1 ? timing.sample(age) : sample(age)
        }
      case .feedback(let effect): card.feedbackEffect(effect, progress: phase)
      }
    }
    .frame(width: paneWidth, height: stageHeight)
    .background(Station.field)
    .border(Station.edge, style: .single)
    .clipped()
    .coordinateSpace(.named(Self.stageSpace))
    .gesture(
      SpatialTapGesture(coordinateSpace: .named(Self.stageSpace)).onEnded { tap in
        if selection == .ripple {
          let x = min(1, max(0, (tap.location.x - 0.5) / Double(card.width)))
          let y = min(1, max(0, (tap.location.y - 0.5) / Double(card.height)))
          water.origin = UnitPoint(x: x, y: y)
        }
        play()
      })
  }

  private func phaseSlider(at position: Double) -> some View {
    let binding = Binding(get: { position }, set: { transport.set(.held, at: $0) })
    return Slider("Phase", value: binding, in: 0...1, step: 0.01)
      .sliderStyle(PhaseTrack(width: max(3, min(48, paneWidth - 15)), position: position))
  }

  private var speedBar: some View {
    HStack(spacing: 1) {
      Text("SPEED").foregroundStyle(Station.muted)
      ForEach(Transport.speeds.indices, id: \.self) { choice in
        Text(
          transport.speedIndex == choice
            ? "[\(Transport.speedLabels[choice])]" : Transport.speedLabels[choice]
        )
        .foregroundStyle(transport.speedIndex == choice ? Station.graphite : Station.mint)
        .background(transport.speedIndex == choice ? Station.copper : Station.graphite)
        .onTapGesture { changeSpeed(choice) }
      }
      if paneWidth >= 34 {
        Spacer(minLength: 1)
        Text(statusLabel).bold().foregroundStyle(Station.copper)
      }
    }.frame(width: paneWidth, alignment: .leading)
  }

  private var timingBar: some View {
    HStack(spacing: 1) {
      Text("CURVE").foregroundStyle(Station.muted)
      if paneWidth >= 48 {
        ForEach(Timing.allCases, id: \.self) { option in
          Text(timing == option ? "[\(option.rawValue)]" : option.rawValue)
            .foregroundStyle(timing == option ? Station.copper : Station.mint)
            .onTapGesture { timing = option }
        }
      } else {
        Text("[\(timing.rawValue)]").foregroundStyle(Station.copper)
          .onTapGesture { timing = timing.next }
      }
      Text("c next").foregroundStyle(Station.muted).onTapGesture { timing = timing.next }
    }.frame(width: paneWidth, alignment: .leading)
  }

  private var rippleBar: some View {
    HStack(spacing: 1) {
      if paneWidth >= 42 { Text("TUNE").foregroundStyle(Station.muted) }
      Text("[").onTapGesture { selectDial(-1) }
      Text(dial.name).foregroundStyle(Station.pale)
      Text("]").onTapGesture { selectDial(1) }
      Text(dial.value(in: water)).foregroundStyle(Station.copper)
      Text(paneWidth >= 36 ? ", less" : ",−").onTapGesture { tune(-1) }
      Text(paneWidth >= 36 ? ". more" : ".+").onTapGesture { tune(1) }
      Text("r reset").foregroundStyle(Station.muted).onTapGesture { resetWater() }
    }.foregroundStyle(Station.mint).frame(width: paneWidth, alignment: .leading)
  }

  private func selectDial(_ step: Int) {
    dialIndex = (dialIndex + step + RippleDial.all.count) % RippleDial.all.count
  }

  private func tune(_ step: Int) {
    editWater { dial.adjust(&$0, by: step) }
  }

  private func resetWater() {
    editWater { $0 = RippleConfiguration() }
  }

  private func editWater(_ change: (inout RippleConfiguration) -> Void) {
    let now = MonotonicInstant.now()
    let cursor = position(at: now)
    let instant = ripples.instant(at: cursor)
    change(&water)
    ripples.retuneLatest(water)
    // Changing the last drop's duration must preserve the age of earlier waves.
    if transport.mode != .stopped {
      transport.set(
        transport.mode, at: ripples.count > 1 ? ripples.position(at: instant) : cursor, now: now)
    }
  }

  private func sample(_ position: Double) -> Double {
    selection.isAmbient || transport.mode != .playing ? position : timing.sample(position)
  }

  // A burst's slider measures time across the surviving drops. Easing belongs to
  // each individual wave so adding a later one cannot move an earlier crest.
  private func displayedPosition(_ position: Double) -> Double {
    selection == .ripple && ripples.count > 1 ? position : sample(position)
  }

  private var statusLabel: String {
    switch transport.mode {
    case .playing: "PLAYING"
    case .held: "HOLD"
    case .stopped: "STOPPED"
    }
  }

  private var footer: some View {
    let action = selection.isAmbient ? (transport.mode == .playing ? "stop" : "start") : "replay"
    let keys: String
    if width >= 58 {
      keys = "↑↓ browse   Space \(action)   ←→ scrub   −/+ speed   q quit"
    } else if width >= 36 {
      keys = "↑↓ pick Spc \(action) ←→ scrub ± q quit"
    } else if width >= 30 {
      keys = "↑↓ pick Spc \(action) ←→ ± q quit"
    } else {
      keys = "↑↓ pick Spc ←→ ± q quit"
    }
    return Text(keys).lineLimit(1).foregroundStyle(Station.muted)
  }

  private func browse(_ step: Int) {
    let all = GalleryEffect.allCases
    select(all[(index + step + all.count) % all.count])
  }

  private func select(_ entry: GalleryEffect) {
    let top = topRow
    selection = entry
    ripples = RippleTimeline()
    let row = GalleryEffect.allCases.firstIndex(of: entry) ?? 0
    listTop = row < top ? row : max(top, row - listHeight + 1)
    transport.set(entry == .ripple ? .stopped : .playing, at: 0)
  }

  private func play() {
    if selection == .ripple {
      let seat = card.seatMap.seat(at: water.origin)
      let next = reservedSeat == seat ? nil : seat
      withAnimation(reduceMotion ? nil : .easeOut(duration: .milliseconds(320))) {
        reservedSeat = next
      }
      if reduceMotion {
        ripples = RippleTimeline()
        transport.set(.stopped, at: 1)
        return
      }
      let now = MonotonicInstant.now()
      if transport.mode != .playing { ripples = RippleTimeline() }
      let instant = ripples.instant(at: position(at: now))
      ripples.launch(water, at: instant)
      transport.set(.playing, at: ripples.position(at: instant), now: now)
      return
    }
    let position = position()
    if selection.isAmbient && transport.mode == .playing {
      transport.set(.stopped, at: position)
    } else {
      transport.set(.playing, at: selection.isAmbient ? position : 0)
    }
  }

  private func scrub(by delta: Double) {
    let position = displayedPosition(position())
    transport.set(.held, at: position + delta)
  }

  private func changeSpeed(_ index: Int) {
    let choice = min(Transport.speeds.count - 1, max(0, index))
    guard choice != transport.speedIndex else { return }
    transport.set(transport.mode, at: position())
    transport.speedIndex = choice
  }
}

private struct PhaseTrack: SliderStyle {
  let width: Int
  let position: Double

  func makeBody(configuration: SliderStyleConfiguration) -> some View {
    let cell = min(width - 1, max(0, Int((position * Double(width - 1)).rounded())))
    return HStack(spacing: 1) {
      Text("PHASE").foregroundStyle(Station.muted)
      configuration.track {
        Text(
          String(repeating: "━", count: cell) + "●"
            + String(repeating: "─", count: width - cell - 1)
        )
        .foregroundStyle(Station.mint)
      }
      Text("\(Int((position * 100).rounded()))%").foregroundStyle(Station.pale)
    }
  }
}
