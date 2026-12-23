import SwiftUI
import AppKit
import QuartzCore

/// The Checkup's animated laptop. Waves flow across its screen and it floats a little; on the home screen the areas
/// circle it in depth, passing behind the lid and in front of the keyboard, and it tilts towards the pointer.
/// The first time it appears, the lid opens and the screen lights up.
///
/// Everything moves in Core Animation, so SwiftUI doesn't re-render and the app stays idle. Under Reduce Motion the
/// lid is open, nothing moves and all areas are in view.
struct LaptopScene: NSViewRepresentable {
    /// Areas circling the laptop. Without them the laptop fills the view's width.
    var orbiting: [Area] = []
    /// Sweeps a beam of light over the screen.
    var isScanning = false
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.appearsActive) private var appearsActive

    /// Height of the scene for a width of 1.
    nonisolated static let orbitAspect: CGFloat = 0.62
    nonisolated static let laptopAspect: CGFloat = 0.7

    func makeNSView(context: Context) -> LaptopSceneView { LaptopSceneView() }

    func updateNSView(_ view: LaptopSceneView, context: Context) {
        view.update(.init(orbiting: orbiting, isScanning: isScanning, moves: !reduceMotion))
        view.setPaused(!appearsActive)
    }
}

final class LaptopSceneView: AmbientLayerView {
    struct Configuration: Equatable {
        var orbiting: [Area] = []
        var isScanning = false
        var moves = true
    }

    /// The lid opens once per launch; coming back to the screen shows it open.
    private static var hasOpened = false

    private var configuration = Configuration()
    private var builtSize: CGSize = .zero
    private let stage = CALayer()
    private let beam = CAGradientLayer()
    private var isOpening = false
    private var pauseRequested = false

    override func setUp() {
        root.masksToBounds = false
        root.addSublayer(stage)
        addTrackingArea(NSTrackingArea(rect: .zero, options: [.mouseMoved, .mouseEnteredAndExited, .activeInKeyWindow, .inVisibleRect],
                                       owner: self))
    }

    func update(_ new: Configuration) {
        guard new != configuration else { return }
        let needsRebuild = new.orbiting != configuration.orbiting || new.moves != configuration.moves
        configuration = new
        if needsRebuild { builtSize = .zero }
        needsLayout = true
        updateBeam()
    }

    /// Waits for the lid to finish opening: the window is often still inactive while the app launches.
    override func setPaused(_ paused: Bool) {
        pauseRequested = paused
        if !isOpening { super.setPaused(paused) }
    }

    override func layoutLayers() {
        let size = root.bounds.size
        guard size.width > 0, size.height > 0, size != builtSize else { return }
        builtSize = size
        stage.sublayers?.forEach { $0.removeFromSuperlayer() }
        stage.transform = CATransform3DIdentity
        stage.frame = root.bounds
        build(in: size)
    }

    // MARK: Building

    private func build(in size: CGSize) {
        let orbits = !configuration.orbiting.isEmpty
        let geometry = Geometry(size: size, orbits: orbits)
        let opens = configuration.moves && orbits && !Self.hasOpened
        if orbits { Self.hasOpened = true }
        if opens {
            isOpening = true
            super.setPaused(false)
        }

        stage.addSublayer(lightPool(geometry))
        if orbits { stage.addSublayer(orbitLine(geometry)) }
        let laptop = laptop(geometry, opens: opens)
        stage.addSublayer(laptop)
        if orbits {
            addTiles(geometry, opens: opens)
            addSparkles(geometry)
        }
        if configuration.moves {
            laptop.add(.loop("position.y", from: laptop.position.y - geometry.laptop * 0.012, to: laptop.position.y + geometry.laptop * 0.012,
                             duration: 3.4), forKey: "float")
        }
        updateBeam()
        if opens {
            DispatchQueue.main.asyncAfter(deadline: .now() + 2.2) { [weak self] in
                guard let self else { return }
                isOpening = false
                setPaused(pauseRequested)
            }
        }
    }

