import AppKit
import SwiftUI
import WebKit

// Applies to this process's WindowServer connection only, without changing user defaults.
func enableBackgroundCursor() {
  typealias Connection = @convention(c) () -> Int32
  typealias SetProperty = @convention(c) (Int32, Int32, CFString, CFBoolean) -> Void
  guard let process = dlopen(nil, RTLD_LAZY) else { return }
  defer { dlclose(process) }
  guard let connection = dlsym(process, "CGSMainConnectionID") ?? dlsym(process, "_CGSDefaultConnection"),
    let property = dlsym(process, "CGSSetConnectionProperty")
  else { return }
  let id = unsafeBitCast(connection, to: Connection.self)()
  guard id != 0 else { return }
  unsafeBitCast(property, to: SetProperty.self)(id, id, "SetsCursorInBackground" as CFString, kCFBooleanTrue)
}

// The native marker stays independent of the WebKit canvas and animation clock.
final class OverlayPanel: NSPanel {
  override func constrainFrameRect(_ frameRect: NSRect, to screen: NSScreen?) -> NSRect { frameRect }
}

final class PointerMark: NSView {
  var diameter = 6 {
    didSet { if diameter != oldValue { needsDisplay = true } }
  }
  var offset = 0.0 {
    didSet { if offset != oldValue { needsDisplay = true } }
  }
  static let size = NSSize(width: 36, height: 36)
  var glyph = PointerGlyph() {
    didSet { if glyph != oldValue { needsDisplay = true } }
  }
  override func draw(_ dirtyRect: NSRect) {
    glyph.draw(in: bounds, diameter: diameter, offset: offset)
  }
}

// Some system surfaces insist on a visible hardware cursor even after a
// balanced hide request. Use the same artwork and hotspot in that cursor,
// leaving the overlay dot unordered. Never install an invisible cursor.
@MainActor
final class SystemDot {
  private var previous: NSCursor?
  private var marker: NSCursor?
  private var size = 0
  private var lastPoint: CGPoint?
  private var lastSet = 0.0
  private(set) var active = false
  private let center = NSPoint(x: 6, y: 6)
  private let canvas = NSSize(width: 12, height: 12)

  private func matches(_ cursor: NSCursor?) -> Bool {
    cursor?.hotSpot == center && cursor?.image.size == canvas
  }

  func apply(diameter: Int, at point: CGPoint, time: Double) {
    if size != diameter {
      let image = NSImage(size: canvas, flipped: false) { rect in
        PointerGlyph().draw(in: rect, diameter: diameter, offset: 0)
        return true
      }
      marker = NSCursor(image: image, hotSpot: center)
      size = diameter
      lastPoint = nil
    }
    if active && (point == lastPoint || time - lastSet < 1.0 / 60) { return }
    if !active { previous = NSCursor.currentSystem ?? .arrow }
    marker?.set()
    lastPoint = point
    lastSet = time
    active = true
  }

  func restore() {
    guard active else { return }
    // Leave a newly selected I-beam, link hand or resize cursor alone.
    if matches(NSCursor.currentSystem) { (previous ?? .arrow).set() }
    previous = nil
    active = false
    lastPoint = nil
  }
}

