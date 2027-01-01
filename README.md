# SwiftTUI Effects

Drop-in view animation and feedback effects for SwiftTUI apps. Made with SwiftTUI's layer effect and animation APIs to add visual feedback to interactions, and instant flair to views.

The library uses SwiftTUI Core. The runnable gallery and its launcher integration tests
live in the separate `Gallery` package. Run `swift test --package-path Gallery --no-parallel` to test it.

## Changes in 1.0.0-alpha.8

Use `Text("Loading").shimmer()` for a text highlight synchronized to the host
clock. Effects pause for reduced motion and stable capture. Fades use the
same perceptual color interpolation as Core gradients.

## Usage

Use launcher `1.0.0-alpha.12` with Core `1.0.0-alpha.13`.

```swift
.package(url: "https://github.com/SwiftTUI/swift-tui-effects.git", exact: "1.0.0-alpha.12")
```

[Usage guide](https://swifttui.sh/docs/effects/documentation/swifttuieffects/getting-started) · [API reference](https://swifttui.sh/docs/effects/documentation/swifttuieffects)

Add the `SwiftTUIEffects` product to your SwiftTUI target to animate views that stay on screen. Use `feedbackEffect` to play an effect when a value changes and `ambientEffect` to loop one while a condition holds.

```swift
import SwiftTUI
import SwiftTUIEffects

struct Scanner: View {
  @State private var scanning = false

  var body: some View {
    VStack {
      Text(scanning ? "Scanning…" : "Idle")
        .padding(1)
        .background(.blue)
        .ambientEffect(.radar, isActive: scanning)

      Button(scanning ? "Stop" : "Scan") { scanning.toggle() }
        .feedbackEffect(.shine, trigger: scanning)
    }
  }
}
```

Run `swift run --package-path Gallery -c release effect-gallery` from this package. Use ↑/↓ to browse and Space to replay feedback or pause and resume an ambient effect.

## Feedback effects

| Effect | Preview |
| --- | --- |
| `.chromaticEcho`<br>Colored copies of the lettering separate and then slide back into place. | ![Colored afterimages around a signal trace](Media/chromatic-echo.gif) |
| `.focusRings`<br>Concentric outlines expand beyond the view’s edges. | ![Rings expanding around a confirmed fix](Media/focus-rings.gif) |
| `.jelly`<br>The view squashes, stretches and springs back into shape. | ![A signal card bouncing back to its original shape](Media/jelly.gif) |
| `.jump`<br>The view hops upward, lands, and makes one smaller bounce. | ![A coordinate fix jumping and bouncing once](Media/jump.gif) |
| `.ripple`<br>Concentric waves bend the content and catch the light as they spread. | ![A wave spreading across a seating chart](Media/ripple.gif) |
| `.shake`<br>The view shakes from side to side in smaller swings until it settles. | ![A rejected coordinate fix shaking from side to side](Media/shake.gif) |
| `.shine`<br>A soft band of light sweeps diagonally across the view. | ![A glint crossing a signal card](Media/shine.gif) |
| `.sparkBurst()`<br>Colored sparks arc up from the view and fall back down. | ![Sparks flying above a confirmed fix](Media/spark-burst.gif) |

## Ambient effects

| Effect | Preview |
| --- | --- |
| `.aurora`<br>Green and violet curtains of light drift across the background. | ![Auroral light moving over a mountain ridge](Media/aurora.gif) |
| `.caustics`<br>Moving water bends and lights the layer beneath the view. | ![A sounding chart rippling beneath a stationary buoy](Media/caustics.gif) |
| `.constellation()`<br>Stars drift across the view and lines connect nearby pairs. | ![A shifting constellation above a ridge](Media/constellation.gif) |
| `.fire()`<br>Flames and embers rise around the content. | ![Flames rising around a kiln readout](Media/fire.gif) |
| `.halftone`<br>An angled screen turns shaded areas into moving ink dots, with denser dots in darker areas. | ![A grayscale strip rendered in halftone dots](Media/halftone.gif) |
| `.heatHaze`<br>Rising heat bends columns of text and line art from side to side. | ![A mountain ridge shimmering in the heat](Media/heat-haze.gif) |
| `.phosphor`<br>A bright beam rolls across a green CRT display with scanlines. | ![A green scan passing over a receiver trace](Media/phosphor.gif) |
| `.radar`<br>A rotating beam lights up range rings and leaves a fading trail. | ![A radar sweep circling its targets](Media/radar.gif) |
| `.rain()`<br>Diagonal raindrops streak across the view and splash at the bottom. | ![Rain falling across a mountain ridge](Media/rain.gif) |
