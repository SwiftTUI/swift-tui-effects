@_spi(Gallery) import SwiftTUIEffects
import SwiftTUIRuntime
import Testing

@MainActor
@Suite("Feedback frames")
struct FeedbackShaderTests {
  private func draw(_ content: some View) -> [[RasterCell]] {
    let scene = content.frame(width: 36, height: 13, alignment: .center)
    let frame = DefaultRenderer().render(scene, proposal: .init(width: 36, height: 13))
    #expect(frame.diagnostics.runtime.issues.isEmpty)
    return frame.rasterSurface.cells
  }

  private var label: some View {
    Link("Save 界", destination: "https://example.com/save")
      .foregroundStyle(Color(hexRGB: 0x587599))
  }

  @Test("Shake moves the entire painted view in alternating, shrinking swings")
  func shake() {
    let panel = label.padding(1).background(.blue)
    for (phase, columns): (Double, Int) in [(1.0 / 12, 4), (0.25, -3), (5.0 / 12, 2), (0.75, 1)] {
      #expect(draw(panel.feedbackEffect(.shake, progress: phase)) == draw(panel.offset(x: columns)))
    }
  }

  @Test("Jump lifts the whole view four rows, lands, and rebounds one row")
  func jump() {
    let panel = label.padding(1).background(.blue)
    let samples: [(Double, Int)] = [
      (0, 0), (1.0 / 6, 3), (1.0 / 3, 4), (0.5, 3), (2.0 / 3, 0), (5.0 / 6, 1), (1, 0),
    ]
    for (phase, height) in samples {
      #expect(draw(panel.feedbackEffect(.jump, progress: phase)) == draw(panel.offset(y: -height)))
    }
  }

  @Test("The shine moves along existing linked text and keeps wide glyphs intact")
  func shine() {
    let baseline = draw(label)
    let row = baseline.firstIndex { $0.contains { $0.character == "S" } }!
    let early = draw(label.feedbackEffect(.shine, progress: 0.32))
    let late = draw(label.feedbackEffect(.shine, progress: 0.69))
    func brightColumns(_ frame: [[RasterCell]]) -> [Int] {
      baseline[row].indices.filter { baseline[row][$0].style != frame[row][$0].style }
    }
    let earlyColumns = brightColumns(early)
    let lateColumns = brightColumns(late)
    #expect(!earlyColumns.isEmpty && !lateColumns.isEmpty)
    #expect((earlyColumns.first ?? 36) < (lateColumns.first ?? 0))
    for frame in [early, late] {
      #expect(frame.flatMap { $0.map(\.character) } == baseline.flatMap { $0.map(\.character) })
      #expect(frame[row].map(\.spanWidth) == baseline[row].map(\.spanWidth))
      #expect(frame[row].map(\.hyperlink) == baseline[row].map(\.hyperlink))
    }
    #expect(baseline[row].contains { $0.hyperlink == "https://example.com/save" })
  }

  @Test("The shine spreads across the strip with a softer peak on ink and paper")
  func shineBand() throws {
    let strip = Text(String(repeating: "X", count: 51)).foregroundStyle(.black).background(.black)
    let frame = DefaultRenderer().render(
      strip.feedbackEffect(.shine, progress: 0.5), proposal: .init(width: 51, height: 1))
    let row = try #require(frame.rasterSurface.cells.first)
    let lit = row.indices.filter { row[$0].style?.foregroundColor != .black }
    #expect(lit == Array(16...34))

    let peak = Color(hexRGB: 0xfff4cf).relativeLuminance
    let ink = try #require(row[25].style?.foregroundColor)
    let paper = try #require(row[25].style?.backgroundColor)
    #expect(abs(ink.relativeLuminance / peak - 0.70) < 0.005)
    #expect(abs(paper.relativeLuminance / peak - 0.28 * 0.70) < 0.005)
  }

