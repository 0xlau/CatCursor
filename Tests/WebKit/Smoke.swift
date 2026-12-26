import AppKit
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
  precondition(CursorFeedback.hint(for: .arrow) == .plain)
  precondition(CursorFeedback.hint(for: .iBeam) == .text)
  for hz in [30,60,120] {
    let dt = 1.0 / Double(hz)
    var f = CursorFeedback()
    for n in 0..<hz {
      let time = 1 + Double(n) * dt
      let down = n >= hz/4 && n < hz/2
      let previous = f.glyph.beam
      f.sample(at:CGPoint(x:n, y:40), time:time, pressed:down) {
        if down { preconditionFailure("I-beam changed during selection") }
        return n < hz/2 ? .iBeam : .arrow
      }
      f.animate(at:time, pressed:down, reduced:false)
      let beam = f.glyph.beam
      if down { precondition(f.hint == .text && beam == 1) }
      if n < hz/2 { precondition(beam >= previous) }
      else { precondition(beam <= previous) }
      if n == hz/2 { precondition(beam > 0 && beam < 1) }
      if n > 3*hz/4 { precondition(beam == 0) }
    }
  }
  var partial = PointerGlyph()
  partial.advance(toward:.text,dt:0.04,reduced:false)
  let extent = partial.beam
  partial.advance(toward:.plain,dt:0.01,reduced:false)
  precondition(partial.beam < extent && partial.beam > 0)
  partial.advance(toward:.text,dt:0.01,reduced:true)
  precondition(partial.beam == 1)
  partial.advance(toward:.plain,dt:0.01,reduced:true)
  precondition(partial.beam == 0)
  print("Text entry, drag lock, reversal, exit and reduced motion passed")
  precondition(CursorFeedback.hint(for: nil) == .plain)
  precondition(CursorFeedback.hint(for: .pointingHand) == .link)
  if #available(macOS 15.0, *) {
    let cases: [(NSCursor, CursorFeedback.Hint)] = [
      (.zoomIn,.zoomIn), (.zoomOut,.zoomOut), (.rowResize,.vertical), (.columnResize,.horizontal),
      (.frameResize(position:.topLeft,directions:.all),.descending),
      (.frameResize(position:.bottomRight,directions:.outward),.descending),
      (.frameResize(position:.topRight,directions:.inward),.ascending),
      (.frameResize(position:.bottomLeft,directions:.all),.ascending),
      (.frameResize(position:.right,directions:.inward),.horizontal),
      (.frameResize(position:.bottom,directions:.all),.vertical)
    ]
    for (tool,kind) in cases { precondition(CursorFeedback.hint(for: tool) == kind) }
    var gesture = CursorFeedback()
    gesture.sample(at:.zero,time:1,pressed:false) { .zoomIn }
    gesture.animate(at:1,pressed:false,reduced:true)
    precondition(gesture.glyph.lens == 1 && gesture.glyph.plus == 1)
    gesture.sample(at:.zero,time:2,pressed:false,flags:.option) { .zoomOut }
    gesture.animate(at:2,pressed:false,reduced:false)
    precondition(gesture.glyph.lens == 1 && gesture.glyph.plus == 0.5)
    gesture.sample(at:.zero,time:3,pressed:false,flags:[]) { .columnResize }
    gesture.animate(at:3,pressed:false,reduced:true)
    gesture.sample(at:.zero,time:3.1,pressed:true) { .arrow }
    gesture.animate(at:3.1,pressed:true,reduced:false)
    precondition(gesture.hint == .horizontal && gesture.glyph.arrows == 1)
    gesture.sample(at:.zero,time:3.2,pressed:false) { .arrow }
    gesture.animate(at:3.2,pressed:false,reduced:false)
    precondition(gesture.hint == .plain && gesture.glyph.arrows > 0 && gesture.glyph.arrows < 1)
    for hz in [30,60,120] {
      for (_,kind) in cases {
        var glyph = PointerGlyph()
        let dt = 1.0 / Double(hz)
        for _ in 0..<(hz/4) {
          let before = glyph
          glyph.advance(toward:kind,dt:dt,reduced:false)
          precondition(glyph.lens >= before.lens && glyph.arrows >= before.arrows)
        }
        precondition(kind.lens ? glyph.lens == 1 : glyph.arrows == 1 && glyph.angle == kind.axis)
        for _ in 0..<(hz/4) {
          let before = glyph
          glyph.advance(toward:.plain,dt:dt,reduced:false)
          precondition(glyph.lens <= before.lens && glyph.arrows <= before.arrows)
        }
        precondition(glyph.lens == 0 && glyph.arrows == 0)
      }
    }
    print("Zoom signs, resize axes, modifier swap, drag lock and reversible transitions passed")
  }
  var feedback = CursorFeedback()
  var reads = 0
  for i in 0...240 {
    let t = Double(i)/120
    feedback.sample(at: .zero, time:t, pressed:false) { reads += 1; return .pointingHand }
    feedback.animate(at:t, pressed:false, reduced:false)
  }
  precondition(reads <= 5 && feedback.offset > 1)
  feedback.animate(at:2.01, pressed:true, reduced:false)
  precondition(feedback.offset < -1)
  feedback.animate(at:2.03, pressed:false, reduced:false)
  precondition(feedback.offset < 0)
  feedback.animate(at:2.12, pressed:false, reduced:false)
  precondition(feedback.offset > 2)
  feedback.animate(at:2.3, pressed:false, reduced:false)
  precondition(feedback.offset <= 1.7)
  feedback.animate(at:2.4, pressed:true, reduced:true)
  feedback.animate(at:2.45, pressed:false, reduced:true)
  precondition(feedback.offset == 1)
  print("Hand, zoom, resize, click rebound and stationary sampling passed", reads)
  defaults.set(false, forKey: CatPrefs.feedback)
  let fallback = SystemDot()
  let was = NSCursor.currentSystem
  for diameter in [4, 6, 8] {
    fallback.apply(diameter: diameter, at: .zero, time: Double(diameter))
    precondition(fallback.active && NSCursor.current.hotSpot == NSPoint(x:6,y:6))
    if was != nil {
      precondition(NSCursor.currentSystem?.image.size == NSSize(width:12,height:12))
      precondition(NSCursor.currentSystem?.hotSpot == NSPoint(x:6,y:6))
    }
    fallback.restore()
    precondition(!fallback.active)
  }
  if let was {
    precondition(NSCursor.currentSystem?.hotSpot == was.hotSpot)
  }
  print("Native cursor fallback, centered hotspot and restore passed")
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
    if i == 28 { precondition(!agent.drag.dragging && agent.panel.level == .floating && agent.panel.level < .modalPanel) }
  }
  precondition(agent.ready && agent.panel.ignoresMouseEvents && !agent.hiding)
  agent.stop()
  defaults.removeObject(forKey: CatPrefs.speed)
  defaults.set(true, forKey: CatPrefs.hideCursor)
  let arrowBefore = agent.systemArrowVisible
  let loc = NSEvent.mouseLocation
  agent.updateOverlay(at: loc, buttons: 0, time: 1)
  while agent.busy { try await Task.sleep(for: .milliseconds(2)) }
  let visible = agent.dot.isVisible && agent.panel.isVisible && agent.hiding
  let originalOrigin = agent.panel.frame.origin
  let dotCenter = CGPoint(x: agent.dot.frame.midX, y: agent.dot.frame.midY)
  // Simulate a pointer reveal while the app still has its previous hide flag.
  let initiallyHidden = agent.systemArrowVisible == false
  let display = CGMainDisplayID()
  if initiallyHidden { _ = CGDisplayShowCursor(display) }
  try await Task.sleep(for: .milliseconds(40))
  let revealed = agent.systemArrowVisible == true
  agent.syncCursor()
  try await Task.sleep(for: .milliseconds(30))
  let recovered = agent.systemArrowVisible == false
  agent.updateOverlay(at: CGPoint(x: loc.x+6,y: loc.y), buttons: 0, time: 1.02)
  while agent.busy { try await Task.sleep(for: .milliseconds(2)) }
  precondition(agent.panel.frame.origin == originalOrigin)
  precondition(abs(agent.dot.frame.midX - loc.x - 6) <= 0.51)
  print("Six-point movement: real marker moved, drawing panel stayed in place")
  defaults.set(true, forKey: CatPrefs.hideIdle)
  func sampleIdle(_ time: Double, _ input: Bool, _ pressed: Int = 0) {
    agent.updateIdle(at: time, input: input, pressed: pressed)
    agent.syncCursor()
  }
  for useDot in [true, false] {
    defaults.set(useDot, forKey: CatPrefs.hideCursor)
    sampleIdle(10, true)
    sampleIdle(10.95, false)
    precondition(!agent.idleHidden && agent.dot.isVisible == useDot)
    sampleIdle(11.1, false)
    precondition(agent.idleHidden && agent.hiding && !agent.dot.isVisible && agent.panel.isVisible)
    sampleIdle(11.2, true)
    precondition(!agent.idleHidden && agent.hiding == useDot && agent.dot.isVisible == useDot)
    sampleIdle(13, false, 1)
    precondition(!agent.idleHidden && agent.dot.isVisible == useDot)
    defaults.set(false, forKey: CatPrefs.hideIdle)
    sampleIdle(15, false)
    precondition(!agent.idleHidden && agent.dot.isVisible == useDot)
    defaults.set(true, forKey: CatPrefs.hideIdle)
  }
  defaults.set(true, forKey: CatPrefs.hideCursor)
  sampleIdle(16, true)
  print("Idle dot and system arrow, wake, hold and opt-out passed")
  // Exercise the native-to-canvas handoff through the real JS argument list.
  agent.stop()
  for i in 0...74 {
    let t = 20.0 + Double(i)/60
    let wake = i == 74
    let point = CGPoint(x: loc.x + (wake ? 2 : 0), y: loc.y)
    agent.updateIdle(at: t, input: i == 0 || wake, pressed: 0)
    _ = try await agent.web.evaluateJavaScript("last=performance.now()-16.67")
    agent.updateOverlay(at: point, buttons: 0, time: t)
    while agent.busy { try await Task.sleep(for: .milliseconds(2)) }
    if i == 60 || i == 73 || wake {
      let ok = try await agent.web.evaluateJavaScript(
        wake ? "!catchBall && !oldBall" :
          "motion.matches || (!!catchBall && !!oldBall && catchBall.radius > 0)")
      precondition(ok as? Bool == true && agent.dot.isVisible == wake)
    }
  }
  print("Native handoff, paw contact and immediate recovery passed")
  let displays = [CGRect(x: 0, y: 0, width: 1512, height: 982),
    CGRect(x: -1600, y: 0, width: 1600, height: 900)]
  let popup = CGRect(x: 88, y: 110, width: 360, height: 234)
  typealias Layer = SystemSurface.Layer
  func classify(_ windows: Layer...) -> SystemSurface.Kind {
    SystemSurface.classify(windows, screens: displays)
  }
  let prompt = Layer(owner: "AuthorizationPromptService", level: 0, frame: popup)
  precondition(classify(prompt) == .covered)
  precondition(classify(Layer(owner: "Probe", level: NSWindow.Level.modalPanel.rawValue, frame: popup)) == .covered)
  precondition(classify(Layer(owner: "WindowManager", level: 19, frame: popup)) == .normal)
  precondition(classify(Layer(owner: "Finder", level: 0, frame: displays[0])) == .normal)
  precondition(agent.panel.collectionBehavior.contains(.stationary))
  precondition(agent.dot.collectionBehavior.contains(.stationary))
  for d in displays {
    let background = Layer(owner: "WindowManager", level: 19, frame: d)
    let strip = Layer(owner: "WindowManager", level: 14,
      frame: CGRect(x: d.minX, y: d.minY, width: d.width, height: 128))
    precondition(classify(background) == .desktop)
    precondition(classify(Layer(owner:"WindowManager", level:18, frame:d)) == .desktop)
    precondition(classify(strip, background) == .covered)
    precondition(classify(background, prompt) == .covered)
    precondition(classify(Layer(owner: "Dock", level: 18, frame: d)) == .covered)
    precondition(classify(Layer(owner: "Dock", level: 20, frame: d)) == .normal)
    for (x,y,w,h) in [(63.0,0.0,63.0,0.0),(0,0,63,0),(0,59,0,59),(0,0,0,0)] {
      let work = CGRect(x:d.minX+x, y:d.minY+y, width:d.width-w, height:d.height-h-33)
      let band = DockBand(screen:d, work:work)
      precondition(!band.near(CGPoint(x:d.midX,y:d.midY), in:d, reach:60))
      precondition(band.near(CGPoint(x:d.minX+5,y:d.midY), in:d, reach:60) == (x>0 || w+h==0))
      precondition(band.near(CGPoint(x:d.maxX-5,y:d.midY), in:d, reach:60) == (w>x || w+h==0))
      precondition(band.near(CGPoint(x:d.midX,y:d.minY+5), in:d, reach:60) == (y>0 || w+h==0))
    }
  }
  if let display = NSScreen.main {
    let rect = display.frame
    let work = display.visibleFrame
    let band = DockBand(screen:rect, work:work)
    let over = CGPoint(x:band.left>0 ? rect.minX+5 : band.right>0 ? rect.maxX-5 : rect.midX,
      y:band.left+band.right>0 ? rect.midY : rect.minY+5)
    agent.stop()
    for point in [over,CGPoint(x:rect.midX,y:rect.midY)] {
      agent.updateOverlay(at:point, buttons:0, time:24)
      while agent.busy { try await Task.sleep(for: .milliseconds(2)) }
      precondition(agent.panel.level == (point == over ? agent.dockLevel : .floating))
      precondition(agent.panel.level < .mainMenu && agent.panel.ignoresMouseEvents)
      precondition(agent.dot.level > agent.panel.level && agent.dot.ignoresMouseEvents)
      precondition(agent.hiding && agent.dot.isVisible && agent.panel.isVisible)
      precondition(hypot(agent.dot.frame.midX-point.x,agent.dot.frame.midY-point.y)<0.72)
    }
    print("Desktop, Dock and ordinary window levels passed",agent.dockLevel.rawValue)
  }
  // A new system layer must invalidate an in-flight paint immediately.
  agent.updateOverlay(at: loc, buttons: 0, time: 25)
  agent.observeSurface(true, at: 25, pressed: 0)
  agent.timer?.invalidate()
  try await Task.sleep(for: .milliseconds(40))
  precondition(!agent.active && agent.yieldingSurface && !agent.panel.isVisible)
  precondition(!agent.dot.isVisible && !agent.hiding && !agent.busy)
  precondition(agent.systemArrowVisible != false)
  for (time,value,button) in [(25.1,false,0), (25.2,nil,0), (25.3,false,0),
    (25.5,false,1), (25.6,false,0), (25.65,true,0), (26.0,false,0)] as [(Double,Bool?,Int)] {
    agent.observeSurface(value, at: time, pressed: button)
    precondition(agent.yieldingSurface)
  }
  agent.observeSurface(false, at: 26.15, pressed: 0)
  agent.timer?.invalidate()
  precondition(agent.active && !agent.yieldingSurface)
  agent.updateOverlay(at: loc, buttons: 0, time: 27)
  while agent.busy { try await Task.sleep(for: .milliseconds(2)) }
  precondition(agent.hiding && agent.dot.isVisible)
  if !NSWorkspace.shared.accessibilityDisplayShouldReduceMotion {
    precondition(agent.panel.alphaValue == 0 && !agent.panel.isVisible)
    let base = agent.now
    for delta in [0.055, 0.215, 0.59] {
      agent.updateOverlay(at: loc, buttons: 0, time: base + delta)
      while agent.busy { try await Task.sleep(for: .milliseconds(2)) }
      precondition(agent.dot.isVisible && agent.hiding)
      if delta < 0.1 { precondition(!agent.panel.isVisible) }
      else if delta < 0.3 { precondition(agent.panel.isVisible && (0.05...0.95).contains(agent.panel.alphaValue)) }
      else { precondition(agent.panel.alphaValue == 1) }
    }
  }
  print("System prompt, overview, multi-display, dot lead and fade-in passed")
  if #available(macOS 15.0, *), let previous = NSCursor.currentSystem {
    // Supply real AppKit shapes to the live overlay. The input coordinates
    // are internal test samples and do not move the user's pointer.
    defaults.set(true, forKey: CatPrefs.feedback)
    agent.stop()
    let r = NSScreen.main!.frame
    let cases: [(NSCursor,CursorFeedback.Hint)] = [
      (.arrow,.plain), (.iBeam,.text), (.arrow,.plain), (.pointingHand,.link), (.zoomIn,.zoomIn), (.zoomOut,.zoomOut),
      (.rowResize,.vertical), (.columnResize,.horizontal),
      (.frameResize(position:.bottomRight,directions:.all),.descending),
      (.frameResize(position:.topRight,directions:.all),.ascending), (.iBeam,.text), (.arrow,.plain)
    ]
    for (i,test) in cases.enumerated() {
      let (shape, expected) = test
      shape.set()
      let point=CGPoint(x:r.midX+Double(i), y:r.midY)
      for step in 0...10 {
        let time=35+Double(i)*0.30+Double(step)/60
        agent.updateOverlay(at:point, buttons:0, time:time)
        while agent.busy { try await Task.sleep(for:.milliseconds(2)) }
        precondition(agent.panel.isVisible && agent.dot.isVisible && agent.hiding)
        precondition(agent.systemArrowVisible != true && agent.dot.ignoresMouseEvents)
        precondition(hypot(agent.dot.frame.midX-point.x,agent.dot.frame.midY-point.y)<0.72)
      }
      let mark = agent.dot.contentView as! PointerMark
      let g = mark.glyph
      precondition(g.beam == (expected == .text ? 1 : 0),"text \(i) \(g)")
      precondition(g.lens == (expected.lens ? 1 : 0), "lens \(i) \(g)")
      if expected.lens { precondition(g.plus == (expected == .zoomIn ? 1 : 0), "sign \(i) \(g)") }
      if let axis = expected.axis {
        precondition(g.arrows == 1 && abs(sin(g.angle-axis)) < 0.001,"axis \(i) \(g)")
      } else { precondition(g.arrows == 0) }
      if expected == .link { precondition(mark.offset > 0) }
    }
    previous.set()
    print("Live AppKit text, hand, zoom, resize and return to dot passed")
  }
  let layering = agent.dot.ignoresMouseEvents && agent.dot.level > agent.draggingLevel
  agent.stop()
  defaults.set(false, forKey: CatPrefs.hideCursor)
  print("Pointer hidden / revealed / recovered / restored", initiallyHidden, revealed, recovered, agent.systemArrowVisible == true)
  if arrowBefore == true && (!initiallyHidden || !revealed || !recovered || agent.systemArrowVisible != true) { exit(13) }
  agent.toggleDot()
  precondition(agent.wantsHiddenCursor)
  agent.toggleDot()
  precondition(!agent.wantsHiddenCursor && !agent.dot.isVisible)
  agent.togglePause()
  precondition(agent.paused && !agent.active && !agent.hiding && !agent.panel.isVisible)
  agent.togglePause()
  agent.timer?.invalidate()
  agent.setCadence(sleeping: true)
  precondition(agent.quiet && agent.timer?.timeInterval == 1.0 / 8)
  agent.wakeForInput()
  precondition(!agent.quiet && agent.timer!.timeInterval < 0.009)
  agent.timer?.invalidate()
  while agent.busy { try await Task.sleep(for: .milliseconds(2)) }
  agent.stop()
  print("Menu toggle, pause, sleep throttle and early wake passed")
  precondition(visible && layering && !agent.hiding && !agent.dot.isVisible)
  precondition(hypot(loc.x - dotCenter.x,loc.y - dotCenter.y) < 0.72)
  print("Native dot at",dotCenter,"pointer",loc,"click-through, level and restore OK")
  agent.asleep = true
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
  let fast = try await agent.web.evaluateJavaScript(
    """
    (()=>{
      const scale=.641, states=new Set();
      let prev, floor=999, peak=0, turn=[], jumps=0, start, rendered=0;
      for(let i=0;i<240;i++){
        let x=700,y=200;
        if (i<100) y+=Math.min(i,100-i)*8;
        else if(i<190) {
          x=100+620*(1+Math.sin(i*.87));
          y=100+320*(1+Math.cos(i*1.13));
        } else if(i<220) {x=i%2?0:1439;y=i%3?899:0;}
        last=performance.now()-16.67;
        states.add(paint(x,y,0,i===0,false,scale,0,false,0,0,'',0,[x,1440-x,y,900-y]));
        if(!i) start=cat;
        if(cat!==start)throw Error('Unexpected rig reset');
        if(i===50||i===54||i===58||i===65||i===75)
          turn.push([i, Math.round(orbit.radius*Math.cos(orbit.angle)), Math.round(orbit.radius*Math.sin(orbit.angle))]);
        if(prev && Math.hypot(x-prev.x,y-prev.y)>145) jumps++;
        if(prev)peak=Math.max(peak,Math.abs(CatPose.wrap(orbit.angle-prev.a)));
        prev={x,y,a:orbit.angle};
        if(!Number.isFinite(orbit.angle)||!Number.isFinite(orbit.radius))throw Error('nonfinite');
        const data=ctx.getImageData(220,220,520,520).data;
        let n=0;
        for(let j=3;j<data.length;j+=64)n+=data[j]>64?1:0;
        if(n<15)throw Error('Invisible cat at '+i);
        floor=Math.min(floor,n);rendered++;
      }
      if(peak>.26||turn[0][2]>0||turn[4][2]<0||jumps<85)throw Error('U turn or speed test failed');
      return JSON.stringify({rendered,states:[...states],jumps,floor,peak,turn});
    })()
    """)
  print("Fast WebKit test",fast as? String ?? "missing")
  let gentle = try await agent.web.evaluateJavaScript(
    """
    (()=>{
      const checks=[];
      for(const dir of [1,-1]){
        let origin,prev,maxStep=0,steps=0,path=0;
        for(let i=-24;i<=50;i++){
          const offset=dir*Math.max(0,Math.min(i,12))*.5;
          last=performance.now()-16.667;
          paint(700+offset,400,0,i===-24,false,.641,0,false,0,0,'',0,[700,740,400,500],true,0,0,true,offset,0);
          const b=orbit.body;
          if(i===0) origin=prev=b.x;
          if(i<=0)continue;
          const ds=Math.hypot(b.x-prev,b.stepY);
          path+=ds; maxStep=Math.max(maxStep,ds);prev=b.x;
          if(orbit.steps>.15 && ds>.05) steps++;
        }
        if(maxStep>1.25 || steps<3 || path>8 || Math.abs((prev-origin)-6*dir)>.6)
          throw Error('Small lateral step failed: '+[maxStep,steps,path,prev-origin]);
        checks.push([dir,maxStep,steps,path]);
      }
      return JSON.stringify(checks)
    })()
    """)
  print("Gentle tracking",gentle as? String ?? "missing")
  let play = try await agent.web.evaluateJavaScript(
    """
    (()=>{
      const clock=performance.now.bind(performance);
      let t=10000, peak=0, drift=0, watch=0;
      performance.now=()=>t;
      try {
        for(const mode of ['tease','dash','click']) {
          for(let i=-16;i<100;i++) {
            const n=Math.max(i,0);
            const dx=mode==='click' ? 160*Math.min(1,n/25) :
              mode==='dash' ? 5*Math.min(n,90-n) :
              24*Math.sin(.28*Math.min(52,n))+Math.max(0,n-52)*5;
            t+=1000/60;
            paint(540+dx,470,+(mode==='click' && i===34),i===-16,false,.641,0,false,0,0,'',0);
            const b=orbit.body;
            if(mode==='tease' && i>=32 && i<52) {
              watch=Math.max(watch,orbit.watch);
              drift+=Math.hypot(b.stepX,b.stepY);
            }
            if(mode==='tease' && i===98 && (orbit.watch>.05 || b.x<650))
              throw Error('Did not resume chase');
            if(mode==='dash' && orbit.watch>.01) throw Error('Single reversal triggered play');
            if(mode==='click' && i>=30) peak=Math.max(peak,Math.hypot(b.stepX,b.stepY));
          }
        }
        if(watch<.9 || drift>8 || peak>9) throw Error('Play or click jump '+[watch,drift,peak]);
        return JSON.stringify({watch,drift,peak});
      } finally { performance.now=clock; }
    })()
    """)
  print("Tease, release, reversal and click",play as? String ?? "missing")
  let turns = try await agent.web.evaluateJavaScript(
    """
    (()=>{
      if(motion.matches) return 'Reduced motion';
      const clock=performance.now.bind(performance), draw=CatRig.draw, scale=.641;
      let time=10000, pose, origin;
      performance.now=()=>time;
      CatRig.draw=(ctx,p,o)=>{pose=p;origin=o;return draw(ctx,p,o)};
      const report=[];
      try {
        for(const mode of ['fast','figure8','dragArc','dragTurn']){
          const held=mode.startsWith('drag');
          let prev, contacts=0, slip=0, steps=0, error=0, airborne=0;
          for(let i=-33;i<84;i++) {
            const n=Math.max(0,i),a=n*Math.PI/19,b=n*Math.PI/36;
            const [u,v]=mode==='fast' ? [70*Math.sin(a),70*(Math.cos(a)-1)] :
              mode==='figure8' ? [85*Math.sin(n/10),36*Math.sin(n/5)] :
              mode==='dragArc' ? [65*Math.sin(b),65*(1-Math.cos(b))] : [4*(40-Math.abs(n-40)),2*n];
            const x=540+u,y=470+v;
            time+=1000/60;
            paint(x,y,+(held&&i===-5),i===-33,false,scale,0,held&&i>=0,0,0,'',0);
            if(i<0) continue;
            const px=x+origin.x-240,py=y+origin.y-240;
            const sk=CatRig.solve(pose);
            const feet=legs.map(k=>{
              const f=CatRig.project(sk[k].foot);
              return {x:px+f.x*scale,y:py+f.y*scale,h:pose[k].y};
            });
            if(held && i>6) error=Math.max(error,Math.hypot(
              (feet[0].x+feet[1].x)/2-x,(feet[0].y+feet[1].y)/2-y));
            // The reaching forepaws move with the item, not with the floor.
            const support=held?feet.slice(2):feet;
            if(support.every(f=>f.h>=.9)) airborne++;
            if(prev) support.forEach((f,k)=>{
              const last=prev[k];
              if(f.h<.65 && last.h>=.65) steps++;
              if(f.h<.65 && last.h<.65) {
                slip+=Math.hypot(f.x-last.x,f.y-last.y);
                contacts++;
              }
            });
            prev=support;
          }
          if(contacts<20 || !(slip/contacts<1.3) || steps<10 || airborne>44 || !(error<.25))
            throw Error('Support or grip failed '+[mode,contacts,slip,steps,airborne,error]);
          report.push([mode,contacts,slip/contacts,steps,error]);
        }
        return JSON.stringify(report);
      } finally {performance.now=clock;CatRig.draw=draw;}
    })()
    """)
  print("Cornering and drag contact",turns as? String ?? "missing")
  let stops = try await agent.web.evaluateJavaScript(
    """
    (()=>{
      if(motion.matches) return 'Reduced motion';
      const clock=performance.now.bind(performance), draw=CatRig.draw, report=[];
      let t=10000, pose, origin;
      performance.now=()=>t;
      CatRig.draw=(ctx,p,o)=>{pose=p;origin=o;return draw(ctx,p,o)};
      try {
        for(const mode of ['right','left','slow','edge','click','grab','resume']) {
          const dir=mode==='left'?-1:1;
          let prev,seen=false,turned=false,steps=0,peak=-Infinity,spin=0;
          for(let i=-31;i<49;i++){
            const shift=Math.min(0,Math.max(-14,i))*(mode==='slow'?4:18)*dir;
            const x=(mode==='edge'?1430:700)+shift+(mode==='resume'&&i>=13?8:0);
            const grab=mode==='grab'&&i>=23;
            t+=1000/60;
            paint(x,470,+(mode==='click'&&i===7),i===-31,false,.641,0,grab,0,0,'',0,
              [x,1440-x,470,470],true,0,0,true);
            if(i<0) continue;
            const d=(origin.x-240)*dir;
            const head=CatPose.wrap(pose.root.yaw+pose.head.yaw);
            const a=orbit.coast;
            peak=Math.max(peak,d);
            if(a) seen=true;
            if(prev) {
              spin=Math.max(spin,Math.abs(CatPose.wrap(head-prev.head)));
              if(a && a.time<a.duration+.015 && d>=0) {
                for(const key of ['legFL','legFR'])
                  if(pose[key].y<1 && prev[key]>=1) steps++;
              }
            }
            if(a && a.pivot<.2 && dir*pose.head.yaw<-.25) turned=true;
            if(a && (grab || (mode==='click' && i>=7) || (mode==='resume' && i>=13)))
              throw Error('Coast ignored new input '+mode);
            prev={head,legFL:pose.legFL.y,legFR:pose.legFR.y};
          }
          if(mode==='left'||mode==='right'){
            if(!(peak>28 && peak<42 && steps>=1 && steps<=2 && turned && prev.head*dir<-.6))
              throw Error('Stop or glance failed '+[mode,peak,steps,prev.head]);
          }
          if(seen===(mode==='slow'||mode==='edge') || spin>.56)
            throw Error('Unexpected stop transition '+[mode,seen,spin]);
          report.push([mode,peak,steps]);
        }
        return JSON.stringify(report);
      } finally {performance.now=clock;CatRig.draw=draw;}
    })()
    """)
  print("Stopping and glancing back",stops as? String ?? "missing")
  let sleepCycle = try await agent.web.evaluateJavaScript(
    """
    (()=>{
      const clock=performance.now.bind(performance);
      let t=10000, tiles=0;
      performance.now=()=>t;
      try {
        for(let i=0;i<210;i++) {
          t+=i>110 ? 125 : 50;
          paint(710,410,0,i===0,false,.641,0,false,0,0,'',0);
          if(nap) tiles=nap.tiles.size;
        }
        if(!motion.matches && (tiles<28 || !nap)) throw Error('No complete sleep loop');
        if(!motion.matches && (!marks || marks.hidden || !marksAnchor))
          throw Error('Missing sleep marks');
        return tiles;
      } finally { performance.now=clock; }
    })()
    """)
  print("Sleep cycle tiles before wake",sleepCycle as? Int ?? 0)
  agent.panel.orderFrontRegardless()
  try await Task.sleep(for: .milliseconds(150))
  // WebKit suspends compositor time on the lock screen. Keep the real-time
  // check by default and allow an explicit animation-time replay in headless runs.
  let replay = ProcessInfo.processInfo.environment["CAT_REPLAY_MARKS"] == "1"
  let marksTest = try await agent.web.callAsyncJavaScript(
    """
    if(motion.matches) return 'Reduced motion';
    const letters=marks.querySelectorAll('svg');
    const animations=marks.getAnimations({subtree:true});
    if(animations.length!==3 || animations.some(a=>a.effect.getTiming().duration!==3000))
      throw Error('Missing independent animations');
    const samples=new Set();
    for(let i=0;i<10;i++){
      if(replay) {
        for(const a of animations) {a.pause();a.currentTime=300+25*i;}
      } else await new Promise(resolve=>setTimeout(resolve,25));
      samples.add(getComputedStyle(letters[0]).transform);
    }
    if(samples.size<4) throw Error('Sleep marks not moving between body frames '+samples.size);
    // Continue the simulated clock used in the previous evaluation.
    const clock=performance.now.bind(performance);
    let t=last;
    performance.now=()=>t;
    try {
      for(let i=0;i<24;i++) {
        t+=1000/60;
        paint(755,410,0,false,false,.641,0,false,0,0,'',0);
      }
    } finally {performance.now=clock;}
    if(nap || !marks.hidden) throw Error('Stale marks after wake '+[catFrame.state,catFrame.pose.fx.zzz,marks.hidden,!!nap]);
    return samples.size;
    """, arguments: ["replay": replay], in: nil, contentWorld: .page)
  agent.panel.orderOut(nil)
  print("Distinct sleep mark positions in 10 samples", marksTest ?? "missing", replay ? "replay" : "real time")
  let safe = try await agent.web.evaluateJavaScript(
    """
    (()=>{
      const pixels=(x,y,w,h)=>ctx.getImageData(480+x*2,480+y*2,w*2,h*2).data.some((v,i)=>i%4===3&&v>3);
      let n=0;
      for(const scale of [.5,.641,1,1.5]){
        for(let i=0;i<52;i++){
          const x=[1,14,32,52,76,105][i%6], y=[1,28,44,70][i%4];
          last=performance.now()-16.67;
          paint(x,y,i%9===0?1:0,i===0,false,scale,0,i>35,0,0,'',1,[x,1440-x,y,900-y],true,0,0,true);
          if(pixels(-8,-8,16,16)) throw Error('Hotspot blocked');
          if(pixels(-55,-10,110,20))throw Error('Button row blocked at '+scale+' frame '+i);
          if(!pixels(0,10,220,220))throw Error('Cat disappeared');
          n++;
        }
      }
      for(let i=0;i<30;i++){
        last=performance.now()-16.67;
        paint(700,500,0,i===0,false,.641,0,true,0,0,'',0,[700,740,500,400],true,0,0);
        if(pixels(-7,-7,14,14)) throw Error('Drag covers pointer');
      }
      // Move the silhouette off the line without erasing its pixels.
      const fill=ctx.fillRect;
      ctx.fillRect=function(...args){
        if(this.globalCompositeOperation==='destination-out') throw Error('Text mask still active');
        return fill.apply(this,args);
      };
      try {
        for(const top of [35,500]) for(const drag of [true,false]) for(let i=0;i<24;i++){
          last=performance.now()-16.67;
          paint(700+i*2,500,0,i===0,false,.695,0,drag,0,0,'',0,
            [700,740,top,400],true,0,0,true,0,0,-1,6,-1,null,8);
          if(pixels(-13,-7,26,14)) throw Error('Text covered by paw');
          if(!pixels(-120,-115,240,230)) throw Error('Cat lost during selection');
          if(top===35 ? orbit.textShift<=0 : orbit.textShift>=0) throw Error('Wrong side of line');
        }
      } finally {ctx.fillRect=fill;}
      // Ending text selection releases the offset over several frames.
      // Check that the whole cat stays visible while the paws move back.
      for(let i=0;i<20;i++){
        const shift=Math.abs(orbit.textShift);
        last=performance.now()-16.67;
        paint(700,500,0,false,false,.641,0,true,0,0,'',0,[700,740,500,400],true,0,0,true);
        if(Math.abs(orbit.textShift)>shift || !pixels(-120,-115,240,230))
          throw Error('Text clearance failed to retract');
      }
      if(Math.abs(orbit.textShift)>.2) throw Error('Stale text offset');
      // In dot mode the paws must remain fully drawn underneath the marker.
      for(let i=0;i<16;i++){
        last=performance.now()-16.67;
        paint(700,500,0,false,false,.641,0,true,0,0,'',0,[700,740,500,400],true,0,0,true);
        if(!pixels(-6,-6,12,12)) throw Error('Paws erased beneath dot');
      }
      return n;
    })()
    """)
  print("Clear corner frames and protected drag passed",safe as? Int ?? 0)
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

