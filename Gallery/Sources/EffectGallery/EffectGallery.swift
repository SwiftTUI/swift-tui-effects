import SwiftTUI
@_spi(Gallery) import SwiftTUIEffects

@main
struct EffectGalleryApp: App, SwiftTUICommand {
  nonisolated static let configuration = CommandConfiguration(
    commandName: "effect-gallery",
    abstract: "Explore visual effects on a mounted SwiftTUI view.")

  @Argument(help: "The effect to open first.")
  var effect: GalleryEffect = .aurora

  @OptionGroup var catalog: CatalogOptions

  @OptionGroup(title: "SwiftTUI Options") var swiftTUIOptions: SwiftTUIOptions

  var body: some Scene {
    WindowGroup { GalleryScreen(initial: effect) }
      .exitOnKeys([KeyPress(.character("q")), KeyPress(.character("c"), modifiers: .ctrl)])
  }
}

struct CatalogOptions: ParsableArguments {
  @Flag(help: "List the available effects and exit.")
  var list = false

  mutating func validate() throws {
    if list {
      throw CleanExit.message(GalleryEffect.allCases.map(\.rawValue).joined(separator: "\n"))
    }
  }
}

enum GalleryEffect: String, CaseIterable, ExpressibleByArgument {
  case aurora, radar, caustics
  case heatHaze = "heat-haze"
  case phosphor, constellation, rain, fire
  case halftone, jump, shake, shine
  case sparkBurst = "spark-burst"
  case chromaticEcho = "chromatic-echo"
  case jelly
  case focusRings = "focus-rings"
  case ripple

  enum Playback {
    case ambient(AmbientEffect)
    case feedback(FeedbackEffect)
  }

  var playback: Playback {
    switch self {
    case .aurora: .ambient(.aurora)
    case .radar: .ambient(.radar)
    case .caustics: .ambient(.caustics)
    case .heatHaze: .ambient(.heatHaze)
    case .phosphor: .ambient(.phosphor)
    case .constellation: .ambient(.constellation(seed: 11))
    case .rain: .ambient(.rain(seed: 11))
    case .fire: .ambient(.fire(seed: 11))
    case .halftone: .ambient(.halftone)
    case .jump: .feedback(.jump)
    case .shake: .feedback(.shake)
    case .shine: .feedback(.shine)
    case .sparkBurst: .feedback(.sparkBurst(seed: 17))
    case .chromaticEcho: .feedback(.chromaticEcho)
    case .jelly: .feedback(.jelly)
    case .focusRings: .feedback(.focusRings)
    case .ripple: .feedback(.ripple)
    }
  }

  private static func capitalized(_ word: Substring) -> String {
    word.prefix(1).uppercased() + word.dropFirst()
  }

  var title: String {
    rawValue.split(separator: "-").map(Self.capitalized).joined(separator: " ")
  }

  var isAmbient: Bool {
    if case .ambient = playback { return true }
    return false
  }

  var caption: String {
    switch self {
    case .caustics: "Water bends the sounding chart beneath the buoy."
    case .aurora: "Two curtains of light drift over the ridge."
    case .radar: "A phosphor sweep picks out the range rings."
    case .chromaticEcho: "Two color echoes pull away from the lettering."
    case .jelly: "The card squashes and springs back into shape."
    case .jump: "The fix hops up and bounces once when it lands."
    case .focusRings: "Rings radiate from the confirmed fix."
    case .heatHaze: "Rising heat bends the ridge from side to side."
    case .phosphor: "A rolling scan lights up the receiver trace."
    case .constellation: "Moving stars draw new lines across the sky."
    case .rain: "Rain streaks cross the gauge and splash below."
    case .fire: "Embers and flame plumes rise around the kiln readout."
    case .halftone: "A moving dot screen resolves the strip into ink."
    case .shake: "The rejected fix shakes from side to side."
    case .shine: "A glint travels across the signal card."
    case .sparkBurst: "A fountain of sparks arcs above the fix."
    case .ripple: "Tap seats in succession to cross their ripples."
    }
  }
}

extension GalleryEffect.Playback {
  var seconds: Double {
    switch self {
    case .ambient(let effect): effect.period.totalSeconds
    case .feedback(let effect): effect.duration.totalSeconds
    }
  }
}

extension GalleryEffect {
  var member: String {
    let words = rawValue.split(separator: "-")
    let name = String(words[0]) + words.dropFirst().map(Self.capitalized).joined()
    switch self {
    case .constellation, .rain, .fire: return ".\(name)(seed: 11)"
    case .sparkBurst: return ".\(name)(seed: 17)"
    default: return ".\(name)"
    }
  }

  func modifierLines(width: Int) -> [String] {
    let call = isAmbient ? ".ambientEffect(" : ".feedbackEffect("
    let sample =
      switch playback {
      case .ambient: "phase: phase)"
      case .feedback(.ripple): "trigger: dropCount)"
      case .feedback: "progress: progress)"
      }
    let first = call + member + ","
    if first.count + sample.count + 1 <= width { return [first + " " + sample] }
    if first.count <= width { return [first, "  " + sample] }
    if member.count + 3 <= width { return [call, "  " + member + ",", "  " + sample] }
    if let args = member.firstIndex(of: "(") {
      return [
        call, "  " + member[...args], "    " + member[member.index(after: args)...] + ",",
        "  " + sample,
      ]
    }
    return [call, "  " + member + ",", "  " + sample]
  }
}