  @Test("The same burst replays outside its label without carrying its link")
  func burst() {
    let baseline = draw(label)
    let first = draw(label.feedbackEffect(.sparkBurst(seed: 42), progress: 0.43))
    #expect(first == draw(label.feedbackEffect(.sparkBurst(seed: 42), progress: 0.43)))
    #expect(first != draw(label.feedbackEffect(.sparkBurst(seed: 43), progress: 0.43)))
    #expect(first != draw(label.feedbackEffect(.sparkBurst(seed: 42), progress: 0.72)))

    let labelRow = baseline.firstIndex { $0.contains { $0.character == "S" } }!
    var sparks = 0
    for (y, row) in first.enumerated() {
      for (x, cell) in row.enumerated() {
        if let scalar = cell.character.unicodeScalars.first,
          (0x2801...0x28ff).contains(scalar.value)
        {
          sparks += 1
          #expect(cell.hyperlink == nil)
          #expect(y < labelRow && y >= labelRow - 4)
        } else {
          #expect(cell == baseline[y][x])
        }
      }
    }
    #expect(sparks >= 3)
  }

  @Test("A ripple bends narrow letters and preserves links and wide spans")
  func ripple() {
    let panel = VStack(alignment: .leading, spacing: 0) {
      Text("ABCDEFGHIJKLMNOPQRSTUVWXYZ")
      HStack(spacing: 0) {
        Text("ABCDEFGHIJ")
        label
        Text("RSTUVWXYZ")
      }
      Text("abcdefghijklmnopqrstuvwxyz")
      Text("01234567890123456789012345")
    }
    let baseline = draw(panel)
    var sawDisplacement = false
    for progress in [0.25, 0.38, 0.54, 0.67, 0.81] {
      let frame = draw(panel.feedbackEffect(.ripple, progress: progress))
      for (y, row) in frame.enumerated() {
        for (x, cell) in row.enumerated() {
          let original = baseline[y][x]
          #expect(cell.spanWidth == original.spanWidth)
          #expect(cell.continuationLeadX == original.continuationLeadX)
          #expect(cell.hyperlink == original.hyperlink)
          if original.hyperlink != nil || original.spanWidth != 1 {
            #expect(cell.character == original.character)
          } else if cell.character != original.character {
            sawDisplacement = true
            #expect(cell.character != " " && original.character != " ")
          }
        }
      }
    }
    #expect(sawDisplacement)
  }

  @Test("Directional highlights move outward across a uniformly painted surface")
  func rippleReflection() throws {
    let paper = Color(hexRGB: 0x30484e)
    let board = Text(" ").frame(width: 41, height: 17).background(paper)
    func litColumns(_ phase: Double) -> [Int] {
      let cells = DefaultRenderer().render(
        board.feedbackEffect(.ripple, progress: phase),
        proposal: .init(width: 41, height: 17)
      ).rasterSurface.cells
      return cells[8].indices.filter {
        (cells[8][$0].style?.backgroundColor?.red ?? 0) > paper.red + 0.03
      }
    }
    let early = litColumns(0.16)
    let late = litColumns(0.56)
    let earlyRadius = try #require(early.map { abs($0 - 20) }.max())
    let lateRadius = try #require(late.map { abs($0 - 20) }.max())
    #expect(lateRadius > earlyRadius)
    #expect(late != late.reversed().map { 40 - $0 })
  }

