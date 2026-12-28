import AppKit

/// Something that drops down from the title bar, over the sheet. Escape or a click outside closes it.
class PanelView: NSView {
    enum Placement { case center, trailing }

    var onClose: (() -> Void)?

    let placement: Placement
    let maxWidth: CGFloat
    /// How tall it would like to be. It gets less when the window is small.
    var preferredHeight: CGFloat { 0 }

    init(placement: Placement, maxWidth: CGFloat) {
        self.placement = placement
        self.maxWidth = maxWidth
        super.init(frame: .zero)
        wantsLayer = true
        shadow = NSShadow()
        layer?.cornerRadius = 10
        layer?.borderWidth = 1
        layer?.shadowOpacity = 0.35
        layer?.shadowRadius = 18
        layer?.shadowOffset = CGSize(width: 0, height: -8)
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) { fatalError("Not used") }

    override var isFlipped: Bool { true }
    override var wantsUpdateLayer: Bool { true }

    override func updateLayer() {
        layer?.backgroundColor = Theme.panel.cgColor
        layer?.borderColor = Theme.panelEdge.cgColor
    }

    /// Takes the keyboard, once the panel is in the window.
    func focus() { window?.makeFirstResponder(self) }

    override func cancelOperation(_ sender: Any?) { onClose?() }
}
