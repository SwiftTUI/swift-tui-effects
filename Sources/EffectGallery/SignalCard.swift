import SwiftTUI

struct SignalCard: View {
  let effect: GalleryEffect
  let width: Int
  let height: Int
  var reservedSeat: CellPoint?

  var seatMap: SeatMap { SeatMap(width: width, height: height, reservation: reservedSeat) }

  var body: some View {
    let compact = effect == .sparkBurst || effect == .focusRings || effect == .shake
    VStack(alignment: .center, spacing: 0) {
      switch effect {
      case .aurora, .rain, .heatHaze, .constellation:
        Text("NORTH RIDGE   /   69° N").bold()
        Text(" ")
        Text("           ╱╲       ╱╲  ")
        Text("   ╱╲    ╱╱  ╲   ╱╲╱  ╲ ")
        Text("╱╲╱  ╲╱╲╱     ╲╱╱      ╲")
      case .radar:
        Text("·           ·           ·")
        Text("     +             •     ")
        Text("·           ⊕           ·")
        Text("      •            +     ")
        Text("·           ·           ·")
      case .shine, .phosphor, .chromaticEcho, .jelly:
        Text("NORTH RIDGE   /   RX")
        Text(" ")
        Text("▂▃▁▄▆▃▅▇▄▆█▅▂▃▆▄▇▅▆▂▁").bold()
        Text(" ")
        Text("SIGNAL LOCKED   142 MHz")
      case .sparkBurst, .focusRings:
        Text("⌖   FIX ACQUIRED").bold()
        Text("69.65° N   18.96° E")
      case .shake:
        Text("FIX REJECTED").bold()
        Text("Check coordinates")
      case .fire:
        Text("KILN   /   860 °C").bold()
      case .halftone:
        Text("PRINT DENSITY   /   PROOF")
        HStack(spacing: 0) {
          ForEach(1..<9, id: \.self) { tone in
            Text("   ").frame(width: 3, height: 3)
              .background(Color(white: Double(tone) / 9))
          }
        }
        Text("K  90 · 70 · 50 · 30 · 10")
      case .ripple:
        seatMap
      case .caustics:
        Text("───╮   ╭──────╮   ╭─────")
        Text("─╮ ╰───╯ ╭──╮ ╰───╯ ╭───")
        Text(" ╰───────╯  ╰───────╯   ")
        Text("────╮  ╭────────╮   ╭───")
        Text("──╮ ╰──╯  ╭───╮ ╰───╯ ╭─")
      }
    }
    .lineLimit(1)
    .frame(
      width: compact ? min(24, width) : width, height: compact ? min(height, 4) : height
    )
    .foregroundStyle(Color(hexRGB: 0xe0f5ed))
    .background(Color(hexRGB: 0x112833))
  }
}