    /// Positions, with the origin at the bottom left.
    private struct Geometry {
        let size: CGSize
        let laptop: CGFloat
        let center: CGPoint
        let radius: CGSize
        var lid: CGSize { CGSize(width: laptop * 0.8, height: laptop * 0.52) }
        var base: CGSize { CGSize(width: laptop, height: laptop * LaptopBase.aspect) }
        /// Bottom edge of the laptop.
        var floor: CGFloat { center.y - (radius.height > 0 ? laptop * 0.09 : 0) }
        var tile: CGFloat { size.width * 0.118 }

        init(size: CGSize, orbits: Bool) {
            self.size = size
            laptop = orbits ? size.width * 0.6 : size.width
            radius = orbits ? CGSize(width: size.width * 0.435, height: size.width * 0.135) : .zero
            center = CGPoint(x: size.width / 2, y: orbits ? size.width * 0.205 : size.height * 0.05)
        }

        /// A point on the orbit. 90° is behind the laptop, 270° in front of it.
        func point(_ angle: CGFloat) -> CGPoint {
            CGPoint(x: center.x + cos(angle) * radius.width, y: center.y + sin(angle) * radius.height)
        }
    }

    /// Coloured light on the floor under the laptop.
    private func lightPool(_ geometry: Geometry) -> CALayer {
        let pool = CAGradientLayer()
        pool.type = .radial
        pool.startPoint = CGPoint(x: 0.5, y: 0.5)
        pool.endPoint = CGPoint(x: 1, y: 1)
        pool.colors = [NSColor(Color(hex: 0x4F6BFF)).withAlphaComponent(0.55).cgColor, NSColor(Color(hex: 0x7A4DFF)).withAlphaComponent(0).cgColor]
        pool.frame = CGRect(x: geometry.center.x - geometry.laptop * 0.7, y: geometry.floor - geometry.laptop * 0.15,
                            width: geometry.laptop * 1.4, height: geometry.laptop * 0.3)
        pool.zPosition = -300
        return pool
    }

    private func orbitLine(_ geometry: Geometry) -> CALayer {
        let line = CAShapeLayer()
        line.frame = stage.bounds
        line.path = CGPath(ellipseIn: CGRect(x: geometry.center.x - geometry.radius.width, y: geometry.center.y - geometry.radius.height,
                                             width: geometry.radius.width * 2, height: geometry.radius.height * 2), transform: nil)
        line.fillColor = nil
        line.strokeColor = NSColor.white.withAlphaComponent(0.16).cgColor
        line.lineWidth = 1
        line.zPosition = -200
        return line
    }

    private func laptop(_ geometry: Geometry, opens: Bool) -> CALayer {
        let laptop = CALayer()
        let height = geometry.lid.height + geometry.base.height
        laptop.bounds = CGRect(x: 0, y: 0, width: geometry.laptop, height: height)
        laptop.position = CGPoint(x: geometry.center.x, y: geometry.floor + height / 2)
        laptop.sublayerTransform.m34 = -1 / (geometry.laptop * 3.2)

        let base = imageLayer(LaptopBase(width: geometry.laptop), size: geometry.base)
        base.position = CGPoint(x: geometry.laptop / 2, y: geometry.base.height / 2)
        laptop.addSublayer(base)

        let lid = imageLayer(LaptopLid(width: geometry.laptop), size: geometry.lid)
        lid.anchorPoint = CGPoint(x: 0.5, y: 0)
        lid.position = CGPoint(x: geometry.laptop / 2, y: geometry.base.height)
        laptop.addSublayer(lid)
        let screen = screen(geometry)
        lid.addSublayer(screen)

        if opens {
            let open = CASpringAnimation(keyPath: "transform.rotation.x")
            open.fromValue = Double.pi * 0.49
            open.toValue = 0
            open.damping = 17
            open.stiffness = 70
            open.duration = open.settlingDuration
            lid.add(open.delayed(0.25, on: lid), forKey: "open")
            let off = CALayer()
            off.frame = screen.bounds
            off.backgroundColor = NSColor(Color(hex: 0x05040F)).cgColor
            off.opacity = 0
            screen.addSublayer(off)
            let wake = CABasicAnimation(keyPath: "opacity")
            wake.fromValue = 1
            wake.toValue = 0
            wake.duration = 0.7
            wake.timingFunction = CAMediaTimingFunction(name: .easeOut)
            off.add(wake.delayed(0.85, on: off), forKey: "wake")
        }
        return laptop
    }

