import AppKit
// Compiled only for the local app smoke test.
import SwiftUI
import WebKit

let app = NSApplication.shared
app.setActivationPolicy(.accessory)
let agent = CatAgent()
app.delegate = agent
@MainActor func findWeb(_ v: NSView) -> WKWebView? {
  if let w = v as? WKWebView { return w }
  for s in v.subviews { if let w = findWeb(s) { return w } }
  return nil
}

func checkInput() {
  var d = DragGestureState()
  precondition(!d.sample(.zero, down: true, at: 0))
  precondition(!d.sample(.zero, down: true, at: 0.15))
  precondition(d.sample(.zero, down: true, at: 0.23))
  precondition(d.sample(CGPoint(x: 5, y: 0), down: true, at: 0.5))
  precondition(!d.sample(.zero, down: false, at: 0.6))
  precondition(!d.sample(.zero, down: true, at: 1))
  precondition(d.sample(CGPoint(x: 20, y: 0), down: true, at: 1.02))
  for hz in [30, 60, 120] {
    for speed in [300.0, 600, 1200, 2400] {
      var f = CatFollower()
      let target = CGPoint(x: 720, y: -960)
      var p = f.advance(to: .zero, at: 0, speed: speed, dragging: false)
      for i in 1...Int(1200 / speed * Double(hz) + 1) {
        let t = Double(i) / Double(hz)
        p = f.advance(to: target, at: t, speed: speed, dragging: false)
        precondition(abs(hypot(p.x, p.y) - min(t * speed, 1200)) < 0.00001)
      }
      precondition(p == target)
      let reverse = f.advance(to: .zero, at: 8, speed: speed, dragging: false)
      precondition(reverse != .zero)
      precondition(f.advance(to: .zero, at: 8.01, speed: speed, dragging: true) == .zero)
      precondition(f.advance(to: target, at: 8.02, speed: speed, dragging: false) != target)
      precondition(
        f.advance(to: target, at: 8.03, speed: CatFollower.instant, dragging: false) == target)
    }
  }
  print("Long hold, drag release and 12 follow-speed trajectories passed")
}

@MainActor func checkPanel() async throws {
  let defaults = UserDefaults.standard
  precondition(!agent.hiding)
  agent.stop()
  agent.asleep = false
  defaults.set(300.0, forKey: CatPrefs.speed)
  let first = CGPoint(x: 450, y: 450)
  let destination = CGPoint(x: 1050, y: 450)
  for i in 0...28 {
    let p = i == 0 ? first : destination
    let button = i >= 4 && i < 28 ? 1 : 0
    agent.updateOverlay(at: p, buttons: button, time: Double(i) / 60)
    while agent.busy { try await Task.sleep(for: .milliseconds(2)) }
    let center = CGPoint(x: agent.panel.frame.midX, y: agent.panel.frame.midY)
    if i == 1 { precondition(abs(center.x - 455) < 1) }
    if i == 20 {
      precondition(agent.drag.dragging && agent.panel.level == agent.draggingLevel)
      precondition(hypot(center.x - destination.x, center.y - destination.y) < 1)
    }
    if i == 28 { precondition(!agent.drag.dragging && agent.panel.level == .statusBar) }
  }
  precondition(agent.ready && agent.panel.ignoresMouseEvents && !agent.hiding)
  agent.stop()
  agent.asleep = true
  defaults.removeObject(forKey: CatPrefs.speed)
  print("NSPanel slow follow, drag catch-up and click-through passed")
}

@MainActor func checkRendering() async throws {
  let result = try await agent.web.evaluateJavaScript(
    """
    (()=>{
      const states = new Set(), heights=[], pixels=new Set();
      for (let i=0; i<105; i++) {
        last=performance.now()-16.67;
        states.add(paint(10000+i*3,10000,0,i===0,true,1.15,42,i>=26,0,0,'',0));
        if(i<40)continue;
        const data=ctx.getImageData(468,468,24,24).data;
        if (!data.some(v=>v)) throw Error('Paws missed pointer');
        heights.push(catFrame.pose.legBL.y);
        // Compare silhouettes left of the paws to rule out a moving flat sticker.
        const image=ctx.getImageData(200,320,220,200).data;
        let n=0;
        for (let a=3;a<image.length;a+=16) n+=image[a];
        pixels.add(n);
      }
      if (pixels.size<12 || Math.max(...heights)<3 || !states.has("stretch")) throw Error('Drag stopped');
      return pixels.size;
    })()
    """)
  print("WebKit distinct moving drag samples", result as? Int ?? 0)
}