  @Test("The ripple refracts painted edges and a flat or idle surface restores the subject")
  func rippleRefraction() {
    let board = HStack(spacing: 0) {
      ForEach(0..<6, id: \.self) { column in
        Text(" ").frame(width: 5, height: 9)
          .background(column.isMultiple(of: 2) ? Color(hexRGB: 0x0000ff) : Color(hexRGB: 0x00ff00))
      }
    }
    let plain = draw(board)
    let bent = draw(board.feedbackEffect(.ripple, progress: 0.35))
    // Refraction mixes neighboring green and blue stripes. Lighting alone adds red as well.
    #expect(
      bent.joined().contains { cell in
        guard let color = cell.style?.backgroundColor else { return false }
        return min(color.green, color.blue) > color.red + 0.3
      })
    #expect(draw(board.feedbackEffect(.ripple, progress: 1)) == plain)
    #expect(
      draw(
        board.feedbackEffect(.ripple, progress: 0.35)
          .environment(\.accessibilityPreferences.reduceMotion, true)) == plain)
    #expect(draw(board.feedbackEffect(.ripple(.init(amplitude: 0)), progress: 0.35)) == plain)
  }

  @Test("A default ripple uses the selected wave shape and plays for 1.65 seconds")
  func rippleDefaults() {
    let defaults = RippleConfiguration(
      amplitude: 1.1, wavelength: 8, wake: 0.85, duration: .milliseconds(1650))
    #expect(FeedbackEffect.ripple == .ripple(defaults))
    #expect(FeedbackEffect.ripple.duration == defaults.duration)
  }

  @Test("Nonfinite inputs fall back to the default wave and finite inputs stay bounded")
  func rippleInputs() {
    let board = Text("ABCDEFGHIJKLMN").padding(2).background(.blue)
    var water = RippleConfiguration(amplitude: .nan, wavelength: .infinity, wake: -.infinity)
    #expect(
      draw(board.feedbackEffect(.ripple(water), progress: 0.28))
        == draw(board.feedbackEffect(.ripple, progress: 0.28)))
    water.amplitude = -100
    #expect(draw(board.feedbackEffect(.ripple(water), progress: 0.28)) == draw(board))
  }

  @Test("Cyan and rose impressions separate above and below a linked label")
  func echoes() {
    let baseline = draw(label)
    let y = baseline.firstIndex { $0.contains { $0.character == "S" } }!
    let x = baseline[y].firstIndex { $0.character == "S" }!
    let mid = draw(label.feedbackEffect(.chromaticEcho, progress: 0.5))
    #expect(mid[y] == baseline[y])
    let up = mid[y - 1][x - 3]
    let down = mid[y + 1][x + 3]
    #expect(up.character == "S" && down.character == "S")
    #expect(up.style?.foregroundColor != down.style?.foregroundColor)
    #expect(up.hyperlink == nil && down.hyperlink == nil)
    #expect(mid[y - 1].contains { $0.character == "界" && $0.spanWidth == 2 })
    let quarter = draw(label.feedbackEffect(.chromaticEcho, progress: 0.25))
    #expect(quarter[y - 1][x - 2].character == "S" && quarter[y + 1][x + 2].character == "S")
    for (row, cells) in mid.enumerated() where abs(row - y) > 1 {
      #expect(cells == baseline[row])
    }
    let early = draw(label.feedbackEffect(.chromaticEcho, progress: 0.08))
    #expect(early == draw(label.feedbackEffect(.chromaticEcho, progress: 0.92)))
    #expect(early != mid)
  }

  @Test("Jelly gets shorter and wider, then taller and narrower about the same lower edge")
  func jelly() {
    let panel = VStack(alignment: .leading, spacing: 0) {
      ForEach(0..<5, id: \.self) { _ in Text("ABCDEFGHIJKL") }
    }
    func footprint(_ frame: [[RasterCell]]) -> CellRect {
      let rows = frame.indices.filter { y in frame[y].contains { $0.character != " " } }
      let columns = frame[rows[0]].indices.filter { x in frame[rows[0]][x].character != " " }
      return CellRect(
        origin: .init(x: columns.first!, y: rows.first!),
        size: .init(width: columns.count, height: rows.count))
    }
    let original = footprint(draw(panel))
    let squash = footprint(draw(panel.feedbackEffect(.jelly, progress: 0.1)))
    let stretch = footprint(draw(panel.feedbackEffect(.jelly, progress: 0.3)))
    #expect(squash.size.width > original.size.width && squash.size.height < original.size.height)
    #expect(stretch.size.width < original.size.width && stretch.size.height > original.size.height)
    #expect(stretch.maxY == original.maxY && squash.maxY == original.maxY)
    #expect(original.origin.x - squash.origin.x <= 4 && original.origin.y - stretch.origin.y <= 2)

    for progress in [0.1, 0.30, 0.46, 0.63] {
      let frame = draw(label.feedbackEffect(.jelly, progress: progress))
      for row in frame {
        for (x, cell) in row.enumerated() where cell.character == "界" {
          #expect(cell.spanWidth == 2 && row[x + 1].continuationLeadX == x)
        }
      }
    }
  }

  @Test("Nested rounded focus outlines travel into the margin while the original link stays intact")
  func focusRings() {
    let baseline = draw(label)
    let y = baseline.firstIndex { $0.contains { $0.character == "S" } }!
    let x = baseline[y].firstIndex { $0.character == "S" }!
    let early = draw(label.feedbackEffect(.focusRings, progress: 0.08))
    let double = draw(label.feedbackEffect(.focusRings, progress: 0.42))
    func leftCrossings(_ frame: [[RasterCell]]) -> [Int] {
      (0..<x).filter { frame[y][$0].character != " " }
    }
    let firstCrossings = leftCrossings(early)
    let bothCrossings = leftCrossings(double)
    #expect(!firstCrossings.isEmpty && !bothCrossings.isEmpty)
    #expect((bothCrossings.first ?? x) < (firstCrossings.first ?? 0))
    #expect(zip(bothCrossings, bothCrossings.dropFirst()).contains { $1 - $0 > 1 })
    for frame in [early, double] {
      for (row, cells) in frame.enumerated() {
        for (column, cell) in cells.enumerated() {
          if cell != baseline[row][column] {
            let scalar = cell.character.unicodeScalars.first!.value
            #expect((0x2801...0x28ff).contains(scalar))
            #expect(cell.hyperlink == nil && baseline[row][column].hyperlink == nil)
            #expect(abs(row - y) <= 4 && (x - 8..<x + 7 + 8).contains(column))
          }
        }
      }
    }
  }

  @Test("Feedback lights the same displayed ink and paper on normal and reverse-video cells")
  func reverseVideo() throws {
    func subject(reverse: Bool) -> some View {
      ForeignSurface(payload: InkAndPaperFixture(reverse: reverse)).frame(width: 18, height: 9)
    }
    func displayed(_ cell: RasterCell) -> (ink: Color?, paper: Color?) {
      let style = cell.style
      return style?.emphasis.contains(.reverse) == true
        ? (style?.backgroundColor, style?.foregroundColor)
        : (style?.foregroundColor, style?.backgroundColor)
    }
    for (effect, progress): (FeedbackEffect, Double) in [
      (.shine, 0.47), (.ripple, 0.23), (.sparkBurst(seed: 10), 0.13), (.chromaticEcho, 0.5),
    ] {
      let regular = draw(subject(reverse: false).feedbackEffect(effect, progress: progress))
      let reverse = draw(subject(reverse: true).feedbackEffect(effect, progress: progress))
      try #require(regular.map(\.count) == reverse.map(\.count))
      var paperPoints: [CellPoint] = []
      var repainted: [CellPoint] = []
      for (y, row) in regular.enumerated() {
        for (x, cell) in row.enumerated() {
          let other = reverse[y][x]
          let colors = displayed(cell)
          #expect(cell.character == other.character)
          #expect(colors == displayed(other))
          let point = CellPoint(x: x, y: y)
          if colors.paper == InkAndPaperFixture.paper { paperPoints.append(point) }
          if cell.character != " " && colors.ink != InkAndPaperFixture.ink {
            repainted.append(point)
          }
        }
      }
      #expect(!repainted.isEmpty)
      if case .sparkBurst = effect {
        // The outermost undisturbed spaces mark the original painted rectangle, even when
        // the raster extends to include sparks beyond the subject.
        let left = try #require(paperPoints.map(\.x).min())
        let top = try #require(paperPoints.map(\.y).min())
        let bounds = CellRect(origin: .init(x: left, y: top), size: .init(width: 18, height: 9))
        let inside = repainted.filter(bounds.contains)
        #expect(!inside.isEmpty)
        for dot in inside {
          #expect(displayed(regular[dot.y][dot.x]).paper == InkAndPaperFixture.paper)
        }
      }
    }
  }

  @Test("Feedback returns the original raster at both ends")
  func endpoints() {
    let baseline = draw(label)
    for effect: FeedbackEffect in [
      .jump, .shake, .shine, .ripple, .sparkBurst(), .chromaticEcho, .jelly, .focusRings,
    ] {
      for frame in [0.0, 1.0, -.infinity, .infinity, .nan] {
        #expect(draw(label.feedbackEffect(effect, progress: frame)) == baseline)
      }
    }
  }
}

/// The two arrangements have identical display colors and opposite stored channels.
private struct InkAndPaperFixture: ForeignSurfacePayload {
  let grid: ForeignGrid
  static let ink = Color(hexRGB: 0x804f28)
  static let paper = Color(hexRGB: 0x192755)

  init(reverse: Bool) {
    let ink = Self.ink
    let paper = Self.paper
    let style = ResolvedTextStyle(
      foregroundColor: reverse ? paper : ink, backgroundColor: reverse ? ink : paper,
      emphasis: reverse ? [.reverse] : [])
    var cells = Array(
      repeating: Array(repeating: RasterCell(character: " ", style: style), count: 18), count: 9)
    for (offset, letter) in "PING".enumerated() {
      cells[4][7 + offset] = RasterCell(character: letter, style: style)
    }
    grid = ForeignGrid(size: .init(width: 18, height: 9), cells: cells)
  }
}