    private func screen(_ geometry: Geometry) -> CALayer {
        let bezel = geometry.laptop * LaptopLid.bezel
        let screen = CAGradientLayer()
        screen.frame = CGRect(origin: .zero, size: geometry.lid).insetBy(dx: bezel, dy: bezel)
        screen.colors = [Color(hex: 0x1D3BC4), Color(hex: 0x140D52)].map { NSColor($0).cgColor }
        screen.startPoint = CGPoint(x: 0, y: 1)
        screen.endPoint = CGPoint(x: 1, y: 0)
        screen.cornerRadius = geometry.laptop * 0.02
        screen.cornerCurve = .continuous
        screen.masksToBounds = true

        let waves: [(level: CGFloat, height: CGFloat, top: UInt32, bottom: UInt32, period: Double, phase: CGFloat)] = [
            (0.66, 0.13, 0x3FB4FF, 0x3650F0, 17, 0),
            (0.46, 0.12, 0x8B6BFF, 0x5A2BE0, 23, 1.9),
            (0.24, 0.1, 0xFF82BA, 0xA544F2, 13, 3.6),
        ]
        for wave in waves {
            screen.addSublayer(waveLayer(in: screen.bounds.size, level: wave.level, height: wave.height, phase: wave.phase,
                                         colors: [Color(hex: wave.top), Color(hex: wave.bottom)], period: wave.period))
        }

        beam.removeAllAnimations()
        beam.colors = [NSColor.white.withAlphaComponent(0).cgColor, NSColor(Color(hex: 0x9FE4FF)).withAlphaComponent(0.55).cgColor,
                       NSColor.white.cgColor, NSColor.white.withAlphaComponent(0).cgColor]
        beam.locations = [0, 0.46, 0.5, 0.52]
        beam.frame = CGRect(x: 0, y: 0, width: screen.bounds.width, height: screen.bounds.height * 0.8)
        screen.addSublayer(beam)

        // A soft reflection that crosses the glass now and then.
        let glint = CAGradientLayer()
        glint.colors = [0, 0.2, 0].map { NSColor.white.withAlphaComponent($0).cgColor }
        glint.startPoint = CGPoint(x: 0, y: 0.35)
        glint.endPoint = CGPoint(x: 1, y: 0.65)
        glint.frame = CGRect(x: -screen.bounds.width, y: 0, width: screen.bounds.width * 0.7, height: screen.bounds.height)
        screen.addSublayer(glint)
        if configuration.moves {
            let cross = CAKeyframeAnimation(keyPath: "position.x")
            cross.values = [-screen.bounds.width * 0.4, screen.bounds.width * 1.4, screen.bounds.width * 1.4]
            cross.keyTimes = [0, 0.28, 1]
            glint.add(cross.repeating(every: 8), forKey: "cross")
        }
        return screen
    }

    /// A wave two periods wide, sliding by one period, so the loop has no seam.
    private func waveLayer(in size: CGSize, level: CGFloat, height: CGFloat, phase: CGFloat, colors: [Color], period: Double) -> CALayer {
        let length = size.width * 1.25
        let top = size.height * (level + height)
        let path = CGMutablePath()
        path.move(to: .zero)
        for step in 0...96 {
            let x = CGFloat(step) / 96 * length * 2
            let turn = x / length * 2 * .pi + phase
            path.addLine(to: CGPoint(x: x, y: size.height * (level + height * (0.7 * sin(turn) + 0.3 * sin(2 * turn + 1)))))
        }
        path.addLine(to: CGPoint(x: length * 2, y: 0))
        path.closeSubpath()
        let mask = CAShapeLayer()
        mask.path = path
        let wave = CAGradientLayer()
        wave.colors = colors.map { NSColor($0).cgColor }
        wave.startPoint = CGPoint(x: 0.5, y: 1)
        wave.endPoint = CGPoint(x: 0.5, y: 0)
        wave.anchorPoint = .zero
        wave.bounds = CGRect(x: 0, y: 0, width: length * 2, height: top)
        wave.mask = mask
        if configuration.moves {
            let flow = CABasicAnimation(keyPath: "position.x")
            flow.fromValue = 0
            flow.toValue = -length
            wave.add(flow.repeating(every: period), forKey: "flow")
        }
        return wave
    }

