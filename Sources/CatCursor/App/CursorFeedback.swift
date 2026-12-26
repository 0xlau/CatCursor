import AppKit

// Only ambiguous cursor pairs need an image comparison. Use the cursor's
// own artwork, never screen pixels or the accessibility hierarchy.
@MainActor
struct CursorFeedback {
  enum Hint: Int {
    case plain, link, zoomIn, zoomOut, horizontal, vertical, descending, ascending, text

    var lens: Bool { self == .zoomIn || self == .zoomOut }
    var axis: Double? {
      // AppKit view coordinates increase towards the top of the display.
      switch self {
      case .horizontal: return 0
      case .vertical: return .pi / 2
      case .descending: return -.pi / 4
      case .ascending: return .pi / 4
      default: return nil
      }
    }
  }

  private struct Shape: Hashable {
    let width, height, x, y: CGFloat
    @MainActor init(_ cursor: NSCursor) {
      let size = cursor.image.size
      width = size.width
      height = size.height
      x = cursor.hotSpot.x
      y = cursor.hotSpot.y
    }
  }
  private struct Reference {
    let hint: Hint
    let pixels: [UInt8]
  }
  private static let hand = Shape(.pointingHand)
  private static let tools: [Shape: [Reference]] = {
    var table = [Shape: [Reference]]()
    @MainActor func add(_ cursor: NSCursor, _ hint: Hint) {
      let key = Shape(cursor)
      let pixels = hint.lens || hint == .ascending || hint == .descending ? raster(cursor) : []
      table[key, default: []].append(Reference(hint: hint, pixels: pixels))
    }
    if #available(macOS 15.0, *) {
      add(.zoomIn, .zoomIn)
      add(.zoomOut, .zoomOut)
      add(.columnResize, .horizontal)
      add(.rowResize, .vertical)
      add(.frameResize(position: .left, directions: .all), .horizontal)
      add(.frameResize(position: .top, directions: .all), .vertical)
      add(.frameResize(position: .topLeft, directions: .all), .descending)
      add(.frameResize(position: .topRight, directions: .all), .ascending)
    } else {
      add(.resizeLeftRight, .horizontal)
      add(.resizeUpDown, .vertical)
    }
    table.removeValue(forKey: Shape(.arrow))
    add(.iBeam, .text)
    return table
  }()

  private static func raster(_ cursor: NSCursor) -> [UInt8] {
    guard let image = cursor.image.cgImage(forProposedRect: nil, context: nil, hints: nil) else { return [] }
    let side = 24
    var pixels = [UInt8](repeating: 0, count: side * side * 4)
    let rendered = pixels.withUnsafeMutableBytes { bytes -> Bool in
      guard let context = CGContext(data: bytes.baseAddress, width: side, height: side,
        bitsPerComponent: 8, bytesPerRow: side * 4, space: CGColorSpaceCreateDeviceRGB(),
        bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue) else { return false }
      context.interpolationQuality = .medium
      context.draw(image, in: CGRect(x: 0, y: 0, width: side, height: side))
      return true
    }
    return rendered ? pixels : []
  }

  static func hint(for cursor: NSCursor?) -> Hint {
    guard let cursor else { return .plain }
    let shape = Shape(cursor)
    if shape == hand { return .link }
    guard let matches = tools[shape], let first = matches.first else { return .plain }
    if matches.allSatisfy({ $0.hint == first.hint }) { return first.hint }
    let pixels = raster(cursor)
    guard !pixels.isEmpty else { return .plain }
    var selected = Hint.plain, best = Int.max
    for ref in matches where ref.pixels.count == pixels.count {
      var error = 0
      for i in pixels.indices { error += abs(Int(pixels[i]) - Int(ref.pixels[i])) }
      if error < best { best = error; selected = ref.hint }
      else if error == best { selected = .plain }
    }
    return selected
  }

  private var nextSample = 0.0
  private var lastPoint: CGPoint?
  private var settlingUntil = 0.0
  private var modifiers: NSEvent.ModifierFlags = []
  private(set) var hint = Hint.plain
  private var held = false
  private var downAt = -1.0
  private var upAt = -1.0
  private var lastFrame = 0.0
  private var focus = 0.0
  private(set) var offset = 0.0
  private(set) var glyph = PointerGlyph()

  // Keep the insertion point or resize axis stable across a drag even if
  // the application replaces its cursor on mouse-down. Resample on release.
  mutating func sample(at point: CGPoint, time: Double, pressed: Bool,
    flags: NSEvent.ModifierFlags = [], read: () -> NSCursor?) {
    if point != lastPoint {
      lastPoint = point
      settlingUntil = time + 0.35
    }
    let keys = flags.intersection([.option, .command, .control, .shift])
    if held != pressed || keys != modifiers {
      nextSample = 0
      settlingUntil = time + 0.35
      modifiers = keys
    }
    if pressed && (held || hint.axis != nil || hint == .text) { return }
    guard time >= nextSample, time <= settlingUntil else { return }
    hint = Self.hint(for: read())
    nextSample = time + (hint.lens || hint.axis != nil || hint == .text ? 0.05 : 0.085)
  }

  mutating func animate(at time: Double, pressed: Bool, reduced: Bool) {
    let dt = min(0.04, max(0, time - lastFrame))
    lastFrame = time
    glyph.advance(toward: hint, dt: dt, reduced: reduced)
    if pressed != held {
      held = pressed
      if pressed { downAt = time } else { upAt = time }
    }
    let target = hint == .link ? 1.0 : 0
    focus += (target - focus) * (1 - exp(-dt / 0.045))
    if abs(target - focus) < 0.01 { focus = target }
    if reduced { offset = pressed ? -1 : target; return }
    let release = max(upAt, downAt + 0.052)
    var size = 1.6 * focus
    if held || time < release {
      size = -1.35
    } else if time - release < 0.19 {
      let u = (time - release) / 0.19
      size += (1 - u) * (1 - u) * (8 * sin(.pi * u) - 1.35 - size)
    }
    offset = (size * 8).rounded() / 8
  }
}

