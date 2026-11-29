# Add effects to a view

Play an effect when the user presses a button. Repeat a second effect while a scan is active.

## Add the package

1. Open the `Package.swift` file for your SwiftTUI app.
2. Add this entry to the package dependencies.

   ```swift
   .package(url: "https://github.com/SwiftTUI/swift-tui-effects.git", from: "0.1.0")
   ```

3. Add this product to the dependencies of the target that contains the view.

   ```swift
   .product(name: "SwiftTUIEffects", package: "swift-tui-effects")
   ```

## Control playback

Add the following view to your app.

```swift
import SwiftTUI
import SwiftTUIEffects

struct Scanner: View {
  @State private var scanning = false

  var body: some View {
    VStack {
      Text(scanning ? "Scanning" : "Idle")
        .padding(1)
        .background(.blue)
        .ambientEffect(.radar, isActive: scanning)

      Button(scanning ? "Stop" : "Scan") { scanning.toggle() }
        .feedbackEffect(.shine, trigger: scanning)
    }
  }
}
```

Press **Scan**. A band of light crosses the button once. The radar beam moves across the label.
Press **Stop**. The beam stops and the button flashes again.

Use a trigger value that changes each time you want feedback. The first appearance of the view does not start feedback.
A second change restarts most feedback effects. For a ripple, each change adds a wave.
The waves can overlap.

Use `isActive` to control an ambient effect. When the host requests reduced motion, both modifiers show the view without the effect.

## Try the gallery

1. Open a terminal in the `swift-tui-effects` checkout.
2. Run `swift run -c release effect-gallery`.
3. Press the Up or Down arrow key to select an effect.
4. Press Space to replay a feedback effect or pause an ambient effect.
