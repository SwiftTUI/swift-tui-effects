# SwiftTUI Effects

Give a mounted SwiftTUI view a visual response to an event, or keep a surface in motion while it’s active. A button can throw sparks on confirmation. A radar panel can sweep while it scans. Both keep their layout, focus and input handlers.

![The field-station gallery and effects rendered in a terminal](Media/effects-preview.gif)

## Try it

With Swift 6.4 and read access to this repository, run the gallery from a fresh checkout.

```sh
git clone git@github.com:SwiftTUI/swift-tui-effects.git
cd swift-tui-effects
swift run -c release effect-gallery
```

Use **↑/↓** or click a catalog entry to select an effect. Ripple opens on a still seating chart. The other selections start playing on the instrument stage. The gallery shows the Swift modifier for that sample and a live phase indicator.

| Control | Action |
| --- | --- |
| **Space** or click the stage | Replay feedback, or stop and start an ambient effect. |
| **←/→** | Move through the animation in five-percent steps and hold the frame. |
| Click or drag the phase track | Inspect a specific frame. |
| **−/+** or click a speed | Choose playback speed from ¼× through 4×. |
| **c** or click a curve | Choose linear, ease-in, ease-out or ease-in-out timing for feedback playback. Scrubbing always selects the indicated frame. |
| **[ / ]**, then **, / .** | On Ripple, select a parameter, then decrease or increase it. **r** restores its defaults. The tuning row also accepts clicks. |
| **q** | Quit. |

The catalog scrolls with the wheel. On a narrow terminal the stage takes the full width and **↑/↓** still browse. Open one effect directly with `swift run effect-gallery spark-burst`, or list every name with `swift run effect-gallery --list`.

To use the checkout in an app alongside it, add `.package(path: "../swift-tui-effects")` to the app’s SwiftPM dependencies and `.product(name: "SwiftTUIEffects", package: "swift-tui-effects")` to the target. An app can also add the private Git URL in Xcode and select a commit revision. The library resolves SwiftTUI from its public 0.26.0 tag. The gallery and tests build with SwiftPM.

## Play an effect

```swift
import SwiftTUI
import SwiftTUIEffects

struct StationControls: View {
  @State private var fixes = 0
  @State private var scanning = false

  var body: some View {
    VStack(spacing: 2) {
      Button("Confirm fix") { fixes += 1 }
        .feedbackEffect(.sparkBurst(seed: 42), trigger: fixes)

      Button(scanning ? "Stop scan" : "Scan") { scanning.toggle() }
        .padding(1)
        .background(.blue)
        .ambientEffect(.radar, isActive: scanning)
    }
  }
}
```

The initial trigger value establishes a baseline. Each observed change adds a drop to an active ripple. For other feedback effects, each change restarts playback. Use a counter when successive events have the same meaning. Ambient effects run by default and return to the ordinary view when `isActive` is false. Automatic playback respects reduced motion.

## Feedback effects

| Effect | What happens on a trigger change |
| --- | --- |
| `.shine` | A narrow blue-edged, warm glint sweeps diagonally across the existing paint. |
| `.sparkBurst(seed:)` | Colored Braille sparks rise and fall around the control. Allow a few rows of clearance above a small subject. |
| `.ripple` | A pressure pulse sends out a train of circular crests. Their slopes bend the subject and catch directional highlights. |
| `.chromaticEcho` | Colored glyph afterimages split away from the subject and recede. |
| `.jelly` | The subject squashes and rebounds like an elastic stamp. |
| `.focusRings` | Rounded outlines travel outward from the subject. The trigger lets you mark a confirmation or a focus change. |

### Tune the water ripple

Run `swift run -c release effect-gallery ripple`. Click a seat to reserve it and launch a ripple from the click. The reservation slides and fades into place. Click another seat while the first wave is traveling to send a second wave across it. Click a reserved seat again to release it, or press **Space** to drop again at the current origin. When the pulse passes, the labels and seat edges settle back into their ordinary positions. Use **←/→** to scrub the overlapping drops captured at the most recent launch. The phase track spans their combined lifetimes. Wave controls edit the latest drop, and the light and depth controls edit the whole surface. Gallery settings last for the session.

With `trigger:`, each observed change captures the origin, duration and wave shape of a drop. The surface adds their slopes before it refracts the content and reflects the light. Opposing slopes can cancel where rings cross. Depth and lighting come from the current configuration for the entire surface. With `progress:`, a value still selects one deterministic frame of a single drop.

