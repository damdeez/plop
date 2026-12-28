import AppKit

/// Starts and stops macOS dictation, which types what it hears at the cursor.
///
/// It chooses Edit > Start Dictation…, an item AppKit adds by itself. AppKit doesn't declare the item's command
/// or the notifications below, so they might not be there in every version of macOS. Without the command there's
/// no button. Without the notifications the button works but always shows a microphone.
@MainActor
final class Dictation {
    static let command = Selector(("startDictation:"))
    private static let stopCommand = Selector(("stopDictation:"))
    static let didStart = Notification.Name("_NSTextInputContextDictationDidStartNotification")
    static let didEnd = Notification.Name("_NSTextInputContextDictationDidEndNotification")

    static var isAvailable: Bool { NSApplication.shared.responds(to: command) }

    var onChange: ((_ isListening: Bool) -> Void)?
    var toggle: @MainActor () -> Void = Dictation.chooseMenuItem

    /// Follows macOS, since dictation can also be started from the menu, and stops by itself or with Escape.
    private(set) var isListening = false {
        didSet { if isListening != oldValue { onChange?(isListening) } }
    }

    init() {
        for (name, isListening) in [(Self.didStart, true), (Self.didEnd, false)] {
            NotificationCenter.default.addObserver(forName: name, object: nil, queue: .main) { [weak self] _ in
                MainActor.assumeIsolated { self?.isListening = isListening }
            }
        }
    }

    /// Whether the command starts or stops depends on what the item last said, not on which command is sent.
    /// That's only looked up when the menu is about to open, so it has to be updated here first.
    static func chooseMenuItem() {
        let menus = NSApp.mainMenu?.items.compactMap(\.submenu) ?? []
        for menu in menus {
            guard let item = menu.items.first(where: { $0.action == command || $0.action == stopCommand }) else {
                continue
            }
            menu.update()
            if let action = item.action { NSApp.sendAction(action, to: item.target, from: item) }
            return
        }
    }
}
