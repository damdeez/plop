import AppKit

/// The checkmark beside the title. It draws itself, with a small pop at the end.
final class SavedMark: NSView {
    private let check = CAShapeLayer()

    var color = NSColor.white { didSet { check.strokeColor = color.cgColor } }

    var isShown = false {
        didSet {
            guard isShown != oldValue else { return }
            let opacity = layer?.presentation()?.opacity
            alphaValue = isShown ? 1 : 0
            guard window?.isVisible == true, !NSWorkspace.shared.accessibilityDisplayShouldReduceMotion else { return }
            if isShown { drawIn() } else { fadeOut(from: opacity ?? 1) }
        }
    }

    init() {
        super.init(frame: .zero)
        wantsLayer = true
        alphaValue = 0
        // VoiceOver skips it, as it would come up after every pause.
        setAccessibilityElement(false)
        let path = CGMutablePath()
        path.move(to: CGPoint(x: 1, y: 4.5))
        path.addLine(to: CGPoint(x: 3.8, y: 1.5))
        path.addLine(to: CGPoint(x: 9, y: 8.5))
        check.path = path
        check.bounds = CGRect(x: 0, y: 0, width: 10, height: 10)
        check.fillColor = nil
        check.lineWidth = 1.8
        check.lineCap = .round
        check.lineJoin = .round
        layer?.addSublayer(check)
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) { fatalError("Not used") }

    override func layout() {
        super.layout()
        // Without this it would slide to its new place.
        CATransaction.begin()
        CATransaction.setDisableActions(true)
        check.position = CGPoint(x: bounds.midX, y: bounds.midY)
        CATransaction.commit()
    }

    /// A layer added by hand stays blurry on a Retina screen unless it's told the scale.
    override func viewDidChangeBackingProperties() {
        super.viewDidChangeBackingProperties()
        check.contentsScale = window?.backingScaleFactor ?? 2
    }

    private func drawIn() {
        layer?.removeAnimation(forKey: "fade")
        let stroke = CABasicAnimation(keyPath: "strokeEnd")
        stroke.fromValue = 0
        stroke.duration = 0.35
        stroke.timingFunction = CAMediaTimingFunction(name: .easeInEaseOut)
        check.add(stroke, forKey: "stroke")
        let pop = CAKeyframeAnimation(keyPath: "transform.scale")
        pop.values = [0.8, 1, 1.35, 1]
        pop.keyTimes = [0, 0.5, 0.7, 1]
        pop.duration = 0.6
        pop.timingFunctions = Array(repeating: CAMediaTimingFunction(name: .easeInEaseOut), count: 3)
        check.add(pop, forKey: "pop")
    }

    private func fadeOut(from opacity: Float) {
        let fade = CABasicAnimation(keyPath: "opacity")
        fade.fromValue = opacity
        fade.duration = 0.22
        layer?.add(fade, forKey: "fade")
    }
}
