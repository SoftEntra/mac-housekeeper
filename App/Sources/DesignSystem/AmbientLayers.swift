import SwiftUI
import AppKit
import QuartzCore

// Continuous ambient motion (breathing glows, drifting scene light, spinners) runs as Core Animation layer
// animations. The render server plays them, so SwiftUI never re-renders for them and an idle scene costs the
// app almost no CPU. Every view here holds still under Reduce Motion and pauses while the window is inactive.

/// A soft radial glow that slowly rises and falls.
struct BreathingGlow: NSViewRepresentable {
    let color: Color
    var breathes = true
    var restingOpacity: Float = 0.45
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.appearsActive) private var appearsActive

    func makeNSView(context: Context) -> GlowLayerView { GlowLayerView() }

    func updateNSView(_ view: GlowLayerView, context: Context) {
        view.update(color: NSColor(color), breathes: breathes && !reduceMotion, restingOpacity: restingOpacity)
        view.setPaused(!appearsActive)
    }

    final class GlowLayerView: AmbientLayerView {
        private let glow = CAGradientLayer()

        override func setUp() {
            glow.type = .radial
            glow.startPoint = CGPoint(x: 0.5, y: 0.5)
            glow.endPoint = CGPoint(x: 1, y: 1)
            glow.locations = [0, 0.4, 1]
            root.addSublayer(glow)
        }

        override func layoutLayers() { glow.frame = root.bounds }

        func update(color: NSColor, breathes: Bool, restingOpacity: Float) {
            glow.colors = [color.withAlphaComponent(1).cgColor, color.withAlphaComponent(0.4).cgColor, color.withAlphaComponent(0).cgColor]
            guard breathes else {
                glow.removeAnimation(forKey: "breathe")
                glow.opacity = restingOpacity
                return
            }
            guard glow.animation(forKey: "breathe") == nil else { return }
            let opacity = CABasicAnimation(keyPath: "opacity")
            opacity.fromValue = restingOpacity * 0.8
            opacity.toValue = min(1, restingOpacity * 1.4)
            let scale = CABasicAnimation(keyPath: "transform.scale")
            scale.fromValue = 0.98
            scale.toValue = 1.12
            let group = CAAnimationGroup()
            group.animations = [opacity, scale]
            group.duration = 2.4
            group.autoreverses = true
            group.repeatCount = .infinity
            group.timingFunction = CAMediaTimingFunction(name: .easeInEaseOut)
            glow.add(group, forKey: "breathe")
        }
    }
}

/// Two large pools of scene light drifting across the scene over about a minute.
/// They use the scene's own mesh colours, so they never make the scene lighter than its lightest colour.
struct DriftingSceneLight: NSViewRepresentable {
    let colors: [Color]
    @Environment(\.appearsActive) private var appearsActive

    func makeNSView(context: Context) -> DriftView { DriftView() }

    func updateNSView(_ view: DriftView, context: Context) {
        view.update(colors: colors.map { NSColor($0) })
        view.setPaused(!appearsActive)
    }

    final class DriftView: AmbientLayerView {
        private let pools = [CAGradientLayer(), CAGradientLayer()]
        private var animatedSize: CGSize = .zero

        override func setUp() {
            for pool in pools {
                pool.type = .radial
                pool.startPoint = CGPoint(x: 0.5, y: 0.5)
                pool.endPoint = CGPoint(x: 1, y: 1)
                root.addSublayer(pool)
            }
        }

        func update(colors: [NSColor]) {
            for (pool, color) in zip(pools, colors) {
                pool.colors = [color.withAlphaComponent(0.75).cgColor, color.withAlphaComponent(0).cgColor]
            }
        }

        override func layoutLayers() {
            let size = root.bounds.size
            guard size.width > 0, size.height > 0, size != animatedSize else { return }
            animatedSize = size
            let side = max(size.width, size.height) * 0.75
            // Unit-space paths (origin bottom-left): one pool wanders along the top, one through the middle.
            let paths: [(from: CGPoint, to: CGPoint, duration: Double)] = [
                (CGPoint(x: 0.3, y: 0.95), CGPoint(x: 0.72, y: 0.85), 47),
                (CGPoint(x: 0.62, y: 0.42), CGPoint(x: 0.38, y: 0.58), 61),
            ]
            for (pool, path) in zip(pools, paths) {
                pool.bounds = CGRect(x: 0, y: 0, width: side, height: side)
                let start = CGPoint(x: path.from.x * size.width, y: path.from.y * size.height)
                pool.position = start
                let drift = CABasicAnimation(keyPath: "position")
                drift.fromValue = NSValue(point: start)
                drift.toValue = NSValue(point: CGPoint(x: path.to.x * size.width, y: path.to.y * size.height))
                drift.duration = path.duration
                drift.autoreverses = true
                drift.repeatCount = .infinity
                drift.timingFunction = CAMediaTimingFunction(name: .easeInEaseOut)
                pool.add(drift, forKey: "drift")
            }
        }
    }
}

/// An arc spinning round a circle: a quick quarter arc for work of unknown length, or a slow, short sweep.
struct SpinnerRing: NSViewRepresentable {
    let lineWidth: CGFloat
    let color: Color
    /// Seconds per turn.
    var period: Double = 1.1
    /// Fraction of the circle the arc covers.
    var length: CGFloat = 0.28
    @Environment(\.appearsActive) private var appearsActive

