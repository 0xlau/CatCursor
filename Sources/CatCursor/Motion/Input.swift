import AppKit
import AudioToolbox
import CoreAudio

struct DragGestureState {
  var origin: CGPoint?
  var start = 0.0
  var dragging = false
  mutating func sample(_ point: CGPoint, down: Bool, at time: Double) -> Bool {
    guard down else {
      origin = nil
      dragging = false
      return false
    }
    if let origin {
      let d = hypot(point.x - origin.x, point.y - origin.y)
      let elapsed = time - start
      // Resolve a long press without delaying short clicks.
      if elapsed >= 0.22 || (elapsed >= 0.14 && d >= 4) || d >= 12 { dragging = true }
    } else {
      origin = point
      start = time
    }
    return dragging
  }
}

/// The panel tracks this point in macOS screen coordinates. Only the animation
/// is speed-limited. System mouse events always go to their real destination.
struct CatFollower {
  static let speeds = 300.0...2500.0
  static let instant = speeds.upperBound
  private(set) var point: CGPoint?
  private var previous = 0.0

  mutating func advance(to target: CGPoint, at time: Double, speed: Double, dragging: Bool)
    -> CGPoint
  {
    let dt = min(0.05, max(0, time - previous))
    previous = time
    if let source = point, !dragging, speed < Self.instant {
      let dx = target.x - source.x
      let dy = target.y - source.y
      let distance = hypot(dx, dy)
      let travel = max(Self.speeds.lowerBound, speed) * dt
      if distance > travel {
        let next = CGPoint(
          x: source.x + dx * travel / distance, y: source.y + dy * travel / distance)
        point = next
        return next
      }
    }
    point = target
    return target
  }
}

// Read the output device only. No keyboard events or audio samples are captured.
struct OutputVolume {
  private var last: Float32?
  private var device: AudioObjectID = 0
  private var next = 0.0
  mutating func changed(at time: Double) -> Bool {
    guard time >= next else { return false }
    next = time + 0.25
    var output: AudioObjectID = 0
    var value: Float32 = 0
    guard
      read(
        AudioObjectID(kAudioObjectSystemObject), kAudioHardwarePropertyDefaultOutputDevice,
        kAudioObjectPropertyScopeGlobal, &output),
      read(output, kAudioDevicePropertyVolumeScalar, kAudioDevicePropertyScopeOutput, &value)
        || read(
          output, kAudioHardwareServiceDeviceProperty_VirtualMainVolume,
          kAudioDevicePropertyScopeOutput, &value)
    else {
      last = nil
      return false
    }
    defer {
      last = value
      device = output
    }
    return device == output && last != nil && last != value
  }
  private func read<T: BitwiseCopyable>(
    _ object: AudioObjectID, _ selector: AudioObjectPropertySelector,
    _ scope: AudioObjectPropertyScope, _ value: inout T
  ) -> Bool {
    var addr = AudioObjectPropertyAddress(
      mSelector: selector, mScope: scope, mElement: kAudioObjectPropertyElementMain)
    var n = UInt32(MemoryLayout<T>.size)
    return AudioObjectHasProperty(object, &addr)
      && AudioObjectGetPropertyData(object, &addr, 0, nil, &n, &value) == noErr
  }
}