@MainActor func captureSettings(_ view: NSView, suffix: String = "") throws {
  guard let image = view.bitmapImageRepForCachingDisplay(in: view.bounds) else { exit(8) }
  view.cacheDisplay(in: view.bounds, to: image)
  // Verify the actual SwiftUI buttons, since successful NSImage lookup alone
  // does not guarantee the image inside the button is drawn.
  let ratio = CGFloat(image.pixelsWide) / view.bounds.width
  var black = 0
  var orange = 0
  for y in 47..<68 {
    for x in 314..<398 {
      guard
        let color = image.colorAt(x: Int(CGFloat(x) * ratio), y: Int(CGFloat(y) * ratio))?
          .usingColorSpace(.sRGB),
        color.alphaComponent > 0.8
      else { continue }
      if x < 346 && color.redComponent < 0.22 && color.greenComponent < 0.22 { black += 1 }
      if x > 365 && color.redComponent > 0.75 && color.greenComponent < 0.71
        && color.blueComponent < 0.42
      {
        orange += 1
      }
    }
  }
  print("Portrait coverage", black, orange)
  precondition(black > 60 && orange > 60)
  if let name = ProcessInfo.processInfo.environment["CAT_SETTINGS_CAPTURE"] {
    try image.representation(using: .png, properties: [:])?.write(
      to: URL(fileURLWithPath: name + suffix + ".png"))
  }
}

@MainActor func checkSettings() async throws {
  let defaults = UserDefaults.standard
  precondition(
    agent.status.menu?.items.filter { !$0.isSeparatorItem }.map(\.title) == [
      String(localized: "Settings…"), String(localized: "Quit"),
    ])
  precondition(NSImage(named: "black") != nil && NSImage(named: "orange") != nil)
  let window = NSWindow(contentViewController: NSHostingController(rootView: CatSettings()))
  window.styleMask = [.titled, .closable]
  window.contentView?.wantsLayer = true
  window.contentView?.layer?.backgroundColor = NSColor.windowBackgroundColor.cgColor
  window.isReleasedWhenClosed = false
  window.ignoresMouseEvents = true
  window.orderBack(nil)
  try await Task.sleep(for: .milliseconds(700))
  guard let view = window.contentView, let preview = findWeb(view) else { exit(4) }
  let js = "ctx.getImageData(0,0,canvas.width,canvas.height).data.some(v=>v)"
  let pixels = try await preview.evaluateJavaScript(js)
  precondition(pixels as? Bool == true)
  print("Rendered settings", view.frame, "preview", preview.frame)
  try captureSettings(view)
  let before = try await preview.evaluateJavaScript("canvas.toDataURL()") as? String
  defaults.set(true, forKey: CatPrefs.coat)
  defaults.set(140.0, forKey: CatPrefs.size)
  defaults.set(25.0, forKey: CatPrefs.gap)
  defaults.set(true, forKey: CatPrefs.hideCursor)
  try await Task.sleep(for: .milliseconds(250))
  precondition(agent.wantsHiddenCursor)
  try captureSettings(view, suffix: "-orange")
  let after = try await preview.evaluateJavaScript("canvas.toDataURL()") as? String
  precondition(before != after)
  defaults.set(false, forKey: CatPrefs.hideCursor)
  precondition(!agent.wantsHiddenCursor)
  window.orderOut(nil)
  print("Menu, images, toggle and live preview passed")
}

checkInput()
agent.asleep = true
let suite = Bundle.main.bundleIdentifier!
precondition(suite.hasPrefix("io.github.0xlau.CatCursorProbe."))
UserDefaults.standard.set(false, forKey: CatPrefs.hideCursor)
Task { @MainActor in
  do {
    while !agent.ready { try await Task.sleep(for: .milliseconds(10)) }
    agent.timer?.invalidate()
    try await checkPanel()
    try await checkRendering()
    try await checkSettings()
    UserDefaults.standard.removePersistentDomain(forName: suite)
    exit(0)
  } catch {
    print(error)
    exit(1)
  }
}
DispatchQueue.main.asyncAfter(deadline: .now() + 15) { exit(7) }
app.run()