Use the same settings with either feedback overload. The shared defaults live in [RippleConfiguration.swift](Sources/SwiftTUIEffects/RippleConfiguration.swift).

```swift
var settings = RippleConfiguration()
settings.origin = .center
settings.depth = 10
settings.lightAzimuth = 315
settings.roughness = 0.24

// Apply to a view whose children can insert or remove with their own transitions.
seatMap.feedbackEffect(.ripple(settings), trigger: reservationID)
```

| Input | Effect |
| --- | --- |
| `origin`, `duration` | Impact location in unit coordinates and rest-to-rest playback time. Fixed progress can be scrubbed independently of duration. |
| `amplitude`, `wavelength` | Launch height and crest spacing in terminal column widths. Cell pixel metrics keep the rings circular across rows and columns. |
| `wake`, `dispersion` | Width of the trailing envelope in wavelengths and how much faster the crests travel than the envelope. |
| `damping` | Additional amplitude lost with distance, beyond the spreading of the circular wave. |
| `depth` | Distance to the content below the water, in column widths. Greater depth bends the view farther. Set to zero to inspect the light alone. |
| `lightAzimuth`, `lightElevation` | Direction toward the lamp, clockwise from screen right, and its angle above the surface. Both use degrees. |
| `specular`, `roughness` | Highlight strength and width. Lower roughness concentrates the reflected light into tighter arcs. |
| `shading`, `lightColor` | Strength of the broad shading and the color of the lamp. Set shading and specular strength to zero to inspect refraction alone. |

## Ambient effects

| Effect | Where it works well |
| --- | --- |
| `.aurora` | Moving green and violet curtains on the painted background of a panel. |
| `.radar` | A rotating phosphor beam, range rings and afterglow on a status display. |
| `.caustics` | Refracted lower paint and shifting light under a foreground instrument. See the layering example below. |
| `.heatHaze` | Undulating columns bend the details of a skyline, chart or text panel. |
| `.phosphor` | A green CRT treatment with scanlines and a rolling beam on telemetry. |
| `.constellation(seed:)` | Moving stars and fine connecting lines across a field with room around its label. |
| `.rain(seed:)` | Diagonal rain and ground splashes across an outdoor scene. |
| `.fire(seed:)` | Rising plumes of varying height around a temperature or furnace readout. |
| `.stainedGlass(seed:)` | Jewel-colored panes and shifting lead seams behind lettering. |
| `.halftone` | An angled print screen turns painted spaces into Braille dots. Darker paper takes more ink. Use a shaded strip or a color swatch. |

Every seeded effect accepts a default seed, for example `.rain()`. Supply a fixed seed to reproduce a pattern at the same size and phase. Source effects see the content painted before the modifier, so apply a panel’s background first. Hard clipping on an ancestor also clips effects that draw outside the subject.

### Draw water over a chart

Caustics reads the layers beneath the modified view, then SwiftTUI draws that view over the result. The transparent frame below defines the water’s bounds. The label’s own background keeps the buoy opaque.

```swift
ZStack {
  Text("018   024   036   042")
    .frame(width: 30, height: 7)
    .background(.blue)
  Text(" BUOY ").bold()
    .background(.black)
    .frame(width: 30, height: 7)
    .ambientEffect(.caustics)
}
```

### Drive the frame yourself

```swift
Text("SOUNDING").feedbackEffect(.ripple, progress: 0.4)
Text("NORTH").padding(1).background(.blue).ambientEffect(.aurora, phase: 0.25)
```

These overloads draw one frame without starting a clock. Feedback uses progress from zero to one and restores the original view at both endpoints. Ambient phase measures cycles, so `0.25`, `1.25` and `-0.75` give the same frame. Reduced motion and nonfinite inputs show the original content.

### Use it with SwiftTUI Transitions

An app using both libraries can keep feedback on a control while its containing panel enters or leaves. Animate the presence change in the usual SwiftTUI way.

```swift
// The app imports SwiftTUI, SwiftTUIEffects and SwiftTUITransitions.
if showsReceiver {
  Button("Acknowledge") { acknowledgements += 1 }
    .feedbackEffect(.shine, trigger: acknowledgements)
    .transition(.decode(seed: 7))
}
```

## Test the package

```sh
swift test
```

The suite renders known phases and seeds, exercises live playback and gallery controls, and checks restoration, links, wide glyphs, and the boundary between the foreground and its backdrop.