// Look up each table directly so a missing translation cannot pass via fallback.
func checkLocalizations() throws {
  func strings(_ language: String) throws -> [String: String] {
    let url = Bundle.main.resourceURL!.appendingPathComponent("\(language).lproj/Localizable.strings")
    return try PropertyListDecoder().decode([String: String].self, from: Data(contentsOf: url))
  }
  let english = try strings("en")
  let chinese = try strings("zh-Hans")
  precondition(english.keys == chinese.keys)
  for key in english.keys {
    precondition(english[key]?.isEmpty == false && chinese[key]?.isEmpty == false, key)
  }
  let selected = Bundle.main.preferredLocalizations.first ?? "en"
  let table = selected.hasPrefix("zh") ? chinese : english
  precondition(String(localized: "Pointer style") == table["Pointer style"])
  precondition(String(localized: "Pause") == table["Pause"])
  print("Verified", english.count, "localized strings in both tables. Active language", selected)
}

@MainActor func checkSettings() async throws {
  try checkLocalizations()
  let defaults = UserDefaults.standard
  precondition(
    agent.status.menu?.items.filter { !$0.isSeparatorItem }.map(\.title) == [
      String(localized: "Use black dot"), String(localized: "Pause"),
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
DispatchQueue.main.asyncAfter(deadline: .now() + 35) { exit(7) }
app.run()