    func makeNSView(context: Context) -> SpinnerView { SpinnerView() }

    func updateNSView(_ view: SpinnerView, context: Context) {
        view.update(lineWidth: lineWidth, color: NSColor(color).cgColor, period: period, length: length)
        view.setPaused(!appearsActive)
    }

    final class SpinnerView: AmbientLayerView {
        private let arc = CAShapeLayer()
        private var period = 1.1

        override func setUp() {
            arc.fillColor = nil
            arc.lineCap = .round
            arc.strokeStart = 0
            arc.strokeEnd = 0.28
            root.addSublayer(arc)
        }

        func update(lineWidth: CGFloat, color: CGColor, period: Double, length: CGFloat) {
            arc.lineWidth = lineWidth
            arc.strokeColor = color
            arc.strokeEnd = length
            if period != self.period {
                self.period = period
                arc.removeAnimation(forKey: "spin")
            }
            needsLayout = true
        }

        override func layoutLayers() {
            arc.frame = root.bounds
            let inset = arc.lineWidth / 2
            arc.path = CGPath(ellipseIn: root.bounds.insetBy(dx: inset, dy: inset), transform: nil)
            guard arc.animation(forKey: "spin") == nil else { return }
            let spin = CABasicAnimation(keyPath: "transform.rotation.z")
            spin.fromValue = 0
            spin.toValue = -2 * Double.pi   // clockwise
            spin.duration = period
            spin.repeatCount = .infinity
            arc.add(spin, forKey: "spin")
        }
    }
}

/// A ring whose colours travel round it, like light running along a glass edge.
struct FlowingRing: NSViewRepresentable {
    let colors: [Color]
    let lineWidth: CGFloat
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.appearsActive) private var appearsActive

    func makeNSView(context: Context) -> RingView { RingView() }

    func updateNSView(_ view: RingView, context: Context) {
        view.update(colors: colors.map { NSColor($0).cgColor }, lineWidth: lineWidth, flows: !reduceMotion)
        view.setPaused(!appearsActive)
    }

    final class RingView: AmbientLayerView {
        private let gradient = CAGradientLayer()
        private let ring = CAShapeLayer()

        override func setUp() {
            gradient.type = .conic
            gradient.startPoint = CGPoint(x: 0.5, y: 0.5)
            gradient.endPoint = CGPoint(x: 0.5, y: 1)
            ring.fillColor = nil
            ring.strokeColor = .white
            root.addSublayer(gradient)
            root.mask = ring
        }

        func update(colors: [CGColor], lineWidth: CGFloat, flows: Bool) {
            // The first colour again at the end, so the circle has no seam.
            gradient.colors = colors + colors.prefix(1)
            ring.lineWidth = lineWidth
            if !flows {
                gradient.removeAnimation(forKey: "flow")
            } else if gradient.animation(forKey: "flow") == nil {
                let flow = CABasicAnimation(keyPath: "transform.rotation.z")
                flow.fromValue = 0
                flow.toValue = -2 * Double.pi
                flow.duration = 7
                flow.repeatCount = .infinity
                flow.isRemovedOnCompletion = false
                gradient.add(flow, forKey: "flow")
            }
            needsLayout = true
        }

        override func layoutLayers() {
            gradient.bounds = root.bounds
            gradient.position = CGPoint(x: root.bounds.midX, y: root.bounds.midY)
            ring.frame = root.bounds
            ring.path = CGPath(ellipseIn: root.bounds.insetBy(dx: ring.lineWidth / 2, dy: ring.lineWidth / 2), transform: nil)
        }
    }
}

/// Base class: a layer-hosting view that ignores the mouse and can pause its animations.
class AmbientLayerView: NSView {
    let root = CALayer()

    override init(frame frameRect: NSRect) {
        super.init(frame: frameRect)
        layer = root
        wantsLayer = true
        setUp()
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) { nil }

    /// Adds sublayers. Called once.
    func setUp() {}

    /// Lays out sublayers for the current bounds. Implicit animations are off.
    func layoutLayers() {}

    override func layout() {
        super.layout()
        CATransaction.begin()
        CATransaction.setDisableActions(true)
        layoutLayers()
        CATransaction.commit()
    }

    override func setFrameSize(_ newSize: NSSize) {
        super.setFrameSize(newSize)
        needsLayout = true
    }

    /// Layers are drawn by the render server at their own scale; keep it at the screen's.
    override func viewDidChangeBackingProperties() {
        super.viewDidChangeBackingProperties()
        let scale = window?.backingScaleFactor ?? 2
        root.contentsScale = scale
        root.sublayers?.forEach { $0.contentsScale = scale }
    }

    override func hitTest(_ point: NSPoint) -> NSView? { nil }

    /// Freezes animations in place while the window is inactive and resumes them where they stopped.
    func setPaused(_ paused: Bool) {
        let isPaused = root.speed == 0
        guard paused != isPaused else { return }
        if paused {
            let time = root.convertTime(CACurrentMediaTime(), from: nil)
            root.speed = 0
            root.timeOffset = time
        } else {
            let pausedTime = root.timeOffset
            root.speed = 1
            root.timeOffset = 0
            root.beginTime = 0
            root.beginTime = root.convertTime(CACurrentMediaTime(), from: nil) - pausedTime
        }
    }
}