// All channels are reversible. Leaving midway retracts from the current
// extent, and switching zoom direction changes only the vertical stroke.
struct PointerGlyph: Equatable, Sendable {
  private(set) var lens = 0.0
  private(set) var plus = 0.0
  private(set) var arrows = 0.0
  private(set) var angle = 0.0
  private(set) var beam = 0.0

  mutating func advance(toward hint: CursorFeedback.Hint, dt: Double, reduced: Bool) {
    func move(_ value: Double, _ show: Bool, duration: Double) -> Double {
      let step = reduced ? 1 : dt / duration
      return show ? min(1, value + step) : max(0, value - step)
    }
    if hint.lens {
      let positive = hint == .zoomIn
      plus = lens == 0 ? (positive ? 1 : 0) : move(plus, positive, duration: 0.08)
    }
    if let target = hint.axis {
      // A line has the same orientation after a half-turn.
      let difference = (target - angle).remainder(dividingBy: .pi)
      let limit = dt * 18
      if arrows == 0 || reduced { angle = target }
      else { angle += max(-limit, min(limit, difference)) }
    }
    beam = move(beam, hint == .text, duration: hint == .text ? 0.11 : 0.10)
    lens = move(lens, hint.lens, duration: hint.lens ? 0.12 : 0.10)
    arrows = move(arrows, hint.axis != nil, duration: hint.axis != nil ? 0.125 : 0.10)
  }

  private func ease(_ value: Double) -> Double { value * value * (3 - 2 * value) }

  func draw(in bounds: NSRect, diameter: Int, offset: Double) {
    NSColor.clear.setFill()
    bounds.fill(using: .copy)
    let center = NSPoint(x: bounds.midX, y: bounds.midY)
    let edge = NSColor.white.withAlphaComponent(0.68)
    let expanded = ease(lens) * (1 - ease(beam))
    let radius = min(5.25, max(1.5, (Double(diameter) + offset) / 2))
    let r = radius + expanded * (6.9 + Double(diameter - 6) * 0.3 + offset * 0.31 - radius)
    func point(_ x: Double, _ y: Double) -> NSPoint {
      NSPoint(x: center.x + x, y: center.y + y)
    }
    func outlined(_ path: NSBezierPath, width: Double) {
      path.lineCapStyle = .round
      path.lineJoinStyle = .round
      edge.setStroke()
      path.lineWidth = width + 1.1
      path.stroke()
      NSColor.black.setStroke()
      path.lineWidth = width
      path.stroke()
    }
    if arrows > 0 && beam < 1 {
      let fraction = ease(arrows) * (1 - ease(beam))
      let shaft = NSBezierPath()
      let tip = r + 9.6 * fraction
      let c = cos(angle), s = sin(angle)
      for direction in [-1.0, 1.0] {
        func rotated(_ x: Double, _ y: Double) -> NSPoint {
          point(direction * (x*c-y*s), direction * (x*s+y*c))
        }
        shaft.move(to: rotated(0, 0))
        shaft.line(to: rotated(tip, 0))
        shaft.move(to: rotated(tip - 3.2*fraction, 3.2*fraction))
        shaft.line(to: rotated(tip, 0))
        shaft.line(to: rotated(tip - 3.2*fraction, -3.2*fraction))
      }
      outlined(shaft, width: 1.55)
    }
    if expanded > 0 {
      let handle = NSBezierPath()
      let end = (r + 5.3 * expanded) / sqrt(2.0)
      handle.move(to: center)
      handle.line(to: point(end, -end))
      outlined(handle, width: 2.6 * expanded)
    }
    if beam > 0 {
      // The round stroke caps form the original dot at zero extension.
      // Narrow the stem first so neither the dot nor its click rebound
      // obscures the gap between characters once the I-beam has opened.
      let narrow = ease(min(1, beam / 0.80))
      let width = 2*r + (1.15 - 2*r) * narrow
      let height = 7.45 * ease(beam)
      let end = 2.65 * ease(max(0, (beam - 0.38) / 0.62))
      let path = NSBezierPath()
      path.move(to: point(0, -height))
      path.line(to: point(0, height))
      if end > 0 {
        for y in [-height, height] {
          path.move(to: point(-end, y))
          path.line(to: point(end, y))
        }
      }
      outlined(path, width: width)
      return
    }
    let rect = NSRect(x: center.x-r, y: center.y-r, width: 2*r, height: 2*r)
    edge.setFill()
    NSBezierPath(ovalIn: rect.insetBy(dx: -0.5, dy: -0.5)).fill()
    NSColor.black.setFill()
    NSBezierPath(ovalIn: rect).fill()
    if expanded > 0 {
      let cross = NSBezierPath()
      let half = 3.15 * expanded
      cross.lineCapStyle = .round
      cross.lineWidth = 1.55
      cross.move(to: point(-half, 0))
      cross.line(to: point(half, 0))
      if plus > 0 {
        cross.move(to: point(0, -half * ease(plus)))
        cross.line(to: point(0, half * ease(plus)))
      }
      NSColor.white.withAlphaComponent(expanded).setStroke()
      cross.stroke()
    }
  }
}