    private func addTiles(_ geometry: Geometry, opens: Bool) {
        let count = configuration.orbiting.count
        for (index, area) in configuration.orbiting.enumerated() {
            let pad = geometry.tile * 0.4
            let side = geometry.tile + pad * 2
            let picture = GlyphTile(symbol: area.symbol, palette: area.palette, size: geometry.tile)
                .shadow(color: area.palette.bottom.opacity(0.7), radius: geometry.tile * 0.2, y: geometry.tile * 0.08)
                .padding(pad)
            let holder = CALayer()
            holder.bounds = CGRect(x: 0, y: 0, width: side, height: side)
            let image = imageLayer(picture, size: holder.bounds.size)
            image.position = CGPoint(x: side / 2, y: side / 2)
            holder.addSublayer(image)
            stage.addSublayer(holder)

            guard configuration.moves else {
                // Spread over the front of the orbit, where the laptop hides none of them.
                let angle = CGFloat.pi * (0.97 + 1.06 * CGFloat(index) / CGFloat(max(count - 1, 1)))
                holder.position = geometry.point(angle)
                holder.zPosition = 100
                continue
            }
            orbit(holder, geometry, start: CGFloat(index) / CGFloat(count))
            if opens {
                let grow = CASpringAnimation(keyPath: "transform.scale")
                grow.fromValue = 0.2
                grow.toValue = 1
                grow.damping = 13
                grow.stiffness = 120
                grow.duration = grow.settlingDuration
                let delay = 0.75 + Double(index) * 0.09
                image.add(grow.delayed(delay, on: image), forKey: "grow")
                let fade = CABasicAnimation(keyPath: "opacity")
                fade.fromValue = 0
                fade.toValue = 1
                fade.duration = 0.3
                image.add(fade.delayed(delay, on: image), forKey: "fade")
            }
        }
    }

    /// Circles a tile clockwise as seen from above. Tiles hurry behind the lid and linger in front, so most stay in view.
    private func orbit(_ holder: CALayer, _ geometry: Geometry, start: CGFloat) {
        let steps = 120
        let angles = (0...steps).map { step -> CGFloat in
            let turn = (start + CGFloat(step) / CGFloat(steps)) * 2 * .pi
            return turn - 0.5 * cos(turn)
        }
        func keyframes(_ keyPath: String, _ value: (CGFloat) -> Any) -> CAKeyframeAnimation {
            let animation = CAKeyframeAnimation(keyPath: keyPath)
            animation.values = angles.map(value)
            return animation
        }
        let group = CAAnimationGroup()
        group.animations = [
            keyframes("position") { NSValue(point: geometry.point($0)) },
            keyframes("zPosition") { -sin($0) * 100 },
            keyframes("transform.scale") { 0.94 - sin($0) * 0.16 },
            keyframes("opacity") { 0.86 - sin($0) * 0.14 },
        ]
        group.animations?.forEach { $0.duration = 44 }
        holder.position = geometry.point(angles[0])
        holder.add(group.repeating(every: 44), forKey: "orbit")
    }

