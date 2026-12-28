import AppKit

/// The panel behind the gear. It only shows values and reports changes; `NotesController` keeps them.
final class SettingsView: PanelView {
    struct Values: Equatable {
        var opensAtLogin: Bool
        var staysOnTop: Bool
        /// Nil while it follows the Mac.
        var theme: ThemeChoice?
        var fontSize: CGFloat
        var noteColor: NoteColor
        var isCheckingForUpdates: Bool
    }

    var onOpensAtLogin: ((Bool) -> Void)?
    var onStaysOnTop: ((Bool) -> Void)?
    var onTheme: ((ThemeChoice) -> Void)?
    var onFontSize: ((CGFloat) -> Void)?
    var onNoteColor: ((NoteColor) -> Void)?
    var onShowInFinder: (() -> Void)?
    var onCheckForUpdates: (() -> Void)?

    var values: Values { didSet { showValues() } }

    let loginSwitch = NSSwitch()
    let onTopSwitch = NSSwitch()
    let themeControl = NSSegmentedControl(
        labels: ThemeChoice.allCases.map(\.name), trackingMode: .selectOne, target: nil, action: #selector(themePicked))
    let fontSizeStepper = NSStepper()
    let swatches = NoteColor.allCases.map { SwatchButton(noteColor: $0) }
    let updateButton = NSButton(title: "Check for Updates", target: nil, action: #selector(checkForUpdates))
    private let fontSizeLabel = NSTextField(labelWithString: "")
    private let grid: NSGridView

    private static let margin: CGFloat = 16

    init(values: Values) {
        self.values = values
        let fontSizeRow = NSStackView(views: [fontSizeLabel, fontSizeStepper])
        fontSizeRow.spacing = 6
        let colorRow = NSStackView(views: swatches)
        colorRow.spacing = 2
        let finderButton = NSButton(title: "Show in Finder", target: nil, action: #selector(showInFinder))
        grid = NSGridView(views: [
            [Self.label("Open at login"), loginSwitch],
            [Self.label("Keep on top"), onTopSwitch],
            [Self.label("Theme"), themeControl],
            [Self.label("Text size"), fontSizeRow],
            [Self.label("This note's color"), colorRow],
            [Self.label("Notes folder"), finderButton],
            [Self.label("Version \(Updates.currentVersion)"), updateButton],
        ])
        super.init(placement: .trailing, maxWidth: 360)

        loginSwitch.controlSize = .small
        loginSwitch.target = self
        loginSwitch.action = #selector(loginSwitched)
        loginSwitch.setAccessibilityLabel("Open at login")

        onTopSwitch.controlSize = .small
        onTopSwitch.target = self
        onTopSwitch.action = #selector(onTopSwitched)
        onTopSwitch.setAccessibilityLabel("Keep on top")

        themeControl.controlSize = .small
        themeControl.font = .systemFont(ofSize: NSFont.smallSystemFontSize)
        themeControl.target = self
        themeControl.setAccessibilityLabel("Theme")

        fontSizeLabel.font = Theme.font(size: 13)
        fontSizeLabel.textColor = Theme.dimText
        fontSizeStepper.minValue = EditorView.fontSizes.lowerBound
        fontSizeStepper.maxValue = EditorView.fontSizes.upperBound
        fontSizeStepper.valueWraps = false
        fontSizeStepper.controlSize = .small
        fontSizeStepper.target = self
        fontSizeStepper.action = #selector(fontSizeStepped)
        fontSizeStepper.setAccessibilityLabel("Text size")

        for swatch in swatches {
            swatch.target = self
            swatch.action = #selector(swatchPressed)
        }
        for button in [finderButton, updateButton] {
            button.target = self
            button.controlSize = .small
            button.font = .systemFont(ofSize: NSFont.smallSystemFontSize)
        }

        grid.column(at: 1).xPlacement = .trailing
        grid.rowAlignment = .none
        for row in 0..<grid.numberOfRows {
            grid.row(at: row).height = 24
            grid.row(at: row).yPlacement = .center
        }
        grid.rowSpacing = 8
        grid.translatesAutoresizingMaskIntoConstraints = false
        addSubview(grid)
        NSLayoutConstraint.activate([
            grid.leadingAnchor.constraint(equalTo: leadingAnchor, constant: Self.margin),
            grid.trailingAnchor.constraint(equalTo: trailingAnchor, constant: -Self.margin),
            grid.topAnchor.constraint(equalTo: topAnchor, constant: Self.margin),
        ])
        setAccessibilityRole(.group)
        setAccessibilityLabel("Settings")
        showValues()
    }

    override var preferredHeight: CGFloat { grid.fittingSize.height + Self.margin * 2 }

    // Holds the keyboard while it's open, so that typing doesn't change the note behind it.
    override var acceptsFirstResponder: Bool { true }

    override func keyDown(with event: NSEvent) { interpretKeyEvents([event]) }

    override func insertTab(_ sender: Any?) { window?.selectNextKeyView(sender) }

    override func insertBacktab(_ sender: Any?) { window?.selectPreviousKeyView(sender) }

    /// The theme shown is the Mac's until someone picks one.
    override func viewDidChangeEffectiveAppearance() {
        super.viewDidChangeEffectiveAppearance()
        showValues()
    }

    private func showValues() {
        loginSwitch.state = values.opensAtLogin ? .on : .off
        onTopSwitch.state = values.staysOnTop ? .on : .off
        let isDark = effectiveAppearance.bestMatch(from: [.aqua, .darkAqua]) == .darkAqua
        themeControl.selectedSegment = ThemeChoice.allCases.firstIndex(of: values.theme ?? (isDark ? .dark : .light))!
        updateButton.isEnabled = !values.isCheckingForUpdates
        fontSizeLabel.stringValue = "\(Int(values.fontSize)) pt"
        fontSizeStepper.doubleValue = values.fontSize
        for swatch in swatches {
            swatch.isChosen = swatch.noteColor == values.noteColor
            swatch.isMidnight = values.theme == .midnight
        }
    }

    private static func label(_ text: String) -> NSTextField {
        let label = NSTextField(labelWithString: text)
        label.font = Theme.font(size: 13)
        label.textColor = Theme.text
        return label
    }

    @objc private func loginSwitched() { onOpensAtLogin?(loginSwitch.state == .on) }
    @objc private func onTopSwitched() { onStaysOnTop?(onTopSwitch.state == .on) }
    @objc private func themePicked() { onTheme?(ThemeChoice.allCases[themeControl.selectedSegment]) }
    @objc private func fontSizeStepped() { onFontSize?(fontSizeStepper.doubleValue) }
    @objc private func swatchPressed(_ swatch: SwatchButton) { onNoteColor?(swatch.noteColor) }
    @objc private func showInFinder() { onShowInFinder?() }
    @objc private func checkForUpdates() { onCheckForUpdates?() }
}

/// A dot of one of the note colors, with a ring around it when it's the note's own.
final class SwatchButton: NSButton {
    let noteColor: NoteColor
    var isChosen = false {
        didSet {
            needsDisplay = true
            setAccessibilityValue(isChosen ? 1 : 0)
        }
    }

    var isMidnight = false { didSet { needsDisplay = true } }

    init(noteColor: NoteColor) {
        self.noteColor = noteColor
        super.init(frame: .zero)
        title = ""
        isBordered = false
        toolTip = noteColor.name
        setAccessibilityRole(.radioButton)
        setAccessibilityLabel(noteColor.name)
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) { fatalError("Not used") }

    override var intrinsicContentSize: NSSize { NSSize(width: 22, height: 22) }

    override func draw(_ dirtyRect: NSRect) {
        noteColor.frame(isMidnight: isMidnight).setFill()
        NSBezierPath(ovalIn: bounds.insetBy(dx: 4, dy: 4)).fill()
        // Nearly the same color as the panel, so it needs an edge.
        if noteColor == .editor {
            Theme.dimText.setStroke()
            NSBezierPath(ovalIn: bounds.insetBy(dx: 4.5, dy: 4.5)).stroke()
        }
        if isChosen {
            Theme.text.setStroke()
            let ring = NSBezierPath(ovalIn: bounds.insetBy(dx: 1.5, dy: 1.5))
            ring.lineWidth = 1.5
            ring.stroke()
        }
    }

    override func drawFocusRingMask() { NSBezierPath(ovalIn: bounds).fill() }
    override var focusRingMaskBounds: NSRect { bounds }
}
