# ``SwiftTUIEffects``

Add visual feedback or repeat an animation while a view stays on screen.

## Overview

A feedback effect plays when a value changes. An ambient effect repeats while a condition is true.
For example, a button can flash once when a scan starts. A radar display can move for the duration of the scan.

## Motion and loading

`EnvironmentValues.motionLevel` is `.full` for ordinary playback. At `.reduced`
the host permits brief value feedback, while effects stop. At `.none` stable
output suppresses both kinds of motion, including explicitly sampled effects.

Use `shimmer(width:speed:tone:)` to sweep a highlight across text. The host
clock keeps equal sweeps in phase. Its width is in cells and speed is in
cells per second. At 16 colors or fewer, the text remains unchanged.

```swift
Text("Loading projects").shimmer(width: 8, speed: 15)
Text("Project title").redacted(reason: .placeholder).shimmer()
```

## Topics

### Usage guide

- <doc:Getting-Started>

### Effects

- ``FeedbackEffect``
- ``AmbientEffect``
- ``RippleConfiguration``