    private func addSparkles(_ geometry: Geometry) {
        let places: [(x: CGFloat, y: CGFloat, size: CGFloat, delay: Double)] = [
            (0.1, 0.8, 0.032, 0), (0.2, 0.95, 0.018, 1.7), (0.88, 0.86, 0.026, 0.9), (0.95, 0.66, 0.016, 2.6), (0.05, 0.58, 0.014, 3.1),
        ]
        for place in places {
            let side = geometry.size.width * place.size
            let sparkle = CAShapeLayer()
            sparkle.bounds = CGRect(x: 0, y: 0, width: side, height: side)
            sparkle.position = CGPoint(x: geometry.size.width * place.x, y: geometry.size.height * place.y)
            sparkle.path = Self.sparkle(side)
            sparkle.fillColor = NSColor(Color(hex: 0xBFD4FF)).cgColor
            sparkle.opacity = 0.45
            sparkle.zPosition = -250
            stage.addSublayer(sparkle)
            guard configuration.moves else { continue }
            for (keyPath, from, to) in [("opacity", 0.12, 0.8), ("transform.scale", 0.7, 1.1)] {
                let twinkle = CABasicAnimation.loop(keyPath, from: from, to: to, duration: 2.3)
                twinkle.timeOffset = place.delay
                sparkle.add(twinkle, forKey: keyPath)
            }
        }
    }

    private static func sparkle(_ side: CGFloat) -> CGPath {
        let path = CGMutablePath()
        let middle = CGPoint(x: side / 2, y: side / 2)
        let tips = [CGPoint(x: side / 2, y: side), CGPoint(x: side, y: side / 2), CGPoint(x: side / 2, y: 0), CGPoint(x: 0, y: side / 2)]
        path.move(to: tips[3])
        for tip in tips { path.addQuadCurve(to: tip, control: middle) }
        return path
    }

    private func updateBeam() {
        beam.isHidden = !configuration.isScanning || !configuration.moves
        guard !beam.isHidden, let screen = beam.superlayer else { return beam.removeAllAnimations() }
        guard beam.animation(forKey: "sweep") == nil else { return }
        let sweep = CABasicAnimation(keyPath: "position.y")
        sweep.fromValue = screen.bounds.height * 1.4
        sweep.toValue = -screen.bounds.height * 0.4
        sweep.timingFunction = CAMediaTimingFunction(name: .easeInEaseOut)
        beam.add(sweep.repeating(every: 2.4), forKey: "sweep")
    }

    /// Draws a SwiftUI view once into a layer.
    private func imageLayer(_ view: some View, size: CGSize) -> CALayer {
        let renderer = ImageRenderer(content: view.frame(width: size.width, height: size.height))
        renderer.scale = max(2, window?.backingScaleFactor ?? 2)
        let layer = CALayer()
        layer.bounds = CGRect(origin: .zero, size: size)
        layer.contents = renderer.cgImage
        layer.contentsGravity = .resize
        return layer
    }

    // MARK: Pointer

    override func mouseMoved(with event: NSEvent) {
        guard configuration.moves, !configuration.orbiting.isEmpty, bounds.width > 0 else { return }
        let point = convert(event.locationInWindow, from: nil)
        tilt(x: (point.x / bounds.width - 0.5) * 2, y: (point.y / bounds.height - 0.5) * 2)
    }

    override func mouseExited(with event: NSEvent) { tilt(x: 0, y: 0) }

    /// Leans the scene a few degrees towards the pointer. `x` and `y` run from -1 to 1.
    private func tilt(x: CGFloat, y: CGFloat) {
        var transform = CATransform3DIdentity
        transform.m34 = -1 / 900
        transform = CATransform3DRotate(transform, x * 0.14, 0, 1, 0)
        transform = CATransform3DRotate(transform, -y * 0.09, 1, 0, 0)
        CATransaction.begin()
        CATransaction.setAnimationDuration(0.45)
        CATransaction.setAnimationTimingFunction(CAMediaTimingFunction(name: .easeOut))
        stage.transform = transform
        CATransaction.commit()
    }
}

// MARK: - Animation helpers

private extension CAAnimation {
    /// Loops for ever. Kept when finished, so it survives the window being hidden.
    func repeating(every duration: Double) -> Self {
        self.duration = duration
        repeatCount = .infinity
        isRemovedOnCompletion = false
        return self
    }

    /// Starts after `delay` and shows the first frame until then.
    func delayed(_ delay: Double, on layer: CALayer) -> Self {
        beginTime = layer.convertTime(CACurrentMediaTime(), from: nil) + delay
        fillMode = .backwards
        return self
    }
}

