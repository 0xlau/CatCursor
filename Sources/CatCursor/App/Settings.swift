import SwiftUI
import WebKit

enum CatPrefs {
  static let diameter = "cat.dotDiameter"
  static let feedback = "cat.pointerFeedback"
  static let clearance = "cat.clearance"
  static let coat = "cat.orange"
  static let size = "cat.size"
  static let gap = "cat.gap"
  static let speed = "cat.maxFollowSpeed"
  static let hideIdle = "cat.hideIdle"
  static let hideCursor = "cat.hideCursor"
}

struct CatSettings: View {
  @AppStorage(CatPrefs.coat) private var orange = false
  @AppStorage(CatPrefs.size) private var size = 100.0
  @AppStorage(CatPrefs.gap) private var gap = 0.0
  @AppStorage(CatPrefs.speed) private var speed = CatFollower.instant
  @AppStorage(CatPrefs.hideIdle) private var hideIdle = true
  @AppStorage(CatPrefs.hideCursor) private var hideCursor = true

  @AppStorage(CatPrefs.diameter) private var diameter = 6
  @AppStorage(CatPrefs.feedback) private var feedback = true
  @AppStorage(CatPrefs.clearance) private var clearance = true

  var body: some View {
    VStack(spacing: 16) {
      CatPreview(orange: orange, size: size, gap: gap, hideCursor: hideCursor, diameter: diameter)
        .frame(height: 192)
        .allowsHitTesting(false)
        .background(
          LinearGradient(
            colors: [
              Color(red: 0.96, green: 0.94, blue: 0.89), Color(red: 0.87, green: 0.90, blue: 0.85),
            ], startPoint: .topLeading, endPoint: .bottomTrailing)
        )
        .clipShape(.rect(cornerRadius: 16))
        .accessibilityLabel("Cat and pointer preview")
        .overlay(alignment: .topTrailing) {
          HStack(spacing: 10) {
            avatar(false)
            avatar(true)
          }
          .padding(14)
          .accessibilityElement(children: .contain)
          .accessibilityLabel("Choose a cat")
        }
      Grid(alignment: .leading, horizontalSpacing: 20, verticalSpacing: 13) {
        GridRow {
          Text("Pointer style")
          Picker("Pointer style", selection: $hideCursor) {
            Text("System pointer").tag(false)
            Text("Black dot").tag(true)
          }.labelsHidden().pickerStyle(.segmented)
        }
        GridRow {
          Text("Dot size")
          Picker("Dot size", selection: $diameter) {
            Text("Small").tag(4)
            Text("Medium").tag(6)
            Text("Large").tag(8)
          }.labelsHidden().pickerStyle(.segmented)
        }.disabled(!hideCursor)
        Divider()
        row(String(localized: "Cat size"), value: $size, range: 50...150)
        row(String(localized: "Pointer gap"), value: $gap, range: 0...60)
        row(String(localized: "Max follow speed"), value: $speed, range: CatFollower.speeds)
          .help(
            "Slide left to let your cat chase the pointer. Slide all the way right for instant tracking."
          )
      }
      Divider()
      HStack {
        VStack(alignment: .leading, spacing: 3) {
          Text("Pointer feedback")
          Text("Show clicks, text selection, zoom and resize cues.")
            .font(.caption).foregroundStyle(.secondary)
        }
        Spacer()
        Toggle("Pointer feedback", isOn: $feedback).labelsHidden().toggleStyle(.switch)
      }.disabled(!hideCursor)
      HStack {
        Text("Hide the pointer after 1 second of inactivity")
        Spacer()
        Toggle("Hide the pointer after 1 second of inactivity", isOn: $hideIdle)
          .labelsHidden().toggleStyle(.switch)
      }
      HStack {
        VStack(alignment: .leading, spacing: 3) {
          Text("Keep controls clear")
          Text("Keep the cat clear of the pointer, window buttons and Dock.")
            .font(.caption).foregroundStyle(.secondary)
        }
        Spacer()
        Toggle("Keep controls clear", isOn: $clearance).labelsHidden().toggleStyle(.switch)
      }
    }.padding(22).frame(width: 440)
  }

  private static let blackPortrait = portrait("black")
  private static let orangePortrait = portrait("orange")

  private static func portrait(_ name: String) -> NSImage {
    guard let url = Bundle.main.url(forResource: name, withExtension: "png"),
      let image = NSImage(contentsOf: url)
    else { return NSApp.applicationIconImage }
    image.isTemplate = false
    return image
  }

  private func avatar(_ isOrange: Bool) -> some View {
    let selected = orange == isOrange
    let name = isOrange ? String(localized: "Marmalade") : String(localized: "Midnight")
    return Button {
      orange = isOrange
    } label: {
      Image(nsImage: isOrange ? Self.orangePortrait : Self.blackPortrait)
        .renderingMode(.original)
        .resizable()
        .scaledToFit()
        .frame(width: 44, height: 44)
        .background(Color.white.opacity(selected ? 0.94 : 0.52))
        .clipShape(Circle())
        .overlay {
          Circle().stroke(
            selected ? Color(red: 0.91, green: 0.65, blue: 0.12) : .white.opacity(0.7),
            lineWidth: selected ? 2.5 : 1)
        }
        .contentShape(Circle())
    }
    .buttonStyle(.plain)
    .accessibilityLabel(name)
    .accessibilityAddTraits(selected ? .isSelected : [])
    .help(name)
  }

  private func row(_ name: String, value: Binding<Double>, range: ClosedRange<Double>) -> some View
  {
    GridRow {
      Text(name)
      Slider(value: value, in: range) { Text(name) }.labelsHidden()
    }
  }
}

private struct CatPreview: NSViewRepresentable {
  let orange: Bool
  let size: Double
  let gap: Double
  let hideCursor: Bool
  let diameter: Int
  func makeCoordinator() -> Bridge { Bridge() }
  func makeNSView(context: Context) -> WKWebView {
    let web = WKWebView()
    web.setValue(false, forKey: "drawsBackground")
    web.navigationDelegate = context.coordinator
    if let url = Bundle.main.url(forResource: "overlay", withExtension: "html") {
      web.loadFileURL(url, allowingReadAccessTo: url.deletingLastPathComponent())
    }
    return web
  }
  func updateNSView(_ web: WKWebView, context: Context) {
    let bridge = context.coordinator
    bridge.js = "preview(\(orange),\(size/100),\(gap),\(hideCursor),\(diameter))"
    if bridge.ready { web.evaluateJavaScript(bridge.js) }
  }
  final class Bridge: NSObject, WKNavigationDelegate {
    var ready = false, js = ""
    func webView(_ webView: WKWebView, didFinish navigation: WKNavigation!) {
      ready = true
      webView.evaluateJavaScript(js)
    }
  }
}
