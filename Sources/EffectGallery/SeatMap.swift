import SwiftTUI

/// An ordinary seating chart. Every label stays mounted while the reservation
/// enters or leaves its seat, and the feedback modifier wraps the whole chart.
struct SeatMap: View {
  let width: Int
  let height: Int
  let reservation: CellPoint?

  var columns: Int { max(1, min(12, width / 7)) }
  var rows: Int { max(1, min(12, height / 3)) }

  func seat(at location: UnitPoint) -> CellPoint {
    func index(_ fraction: Double, length: Int, count: Int) -> Int {
      let cell = min(length - 1, max(0, Int(fraction * Double(length))))
      return ((cell + 1) * count - 1) / length
    }
    return .init(
      x: index(location.x, length: width, count: columns),
      y: index(location.y, length: height, count: rows))
  }

  var body: some View {
    VStack(spacing: 0) {
      ForEach(0..<rows, id: \.self) { row in
        HStack(spacing: 0) {
          ForEach(0..<columns, id: \.self) { column in
            let w = (column + 1) * width / columns - column * width / columns
            let h = (row + 1) * height / rows - row * height / rows
            let name = String(UnicodeScalar(65 + row)!) + String(column + 1)
            ZStack {
              Text(name)
                .foregroundStyle(Self.ink)
                .frame(width: max(1, w - 1), height: max(1, h - 1))
                .background((row + column).isMultiple(of: 2) ? Self.light : Self.dark)
              if reservation == CellPoint(x: column, y: row) {
                Text("✓ " + name).bold()
                  .foregroundStyle(Self.floor)
                  .frame(width: max(1, w - 1), height: max(1, h - 1))
                  .background(Self.selected)
                  .transition(.opacity.combined(with: .offset(y: 1)))
              }
            }.frame(width: w, height: h, alignment: .topLeading)
          }
        }
      }
    }.background(Self.floor)
  }

  private static let ink = Color(hexRGB: 0xb2d2d0)
  private static let light = Color(hexRGB: 0x497c80)
  private static let dark = Color(hexRGB: 0x396e75)
  private static let floor = Color(hexRGB: 0x25474e)
  private static let selected = Color(hexRGB: 0xefa974)
}
