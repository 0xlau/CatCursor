import Foundation
import XCTest

@testable import CatCursor

final class InputTests: XCTestCase {
  func testLongPressAndDragThresholds() {
    var gesture = DragGestureState()
    XCTAssertFalse(gesture.sample(.zero, down: true, at: 0))
    XCTAssertFalse(gesture.sample(.zero, down: true, at: 0.15))
    XCTAssertTrue(gesture.sample(.zero, down: true, at: 0.23))
    XCTAssertFalse(gesture.sample(.zero, down: false, at: 0.3))
    XCTAssertFalse(gesture.sample(.zero, down: true, at: 1))
    XCTAssertTrue(gesture.sample(CGPoint(x: 4, y: 0), down: true, at: 1.16))
    XCTAssertFalse(gesture.sample(.zero, down: false, at: 1.2))
    XCTAssertFalse(gesture.sample(.zero, down: true, at: 2))
    XCTAssertTrue(gesture.sample(CGPoint(x: 0, y: 12), down: true, at: 2.01))
  }

  func testSpeedCapAndDragTakeover() {
    for hz in [30, 60, 120] {
      for speed in [300.0, 600, 1200, 2400] {
        var follower = CatFollower()
        let target = CGPoint(x: 720, y: -960)
        _ = follower.advance(to: .zero, at: 0, speed: speed, dragging: false)
        for i in 1...Int(1200 / speed * Double(hz) + 1) {
          let t = Double(i) / Double(hz)
          let p = follower.advance(to: target, at: t, speed: speed, dragging: false)
          XCTAssertEqual(hypot(p.x, p.y), min(t * speed, 1200), accuracy: 0.00001)
        }
        XCTAssertEqual(follower.point, target)
        XCTAssertEqual(follower.advance(to: .zero, at: 5, speed: speed, dragging: true), .zero)
        XCTAssertNotEqual(
          follower.advance(to: target, at: 5.01, speed: speed, dragging: false), target)
        XCTAssertEqual(
          follower.advance(to: target, at: 5.02, speed: CatFollower.instant, dragging: false),
          target)
      }
    }
  }

  func testNoTeleportAcrossDisplaysAfterSleep() {
    var f = CatFollower()
    let first = CGPoint(x: -1300, y: 700)
    let second = CGPoint(x: 2200, y: -200)
    XCTAssertEqual(f.advance(to: first, at: 100, speed: 400, dragging: false), first)
    let next = f.advance(to: second, at: 1000, speed: 400, dragging: false)
    XCTAssertEqual(hypot(next.x - first.x, next.y - first.y), 20, accuracy: 0.00001)
  }

  func testChaseEasesLargeJumpsUntilThePointerIsGrabbed() {
    for hz in [30.0, 60, 120] {
      var chase = ChasePosition()
      let nudge = CGPoint(x: 3, y: 4)
      let far = CGPoint(x: -2400, y: 700)
      XCTAssertEqual(chase.sample(.zero, at: 0, lock: false), .zero)
      XCTAssertEqual(chase.sample(nudge, at: 1 / hz, lock: false), nudge)
      let step = chase.sample(far, at: 2 / hz, lock: false)
      XCTAssertLessThan(step.x, nudge.x)
      XCTAssertGreaterThan(step.y, nudge.y)
      XCTAssertLessThanOrEqual(hypot(step.x - nudge.x, step.y - nudge.y), 5400 / hz + 0.001)
      XCTAssertEqual(chase.sample(far, at: 3 / hz, lock: true), far)
    }
  }
}