@MainActor
final class CatAgent: NSObject, NSApplicationDelegate, WKNavigationDelegate, NSMenuDelegate {
  let panel = OverlayPanel(
    contentRect: NSRect(x: 0, y: 0, width: 480, height: 480),
    styleMask: [.borderless, .nonactivatingPanel], backing: .buffered, defer: false)
  let dot = OverlayPanel(
    contentRect: NSRect(origin: .zero, size: PointerMark.size),
    styleMask: [.borderless, .nonactivatingPanel], backing: .buffered, defer: false)
  private var generation = 0
  private var paintStarted = 0.0
  private var sampledPointer: CGPoint = .zero
  private var nextFrame = 0.0
  private var chase = ChasePosition()
  let web = WKWebView(frame: NSRect(x: 0, y: 0, width: 480, height: 480))
  let status = NSStatusBar.system.statusItem(withLength: NSStatusItem.variableLength)
  let draggingLevel = NSWindow.Level(rawValue: Int(CGWindowLevelForKey(.draggingWindow)) + 1)
  let dockLevel = NSWindow.Level(rawValue: Int(CGWindowLevelForKey(.dockWindow)) + 1)
  private var onDesktop = false
  private var nearDock = false
  private var dockCache: (screen: CGRect, band: DockBand, expires: Double)?
  var follower = CatFollower()
  var wantsHiddenCursor: Bool { UserDefaults.standard.bool(forKey: CatPrefs.hideCursor) }
  // A successful hide request does not mean macOS kept the pointer hidden.
  // Query actual visibility while our own marker is on screen.
  private let cursorVisible: (@convention(c) () -> Int32)? = {
    guard let process = dlopen(nil, RTLD_LAZY) else { return nil }
    defer { dlclose(process) }
    guard let symbol = dlsym(process, "CGCursorIsVisible") else { return nil }
    return unsafeBitCast(symbol, to: (@convention(c) () -> Int32).self)
  }()
  private var nextCursorCheck = 0.0
  private let systemDot = SystemDot()
  private var feedback = CursorFeedback()
  private var dockOwnsCursor = false
  private var insideDock = false
  var systemArrowVisible: Bool? { cursorVisible.map { $0() != 0 } }
  var timer: Timer?
  private var wakeMonitor: Any?
  private(set) var quiet = false
  private(set) var paused = false
  private var dotMenu: NSMenuItem?
  private var pauseMenu: NSMenuItem?
  private let hideDelay = 1.0
  private var lastInput = 0.0
  private(set) var idleHidden = false

  // Reuse the existing event and sampling paths. Do not hide the pointer
  // during a held click or while the cat overlay is unavailable.
  func updateIdle(at time: Double, input: Bool, pressed: Int) {
    if input || pressed != 0 || !overlayRunning { lastInput = time }
    let hide = time - lastInput >= hideDelay && UserDefaults.standard.bool(forKey: CatPrefs.hideIdle)
    if idleHidden != hide {
      idleHidden = hide
      nextCursorCheck = 0
    }
  }
  var ready = false, hiding = false, busy = false, menuOpen = false
  var buttons = 0, hit = 0
  var now: Double { ProcessInfo.processInfo.systemUptime }

