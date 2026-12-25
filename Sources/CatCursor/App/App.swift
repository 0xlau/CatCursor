import AppKit

@main
struct CatCursor {
  @MainActor static func main() {
    if CommandLine.arguments.contains("--version") {
      let version =
        Bundle.main.object(forInfoDictionaryKey: "CFBundleShortVersionString") as? String
        ?? "development"
      print("Cat Cursor \(version)")
      return
    }
    let app = NSApplication.shared
    let agent = CatAgent()
    app.setActivationPolicy(.accessory)
    app.delegate = agent
    withExtendedLifetime(agent) { app.run() }
  }
}