private extension CAAnimation {
    /// Eases back and forth between two values for ever.
    static func loop(_ keyPath: String, from: CGFloat, to: CGFloat, duration: Double) -> CABasicAnimation {
        let animation = CABasicAnimation(keyPath: keyPath)
        animation.fromValue = from
        animation.toValue = to
        animation.autoreverses = true
        animation.timingFunction = CAMediaTimingFunction(name: .easeInEaseOut)
        return animation.repeating(every: duration)
    }
}

// MARK: - Laptop parts

/// The lid with an empty screen. `LaptopScene` draws the moving wallpaper on it.
private struct LaptopLid: View {
    let width: CGFloat
    /// Width of the frame around the screen, for a laptop 1 wide.
    nonisolated static let bezel: CGFloat = 0.02

    var body: some View {
        let shape = UnevenRoundedRectangle(topLeadingRadius: width * 0.038, bottomLeadingRadius: width * 0.01,
                                           bottomTrailingRadius: width * 0.01, topTrailingRadius: width * 0.038, style: .continuous)
        shape.fill(Color(hex: 0x0B0A1E))
            .overlay(shape.strokeBorder(LinearGradient(colors: [.white.opacity(0.8), Color(hex: 0x9A94E8).opacity(0.5)],
                                                       startPoint: .top, endPoint: .bottom), lineWidth: max(1, width / 190)))
    }
}

/// Keyboard deck and front edge.
private struct LaptopBase: View {
    let width: CGFloat
    /// Height for a width of 1.
    nonisolated static let aspect: CGFloat = 0.113

    private var deckHeight: CGFloat { width * 0.085 }
    private var lipHeight: CGFloat { width * 0.028 }

    var body: some View {
        VStack(spacing: 0) {
            ZStack {
                Trapezoid(topInset: width * 0.1)
                    .fill(LinearGradient(colors: [Color(hex: 0x8C87CC), Color(hex: 0xD9D7FA)], startPoint: .top, endPoint: .bottom))
                Trapezoid(topInset: width * 0.05)
                    .fill(Color(hex: 0x1A1740).opacity(0.85))
                    .frame(width: width * 0.8, height: deckHeight * 0.44)
                    .offset(y: -deckHeight * 0.17)
                Trapezoid(topInset: width * 0.008)
                    .fill(Color(hex: 0xA5A1DE))
                    .frame(width: width * 0.22, height: deckHeight * 0.24)
                    .offset(y: deckHeight * 0.27)
            }
            .frame(width: width, height: deckHeight)
            UnevenRoundedRectangle(bottomLeadingRadius: lipHeight, bottomTrailingRadius: lipHeight, style: .continuous)
                .fill(LinearGradient(colors: [Color(hex: 0xF1F0FF), Color(hex: 0x6F69B4)], startPoint: .top, endPoint: .bottom))
                .overlay(alignment: .top) {
                    UnevenRoundedRectangle(bottomLeadingRadius: lipHeight * 0.5, bottomTrailingRadius: lipHeight * 0.5, style: .continuous)
                        .fill(Color(hex: 0x6F69B4))
                        .frame(width: width * 0.15, height: lipHeight * 0.45)
                }
                .frame(width: width, height: lipHeight)
        }
    }
}

/// A rectangle whose top edge is shorter by `topInset` on each side.
private struct Trapezoid: Shape {
    let topInset: CGFloat

    func path(in rect: CGRect) -> Path {
        Path { path in
            path.move(to: CGPoint(x: rect.minX + topInset, y: rect.minY))
            path.addLine(to: CGPoint(x: rect.maxX - topInset, y: rect.minY))
            path.addLine(to: CGPoint(x: rect.maxX, y: rect.maxY))
            path.addLine(to: CGPoint(x: rect.minX, y: rect.maxY))
            path.closeSubpath()
        }
    }
}

#Preview("Laptop") {
    HStack(spacing: 40) {
        LaptopScene(orbiting: CheckupLane.allCases.map(\.area)).frame(width: 400, height: 400 * LaptopScene.orbitAspect)
        LaptopScene(isScanning: true).frame(width: 200, height: 200 * LaptopScene.laptopAspect)
    }
    .padding(60)
    .immersiveScene(.smartCare)
}