  var settingsWindow: NSWindow?
  var scrollTokens: [Any] = []
  var scrollX = 0.0, scrollY = 0.0
  var drag = DragGestureState()
  var volume = OutputVolume()
  var action = ""
  var settingsVisible: Bool {
    settingsWindow?.isKeyWindow == true
      && settingsWindow?.frame.contains(NSEvent.mouseLocation) == true
  }
  func makeMenu() {
    let icon = NSImage(size: NSSize(width: 20, height: 18), flipped: false) { _ in
      let cat = NSBezierPath(
        roundedRect: NSRect(x: 1, y: 1, width: 18, height: 13), xRadius: 6, yRadius: 6)
      NSColor.black.setFill()
      cat.fill()
      for x in [CGFloat(2), 18] {
        let ear = NSBezierPath()
        ear.move(to: NSPoint(x: x, y: 8))
        ear.line(to: NSPoint(x: x, y: 17))
        ear.line(to: NSPoint(x: 10, y: 11))
        ear.close()
        ear.fill()
      }
      NSGraphicsContext.current?.compositingOperation = .clear
      for x in [CGFloat(5), 12] {
        NSBezierPath(ovalIn: NSRect(x: x, y: 6, width: 3, height: 3.6)).fill()
      }
      return true
    }
    icon.isTemplate = true
    status.button?.image = icon
    status.button?.toolTip = "Cat Cursor"
    let menu = NSMenu()
    menu.delegate = self
    func item(
      _ name: String, _ symbol: String, _ selector: Selector, _ key: String = ""
    ) {
      let i = menu.addItem(withTitle: name, action: selector, keyEquivalent: key)
      i.image = NSImage(systemSymbolName: symbol, accessibilityDescription: nil)
      i.target = self
    }
    item(String(localized: "Use black dot"), "circle.fill", #selector(toggleDot))
    dotMenu = menu.items.last
    item(String(localized: "Pause"), "pause", #selector(togglePause))
    pauseMenu = menu.items.last
    menu.addItem(.separator())
    item(String(localized: "Settings…"), "gearshape", #selector(showSettings), ",")
    menu.addItem(.separator())
    item(String(localized: "Quit"), "power", #selector(quit), "q")
    status.menu = menu
  }
  @objc func toggleDot() {
    UserDefaults.standard.set(!wantsHiddenCursor, forKey: CatPrefs.hideCursor)
    nextCursorCheck = 0
    if !wantsHiddenCursor { restoreCursor() }
  }
  @objc func togglePause() {
    paused.toggle()
    if paused {
      stop()
      timer?.invalidate()
    } else if ready && !asleep { setCadence(sleeping: false) }
  }
  @objc func showSettings() {
    if settingsWindow == nil {
      let win = NSWindow(contentViewController: NSHostingController(rootView: CatSettings()))
      win.styleMask = [.titled, .closable]
      win.title = String(localized: "Cat Cursor Settings")
      win.isReleasedWhenClosed = false
      win.center()
      settingsWindow = win
      NotificationCenter.default.addObserver(
        self, selector: #selector(settingsClosed), name: NSWindow.willCloseNotification, object: win
      )
    }
    stop()
    NSApp.activate(ignoringOtherApps: true)
    settingsWindow?.makeKeyAndOrderFront(nil)
  }
  @objc func settingsClosed() { stop() }
  @objc func launched() {
    checkSurface(force: true)
    if active && !drag.dragging { action = "loading" }
  }
  func receiveScroll(_ event: NSEvent) {
    guard active && !drag.dragging && !event.modifierFlags.contains(.control) else { return }
    let k = event.hasPreciseScrollingDeltas ? 1.0 : 16.0
    scrollX += event.scrollingDeltaX * k
    scrollY += event.scrollingDeltaY * k
    wakeForInput()
  }
  func applicationDidFinishLaunching(_ notification: Notification) {
    UserDefaults.standard.register(defaults: [
      CatPrefs.size: 100.0, CatPrefs.gap: 0.0, CatPrefs.coat: false,
      CatPrefs.speed: CatFollower.instant, CatPrefs.hideCursor: true,
      CatPrefs.diameter: 6, CatPrefs.feedback: true, CatPrefs.clearance: true, CatPrefs.hideIdle: true,
    ])
    enableBackgroundCursor()
    makeMenu()
    if CommandLine.arguments.contains("--settings") { showSettings() }
    if let token = NSEvent.addGlobalMonitorForEvents(
      matching: .scrollWheel, handler: { [weak self] e in self?.receiveScroll(e) })
    {
      scrollTokens.append(token)
    }
    if let token = NSEvent.addLocalMonitorForEvents(
      matching: .scrollWheel,
      handler: { [weak self] e in
        self?.receiveScroll(e)
        return e
      })
    {
      scrollTokens.append(token)
    }
    NSWorkspace.shared.notificationCenter.addObserver(
      self, selector: #selector(launched), name: NSWorkspace.didLaunchApplicationNotification,
      object: nil)
    panel.isOpaque = false
    panel.backgroundColor = .clear
    panel.hasShadow = false
    panel.ignoresMouseEvents = true
    panel.hidesOnDeactivate = false
    panel.level = .floating
    panel.collectionBehavior = [
      .canJoinAllSpaces, .fullScreenAuxiliary, .ignoresCycle, .stationary,
    ]
    panel.animationBehavior = .none
    dot.backgroundColor = .clear
    dot.isOpaque = false
    dot.hasShadow = false
    dot.ignoresMouseEvents = true
    dot.hidesOnDeactivate = false
    dot.collectionBehavior = panel.collectionBehavior
    dot.level = .init(rawValue: draggingLevel.rawValue + 1)
    dot.animationBehavior = .none
    dot.contentView = PointerMark(frame: NSRect(origin: .zero, size: PointerMark.size))
    web.setValue(false, forKey: "drawsBackground")
    web.underPageBackgroundColor = .clear
    panel.contentView = web
    NSWorkspace.shared.notificationCenter.addObserver(
      self, selector: #selector(switched), name: NSWorkspace.didActivateApplicationNotification,
      object: nil)
    NSWorkspace.shared.notificationCenter.addObserver(
      self, selector: #selector(surfaceChanged), name: NSWorkspace.activeSpaceDidChangeNotification, object: nil)
    NotificationCenter.default.addObserver(self, selector: #selector(surfaceChanged),
      name: NSWindow.didChangeOcclusionStateNotification, object: panel)
    NotificationCenter.default.addObserver(
      self, selector: #selector(surfaceChanged),
      name: NSApplication.didChangeScreenParametersNotification, object: nil)
    web.navigationDelegate = self
    guard let url = Bundle.main.url(forResource: "overlay", withExtension: "html") else {
      NSLog("Missing animation resources")
      return
    }
    web.loadFileURL(url, allowingReadAccessTo: url.deletingLastPathComponent())
    NSWorkspace.shared.notificationCenter.addObserver(
      self, selector: #selector(sleeping), name: NSWorkspace.willSleepNotification, object: nil)
    NSWorkspace.shared.notificationCenter.addObserver(
      self, selector: #selector(sleeping), name: NSWorkspace.sessionDidResignActiveNotification,
      object: nil)
    NSWorkspace.shared.notificationCenter.addObserver(
      self, selector: #selector(waking), name: NSWorkspace.didWakeNotification, object: nil)
    NSWorkspace.shared.notificationCenter.addObserver(
      self, selector: #selector(waking), name: NSWorkspace.sessionDidBecomeActiveNotification,
      object: nil)
  }
  var asleep = false
  private var gate = SurfaceGate()
  // The native dot owns the click location throughout. Start the animation
  // clock only after its first live frame, not when the system UI closes.
  private var entrancePending = false
  private var entranceStart: Double?
  private let dotLead = 0.135
  private var overlayRunning: Bool { panel.isVisible || entranceStart != nil }

  private func entrance(at time: Double, interrupt: Bool) -> Double {
    guard entrancePending || entranceStart != nil else { return -1 }
    if interrupt || !wantsHiddenCursor || NSWorkspace.shared.accessibilityDisplayShouldReduceMotion {
      entrancePending = false
      entranceStart = nil
      panel.alphaValue = 1
      return -1
    }
    let age = max(0, time - (entranceStart ?? time) - dotLead)
    let u = min(1, age / 0.26)
    let alpha = u*u*(3-2*u)
    if panel.alphaValue != alpha { panel.alphaValue = alpha }
    // Keep sending the approach clock through the last walk step.
    if age >= hideDelay - dotLead { entranceStart = nil; return -1 }
    return age
  }
  private var nextSurfaceCheck = 0.0
  private var checkingSurface = false
  private var surfaceVersion = 0
  var yieldingSurface: Bool { gate.suspended }

  func observeSurface(_ covered: Bool?, at time: Double, pressed: Int) {
    let previous = gate.suspended
    gate.observe(covered, at: time, pressed: pressed)
    guard previous != gate.suspended else { return }
    nextSurfaceCheck = time + 0.12
    if gate.suspended {
      stop()
      buttons = 0
      action = ""
    } else {
      entrancePending = active && wantsHiddenCursor
    }
    if ready && !paused && !asleep { setCadence(sleeping: gate.suspended) }
  }

  @objc private func surfaceChanged() {
    dockCache = nil
    checkSurface(force: true)
  }

  // Coalesce activation, occlusion and unexpected system cursor reveals.
  // Scan off the animation thread; never query the window list per frame.
  private func checkSurface(force: Bool = false) {
    guard ready && !paused && !asleep && timer?.isValid == true else { return }
    let time = now
    if force { nextSurfaceCheck = 0 }
    guard !checkingSurface && time >= nextSurfaceCheck else { return }
    let prompt = SystemSurface.promptIDs.contains(
      NSWorkspace.shared.frontmostApplication?.bundleIdentifier ?? "")
    if prompt {
      observeSurface(true, at: time, pressed: 0)
      nextSurfaceCheck = time + 0.22
      return
    }
    nextSurfaceCheck = time + (gate.suspended ? 0.12 : (quiet ? 1.5 : 0.65))
    checkingSurface = true
    let version = surfaceVersion
    DispatchQueue.global(qos: .utility).async { [weak self] in
      let surface = SystemSurface.current()
      DispatchQueue.main.async { [weak self] in
        guard let self else { return }
        self.checkingSurface = false
        guard self.surfaceVersion == version, self.ready, !self.asleep, !self.paused,
          self.timer?.isValid == true else { return }
        if let surface { self.onDesktop = surface == .desktop }
        self.observeSurface(surface.map { $0 == .covered }, at: self.now, pressed: NSEvent.pressedMouseButtons)
      }
    }
  }

  @objc func switched() {
    surfaceVersion &+= 1
    checkSurface(force: true)
    guard active && overlayRunning else { return }
    let pointer = NSEvent.mouseLocation
    updateIdle(at: now, input: pointer != sampledPointer, pressed: NSEvent.pressedMouseButtons)
    sampledPointer = pointer
    nextCursorCheck = 0
    syncCursor()
  }
  @objc func sleeping() {
    surfaceVersion &+= 1
    asleep = true
    stop()
    timer?.invalidate()
  }
  @objc func waking() {
    asleep = false
    stop()
    if ready && !paused { setCadence(sleeping: false) }
  }
  func webView(_ webView: WKWebView, didFinish navigation: WKNavigation!) {
    ready = true
    stop()
    if !paused { setCadence(sleeping: false) }
  }

  // Slow the whole loop only after the cat has actually fallen asleep. Register
  // the wake monitor only while quiet, with the timer as a fallback.
  func setCadence(sleeping slow: Bool) {
    if quiet == slow && timer?.isValid == true { return }
    timer?.invalidate()
    if let token = wakeMonitor {
      NSEvent.removeMonitor(token)
      wakeMonitor = nil
    }
    quiet = slow
    if slow && !gate.suspended {
      wakeMonitor = NSEvent.addGlobalMonitorForEvents(
        matching: [.mouseMoved, .leftMouseDown, .rightMouseDown, .otherMouseDown,
          .leftMouseDragged, .rightMouseDragged, .otherMouseDragged]
      ) { [weak self] _ in
        // Remove the monitor only after the current event handler has returned.
        DispatchQueue.main.async { [weak self] in self?.wakeForInput() }
      }
    }
    let t = Timer(timeInterval: slow ? 1.0 / 8 : 1.0 / 120, target: self,
      selector: #selector(tick), userInfo: nil, repeats: true)
    t.tolerance = slow ? 0.008 : 0.0005
    RunLoop.main.add(t, forMode: .common)
    timer = t
  }
  func wakeForInput() {
    guard quiet, active else { return }
    checkSurface(force: true)
    guard active else { return }
    setCadence(sleeping: false)
    updateIdle(at: now, input: true, pressed: 0)
    nextFrame = 0
    nextCursorCheck = 0
    tick()
  }
  func webViewWebContentProcessDidTerminate(_ webView: WKWebView) {
    ready = false
    stop()
    webView.reload()
  }
  func menuWillOpen(_ menu: NSMenu) {
    dotMenu?.state = wantsHiddenCursor ? .on : .off
    pauseMenu?.title = paused ? String(localized: "Resume") : String(localized: "Pause")
    pauseMenu?.image = NSImage(systemSymbolName: paused ? "play" : "pause", accessibilityDescription: nil)
    menuOpen = true
    stop()
  }
  func menuDidClose(_ menu: NSMenu) { menuOpen = false }
  @objc func quit() {
    stop()
    NSApp.terminate(nil)
  }
  func applicationWillTerminate(_ n: Notification) { stop() }
  func stop() {
    if quiet { setCadence(sleeping: false) }
    idleHidden = false
    lastInput = now
    generation &+= 1
    busy = false
    nextFrame = 0
    drag = DragGestureState()
    hit = 0
    scrollX = 0
    scrollY = 0
    restoreCursor()
    if panel.isVisible { panel.orderOut(nil) }
    entranceStart = nil
    entrancePending = false
    panel.alphaValue = 1
    panel.level = .floating
    nearDock = false
    insideDock = false
    dockOwnsCursor = false
    feedback = CursorFeedback()
    follower = CatFollower()
    chase = ChasePosition()
  }
  func restoreCursor() {
    systemDot.restore()
    if dot.isVisible { dot.orderOut(nil) }
    nextCursorCheck = 0
    guard hiding else { return }
    if CGDisplayShowCursor(CGMainDisplayID()) == .success { hiding = false }
  }
  func syncCursor() {
    guard !gate.suspended, (idleHidden || wantsHiddenCursor) && overlayRunning else {
      restoreCursor()
      return
    }
    if dockOwnsCursor {
      if hiding || dot.isVisible || systemDot.active { restoreCursor() }
      return
    }
    if systemDot.active {
      if !wantsHiddenCursor { systemDot.restore() }
      else {
        let time = now
        if time < nextCursorCheck {
          systemDot.apply(diameter: markerDiameter, at: sampledPointer, time: time)
          return
        }
        // Check for recovery without briefly ordering a second cursor.
        refreshHide()
        if systemDot.active || !hiding { return }
      }
    }
    if !hiding && now < nextCursorCheck { return }
    if idleHidden {
      if dot.isVisible { dot.orderOut(nil) }
    } else {
      placeDot()
      guard dot.isVisible else { return }
    }
    refreshHide()
  }
  private var markerDiameter: Int { (dot.contentView as? PointerMark)?.diameter ?? 6 }
  private func placeDot() {
    let origin = NSPoint(x: sampledPointer.x.rounded() - PointerMark.size.width / 2,
                         y: sampledPointer.y.rounded() - PointerMark.size.height / 2)
    if dot.frame.origin != origin {
      dot.setFrameOrigin(origin)
      dot.displayIfNeeded()
    }
    if !dot.isVisible { dot.orderFrontRegardless() }
  }
  private func refreshHide() {
    let time = now
    guard time >= nextCursorCheck else { return }
    nextCursorCheck = time + (quiet ? 0.18 : (nearDock ? 0.016 : 0.035))
    let display = CGMainDisplayID()
    if hiding {
      guard systemArrowVisible == true else { return }
      checkSurface(force: true)
      guard !gate.suspended && hiding else { return }
      // The foreground app or a system transition brought the arrow back.
      // Balance the outstanding request before replacing it. Never accumulate hides.
      guard CGDisplayShowCursor(display) == .success else { return }
      hiding = false
    }
    enableBackgroundCursor()
    hiding = CGDisplayHideCursor(display) == .success
    if !hiding || systemArrowVisible == true {
      if hiding { hiding = CGDisplayShowCursor(display) != .success }
      if dot.isVisible { dot.orderOut(nil) }
      if insideDock {
        dockOwnsCursor = true
        systemDot.restore()
      } else if wantsHiddenCursor && !hiding {
        systemDot.apply(diameter: markerDiameter, at: sampledPointer, time: time)
      }
      nextCursorCheck = time + (quiet ? 0.25 : 0.12)
    } else {
      systemDot.restore()
    }
  }
  var active: Bool {
    ready && !paused && !settingsVisible && !menuOpen && !asleep && !gate.suspended
  }
  @objc func tick() {
    let time = now
    if time >= nextSurfaceCheck { checkSurface() }
    guard active else {
      if hiding || overlayRunning { stop() }
      return
    }
    let pointer = NSEvent.mouseLocation
    let pressed = NSEvent.pressedMouseButtons
    let input = pointer != sampledPointer || buttons != pressed || scrollX != 0 || scrollY != 0
    updateIdle(at: time, input: input, pressed: pressed)
    if input || action != "" {
      if quiet { setCadence(sleeping: false); nextCursorCheck = 0 }
    }
    // Sample the native dot up to 120 Hz. Keep expensive canvas drawing at 60 Hz.
    if time < nextFrame - 0.002, overlayRunning,
      buttons == pressed {
      sampledPointer = pointer
      if hiding || idleHidden || wantsHiddenCursor { syncCursor() }
      return
    }
    nextFrame = time + 1.0 / 60
    updateOverlay(at: pointer, buttons: pressed, time: time)
  }

  func updateOverlay(at pointer: CGPoint, buttons b: Int, time: Double) {
    sampledPointer = pointer
    let held = drag.sample(pointer, down: b & 1 != 0, at: time)
    let prefs = UserDefaults.standard
    let target = follower.advance(
      to: pointer, at: time, speed: prefs.double(forKey: CatPrefs.speed), dragging: held)
    let p = chase.sample(target, at: time, lock: held || b != 0)
    // Keep a stationary drawing surface during precision moves. Moving the
    // last rendered frame with every mouse sample made even sleeping paws skid.
    let scale = min(1.5, max(0.5, prefs.double(forKey: CatPrefs.size) / 100))
    let gap = min(60, max(0, prefs.double(forKey: CatPrefs.gap)))
    let inset = max(0, min(40, 216 - 162 * scale - gap))
    let precision = overlayRunning &&
      prefs.double(forKey: CatPrefs.speed) == CatFollower.instant
    let previous = panel.frame.origin
    func axis(_ desired: CGFloat, _ old: CGFloat) -> CGFloat {
      let delta = desired - old
      guard precision && inset > 0 else { return desired.rounded() }
      // Gradually take up the slack instead of recentering in one big jump.
      return (old + delta - max(-inset, min(inset, delta))).rounded()
    }
    let origin = NSPoint(x: axis(p.x - 240, previous.x), y: axis(p.y - 240, previous.y))
    if previous != origin { panel.setFrameOrigin(origin) }
    let diameter = min(8, max(4, prefs.integer(forKey: CatPrefs.diameter)))
    if let mark = dot.contentView as? PointerMark {
      if mark.diameter != diameter { mark.diameter = diameter }
    }
    let screens = NSScreen.screens
    let pointerScreen = screens.first { $0.frame.contains(pointer) }
    var dock = "null"
    let wasNearDock = nearDock
    nearDock = false
    if let screen = pointerScreen {
      let frame = screen.frame
      if dockCache?.screen != frame || time >= (dockCache?.expires ?? 0) {
        dockCache = (frame, DockBand(screen: frame, work: screen.visibleFrame), time + 1)
      }
      if let band = dockCache?.band {
        let reach = 82 * scale + gap + (wasNearDock ? 18 : 0)
        nearDock = band.near(pointer, in: frame, reach: reach)
        if nearDock && frame.contains(p) {
          dock = "[\(band.left),\(band.right),\(band.bottom)]"
        }
      }
    }
    // Keep regular windows below alerts. Only the Dock approach and the
    // exposed desktop need a level above Dock and below the menu bar.
    let level = held ? draggingLevel : (nearDock || onDesktop ? dockLevel : .floating)
    if panel.level != level { panel.level = level }
    if nearDock != wasNearDock {
      nextCursorCheck = 0
      if nearDock { checkSurface(force: true) }
    }
    let previouslyInside = insideDock
    insideDock = nearDock && (dockCache.map { $0.band.near(pointer, in: $0.screen, reach: 0) } ?? false)
    if previouslyInside != insideDock { nextCursorCheck = 0 }
    if !insideDock { dockOwnsCursor = false }
    if insideDock && !dockOwnsCursor && (systemDot.active || (hiding && systemArrowVisible == true)) {
      // The Dock can force a system pointer for the entire reserved strip.
      // Yield once, not once per frame. Reclaim on crossing its inner edge.
      dockOwnsCursor = true
    }
    if !idleHidden && wantsHiddenCursor && prefs.bool(forKey: CatPrefs.feedback) &&
      !systemDot.active && !dockOwnsCursor && !gate.suspended {
      feedback.sample(at: pointer, time: time, pressed: b != 0, flags: NSEvent.modifierFlags) {
        NSCursor.currentSystem
      }
      feedback.animate(at: time, pressed: b != 0,
        reduced: NSWorkspace.shared.accessibilityDisplayShouldReduceMotion)
    } else {
      feedback = CursorFeedback()
    }
    if let mark = dot.contentView as? PointerMark {
      mark.offset = feedback.offset
      mark.glyph = feedback.glyph
    }
    if overlayRunning { syncCursor() }
    let pressed = b & ~buttons & 7
    if pressed != 0 {
      hit =
        pressed & 4 != 0
        ? 3 : (pressed & 2 != 0 || NSEvent.modifierFlags.contains(.control) ? 2 : 1)
    }
    if volume.changed(at: now) && !held { action = "meow" }
    buttons = b
    if busy {
      // Retain the last good frame over short stalls. Recover a wedged renderer.
      if now - paintStarted > 1.5 {
        ready = false
        stop()
        web.reload()
      }
      return
    }
    let reset = !overlayRunning
    busy = true
    paintStarted = now
    let ticket = generation
    let orange = prefs.bool(forKey: CatPrefs.coat)
    var edge = 0
    var margins = [Double](repeating: 1000, count: 4)
    if let screen = screens.first(where: { $0.frame.contains(p) }) {
      let r = screen.frame
      margins = [p.x - r.minX, r.maxX - p.x, r.maxY - p.y, p.y - r.minY]
      if p.x - screen.frame.minX < 100 * scale { edge = -1 }
      if screen.frame.maxX - p.x < 100 * scale { edge = 1 }
    }
    let clear = prefs.bool(forKey: CatPrefs.clearance)
    // The real hotspot never moves. Once the native pointer is hidden, the
    // canvas can briefly draw a ball starting at its last screen location.
    let idleAge = idleHidden && hiding ? max(0, time - lastInput - hideDelay) : -1
    let entry = entrance(at: time, interrupt: b != 0 || hit != 0 || held ||
      scrollX != 0 || scrollY != 0 || !action.isEmpty)
    let script =
      "paint(\(p.x+100000),\(100000-p.y),\(hit),\(reset),\(orange),\(scale),\(gap),\(held),\(scrollX),\(scrollY),'\(action)',\(edge),\(margins),\(clear),\(pointer.x - origin.x - 240),\(origin.y + 240 - pointer.y),\(dot.isVisible || systemDot.active || (idleHidden && hiding)),\(p.x - origin.x - 240),\(origin.y + 240 - p.y),\(idleAge),\(diameter),\(entry),\(dock),\(feedback.hint.rawValue))"
    hit = 0
    scrollX = 0
    scrollY = 0
    action = ""
    web.evaluateJavaScript(script) { [self] result, error in
      guard ticket == generation else { return }
      busy = false
      guard error == nil, result is String else {
        stop()
        ready = false
        status.button?.toolTip = String(localized: "Animation stopped. Reopen Cat Cursor.")
        NSLog("%@", String(describing: error))
        return
      }
      guard active else {
        stop()
        return
      }
      if timer?.isValid == true {
        let sleep = (result as? String) == "sleep" && now - lastInput > 1.0 && buttons == 0
        if quiet != sleep { setCadence(sleeping: sleep) }
      }
      if reset && entrancePending {
        // Leave the cat window unordered during the lead. A newly ordered
        // transparent NSPanel can briefly appear at full opacity on macOS.
        entrancePending = false
        entranceStart = now
        lastInput = now
        syncCursor()
        if !dot.isVisible || !hiding {
          entranceStart = nil
          panel.alphaValue = 1
          panel.orderFrontRegardless()
        }
      } else if !panel.isVisible && (entry != 0 || entranceStart == nil) {
        panel.orderFrontRegardless()
        syncCursor()
      }
    }
  }
}
