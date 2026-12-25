import AppKit
import SwiftUI
import WebKit

@MainActor
final class CatAgent: NSObject, NSApplicationDelegate, WKNavigationDelegate, NSMenuDelegate {
  let panel = NSPanel(
    contentRect: NSRect(x: 0, y: 0, width: 480, height: 480),
    styleMask: [.borderless, .nonactivatingPanel], backing: .buffered, defer: false)
  let web = WKWebView(frame: NSRect(x: 0, y: 0, width: 480, height: 480))
  let status = NSStatusBar.system.statusItem(withLength: NSStatusItem.variableLength)
  let draggingLevel = NSWindow.Level(rawValue: Int(CGWindowLevelForKey(.draggingWindow)) + 1)
  var follower = CatFollower()
  var wantsHiddenCursor: Bool { UserDefaults.standard.bool(forKey: CatPrefs.hideCursor) }
  var requestedHide = false
  var timer: Timer?
  var ready = false, hiding = false, busy = false, menuOpen = false
  var lastPaint = 0.0, buttons = 0, hit = 0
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
    item(String(localized: "Settings…"), "gearshape", #selector(showSettings), ",")
    menu.addItem(.separator())
    item(String(localized: "Quit"), "power", #selector(quit), "q")
    status.menu = menu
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
  @objc func launched() { if active && !drag.dragging { action = "loading" } }
  func receiveScroll(_ event: NSEvent) {
    guard active && !drag.dragging && !event.modifierFlags.contains(.control) else { return }
    let k = event.hasPreciseScrollingDeltas ? 1.0 : 16.0
    scrollX += event.scrollingDeltaX * k
    scrollY += event.scrollingDeltaY * k
  }
  func applicationDidFinishLaunching(_ notification: Notification) {
    UserDefaults.standard.register(defaults: [
      CatPrefs.size: 100.0, CatPrefs.gap: 0.0, CatPrefs.coat: false,
      CatPrefs.speed: CatFollower.instant, CatPrefs.hideCursor: true,
    ])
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
    panel.level = .statusBar
    panel.collectionBehavior = [
      .canJoinAllSpaces, .fullScreenAuxiliary, .ignoresCycle, .stationary,
    ]
    panel.animationBehavior = .none
    web.setValue(false, forKey: "drawsBackground")
    web.underPageBackgroundColor = .clear
    panel.contentView = web
    NSWorkspace.shared.notificationCenter.addObserver(
      self, selector: #selector(switched), name: NSWorkspace.didActivateApplicationNotification,
      object: nil)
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
  @objc func switched() {
    guard active && panel.isVisible else { return }
    restoreCursor()
    syncCursor()
  }
  @objc func sleeping() {
    asleep = true
    stop()
  }
  @objc func waking() {
    asleep = false
    stop()
  }
  func webView(_ webView: WKWebView, didFinish navigation: WKNavigation!) {
    ready = true
    stop()
    timer?.invalidate()
    let t = Timer(
      timeInterval: 1 / 60.0, target: self, selector: #selector(tick), userInfo: nil, repeats: true)
    RunLoop.main.add(t, forMode: .common)
    timer = t
  }
  func webViewWebContentProcessDidTerminate(_ webView: WKWebView) {
    ready = false
    stop()
    webView.reload()
  }
  func menuWillOpen(_ menu: NSMenu) {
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
    drag = DragGestureState()
    hit = 0
    scrollX = 0
    scrollY = 0
    restoreCursor()
    if panel.isVisible { panel.orderOut(nil) }
    panel.level = .statusBar
    follower = CatFollower()
  }
  func restoreCursor() {
    requestedHide = false
    guard hiding else { return }
    if CGDisplayShowCursor(CGMainDisplayID()) == .success { hiding = false }
  }
  func syncCursor() {
    guard wantsHiddenCursor && panel.isVisible else {
      restoreCursor()
      return
    }
    guard !requestedHide && !hiding else { return }
    requestedHide = true
    hiding = CGDisplayHideCursor(CGMainDisplayID()) == .success
    if !hiding { NSLog("The system declined to hide the cursor.") }
  }
  var active: Bool {
    ready && !settingsVisible && !menuOpen && !asleep
  }
  @objc func tick() {
    guard active else {
      if hiding || panel.isVisible { stop() }
      return
    }
    updateOverlay(at: NSEvent.mouseLocation, buttons: NSEvent.pressedMouseButtons, time: now)
  }

  func updateOverlay(at pointer: CGPoint, buttons b: Int, time: Double) {
    let wasDragging = drag.dragging
    let held = drag.sample(pointer, down: b & 1 != 0, at: time)
    if held != wasDragging { panel.level = held ? draggingLevel : .statusBar }
    let prefs = UserDefaults.standard
    let p = follower.advance(
      to: pointer, at: time, speed: prefs.double(forKey: CatPrefs.speed), dragging: held)
    panel.setFrameOrigin(NSPoint(x: p.x - 240, y: p.y - 240))
    if panel.isVisible { syncCursor() }
    let pressed = b & ~buttons & 7
    if pressed != 0 {
      hit =
        pressed & 4 != 0
        ? 3 : (pressed & 2 != 0 || NSEvent.modifierFlags.contains(.control) ? 2 : 1)
    }
    if volume.changed(at: now) && !held { action = "meow" }
    buttons = b
    if busy {
      if now - lastPaint > 0.35 && panel.isVisible { stop() }
      return
    }
    let reset = !panel.isVisible
    busy = true
    let scale = min(1.5, max(0.5, prefs.double(forKey: CatPrefs.size) / 100))
    let gap = min(60, max(0, prefs.double(forKey: CatPrefs.gap)))
    let orange = prefs.bool(forKey: CatPrefs.coat)
    var edge = 0
    if let screen = NSScreen.screens.first(where: { $0.frame.contains(p) }) {
      if p.x - screen.frame.minX < 100 * scale { edge = -1 }
      if screen.frame.maxX - p.x < 100 * scale { edge = 1 }
    }
    let script =
      "paint(\(p.x+100000),\(100000-p.y),\(hit),\(reset),\(orange),\(scale),\(gap),\(held),\(scrollX),\(scrollY),'\(action)',\(edge))"
    hit = 0
    scrollX = 0
    scrollY = 0
    action = ""
    web.evaluateJavaScript(script) { [self] result, error in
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
      lastPaint = now
      if reset {
        panel.orderFrontRegardless()
        syncCursor()
      }
    }
  }
}
