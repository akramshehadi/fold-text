import AppKit

final class WindowSpring {
  static let response: CGFloat = 0.32

  private weak var window: NSWindow?
  private var target = NSRect.zero
  private var velocity = [CGFloat](repeating: 0, count: 4)
  private var position = [CGFloat](repeating: 0, count: 4)
  private var link: CADisplayLink?

  var isActive: Bool { link != nil }
  var targetFrame: NSRect { target }

  init(window: NSWindow) {
    self.window = window
  }

  func animate(to frame: NSRect) {
    guard let window else { return }
    target = frame
    if NSWorkspace.shared.accessibilityDisplayShouldReduceMotion || !window.isVisible {
      cancel()
      set(frame)
      return
    }
    guard link == nil else { return }
    velocity = [0, 0, 0, 0]
    let start = window.frame
    position = [start.origin.x, start.origin.y, start.size.width, start.size.height]
    let made = window.displayLink(target: self, selector: #selector(tick(_:)))
    made.add(to: .main, forMode: .common)
    link = made
  }

  func cancel() {
    link?.invalidate()
    link = nil
    velocity = [0, 0, 0, 0]
  }

  @objc private func tick(_ link: CADisplayLink) {
    guard window != nil else { cancel(); return }
    let dt = CGFloat(min(max(link.targetTimestamp - link.timestamp, 1.0 / 240), 1.0 / 20))
    let omega = 2 * CGFloat.pi / WindowSpring.response
    let decay = exp(-omega * dt)
    let now = position
    let goal = [target.origin.x, target.origin.y, target.size.width, target.size.height]
    var next = now
    var settled = true
    for i in 0..<4 {
      let d = now[i] - goal[i]
      let v = velocity[i]
      let c = v + omega * d
      next[i] = goal[i] + (d + c * dt) * decay
      velocity[i] = (v - omega * c * dt) * decay
      if abs(next[i] - goal[i]) > 0.25 || abs(velocity[i]) > 4 { settled = false }
    }
    if settled {
      cancel()
      set(target)
    } else {
      position = next
      set(NSRect(x: next[0], y: next[1], width: next[2], height: next[3]))
    }
  }

  private func set(_ frame: NSRect) {
    guard let window else { return }
    window.setFrame(frame, display: true)
  }
}
