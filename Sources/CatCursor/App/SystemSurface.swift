import AppKit

// Never read window titles, capture pixels, or ask for accessibility access.
enum SystemSurface {
  static let promptIDs: Set<String> = [
    "com.apple.tcc.AuthorizationPromptService", "com.apple.SecurityAgent",
    "com.apple.CoreAuthUI", "com.apple.LocalAuthentication.UIAgent",
    "com.apple.UserNotificationCenter", "com.apple.universalaccessAuthWarn",
    "com.apple.coreservices.uiagent", "com.apple.AskPermissionUI"
  ]
  static let promptOwners: Set<String> = [
    "AuthorizationPromptService", "SecurityAgent", "CoreAuthUI", "CoreServicesUIAgent",
    "LocalAuthenticationRemoteService", "UserNotificationCenter", "universalAccessAuthWarn",
    "AskPermissionUI", "AuthenticationServicesAgent", "SecurityAgentHelper",
    "AuthKitUIMacService", "LaunchPolicyAlertAgent", "EscrowSecurityAlert"
  ]

  enum Kind { case normal, desktop, covered }
  struct Layer {
    let owner: String
    let level: Int
    let frame: CGRect
  }

  // Showing the wallpaper can also move application windows off-screen.
  // The Spaces strip belongs to the overview. Match it to its own display,
  // including displays whose Quartz origin is negative.
  static func classify(_ windows: [Layer], screens: [CGRect]) -> Kind {
    var desktop = false
    for w in windows {
      let frame = w.frame
      if promptOwners.contains(w.owner), frame.width >= 96, frame.height >= 44 { return .covered }
      if w.level == Int(CGWindowLevelForKey(.modalPanelWindow)),
        (140...1100).contains(frame.width), (64...850).contains(frame.height) { return .covered }
      let manager = w.owner == "WindowManager"
      guard (manager && (w.level == 19 || w.level == 18)) || (w.owner == "Dock" && w.level == 18) else { continue }
      for screen in screens {
        let overlap = screen.intersection(frame)
        guard overlap.width >= screen.width * 0.85, overlap.height >= screen.height * 0.8 else { continue }
        if !manager { return .covered }
        let strip = windows.contains { item in
          guard item.owner == w.owner, item.level == 14 else { return false }
          let bar = item.frame.intersection(screen)
          return bar.width >= screen.width * 0.8 && bar.height >= 32 &&
            bar.height < screen.height * 0.5 && bar.minY <= screen.minY + 48
        }
        if strip { return .covered }
        desktop = true
      }
    }
    return desktop ? .desktop : .normal
  }

  static func current() -> Kind? {
    guard let list = CGWindowListCopyWindowInfo([.optionOnScreenOnly, .excludeDesktopElements],
      kCGNullWindowID) as? [[String: Any]] else { return nil }
    var screens = [CGRect]()
    var windows = [Layer]()
    for w in list {
      guard let level = w[kCGWindowLayer as String] as? Int,
        var owner = w[kCGWindowOwnerName as String] as? String else { continue }
      // The Dock's display name is localized (for example, 程序坞).
      if level == 18, owner != "Dock", let pid = w[kCGWindowOwnerPID as String] as? pid_t,
        NSRunningApplication(processIdentifier: pid)?.bundleIdentifier == "com.apple.dock" {
        owner = "Dock"
      }
      guard level == Int(CGWindowLevelForKey(.modalPanelWindow)) || owner == "WindowManager"
          || (owner == "Dock" && level == 18) || promptOwners.contains(owner),
        let bounds = w[kCGWindowBounds as String] as? NSDictionary,
        let frame = CGRect(dictionaryRepresentation: bounds) else { continue }
      windows.append(Layer(owner: owner, level: level, frame: frame))
      if screens.isEmpty && (level == 19 || level == 18) {
        var displays = [CGDirectDisplayID](repeating: 0, count: 16)
        var count: UInt32 = 0
        if CGGetActiveDisplayList(UInt32(displays.count), &displays, &count) == .success {
          screens = displays.prefix(Int(count)).map { CGDisplayBounds($0) }
        }
      }
    }
    return classify(windows, screens: screens)
  }
}

// Use the work area of the display under the pointer. The top inset belongs
// to the menu bar. A hidden Dock may reserve only a few points or none.
struct DockBand {
  let left, right, bottom: CGFloat
  init(screen: CGRect, work: CGRect) {
    left = max(0, work.minX - screen.minX)
    right = max(0, screen.maxX - work.maxX)
    bottom = max(0, work.minY - screen.minY)
  }

  func near(_ point: CGPoint, in screen: CGRect, reach: CGFloat) -> Bool {
    let hidden = max(left, right, bottom) < 6
    return (left > 0 || hidden) && point.x - screen.minX < left + reach
      || (right > 0 || hidden) && screen.maxX - point.x < right + reach
      || (bottom > 0 || hidden) && point.y - screen.minY < bottom + reach
  }
}

// Require two clear observations, and never steal back the cursor mid-click.
struct SurfaceGate {
  private(set) var suspended = false
  private var clearAt: Double?
  mutating func observe(_ covered: Bool?, at time: Double, pressed: Int) {
    if covered == true {
      suspended = true
      clearAt = nil
    } else if suspended {
      guard covered == false, pressed == 0 else { clearAt = nil; return }
      if clearAt == nil { clearAt = time + 0.12 }
      if let deadline = clearAt, time >= deadline {
        suspended = false
        clearAt = nil
      }
    }
  }
}
