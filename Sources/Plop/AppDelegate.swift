import AppKit

@MainActor
final class AppDelegate: NSObject, NSApplicationDelegate {
    /// Nil only until the notes folder has been opened.
    private var controller: NotesController?
    private var terminationSignal: DispatchSourceSignal?

    func applicationDidFinishLaunching(_ notification: Notification) {
        let directory = NoteStore.defaultDirectory
        let controller: NotesController
        do {
            controller = NotesController(store: try NoteStore(directory: directory))
        } catch {
            let alert = NSAlert()
            alert.alertStyle = .critical
            alert.messageText = "Plop can't open its notes folder"
            alert.informativeText = "\(directory.path)\n\n\(error.localizedDescription)"
            alert.addButton(withTitle: "Quit")
            alert.runModal()
            NSApp.terminate(nil)
            return
        }
        self.controller = controller
        NSApp.mainMenu = MainMenu.make(for: controller)
        controller.showWindow()
        controller.scrollToCursor()
        NSApp.activate()

        // Being asked to stop from a terminal or script counts as quitting, so it saves too.
        signal(SIGTERM, SIG_IGN)
        terminationSignal = DispatchSource.makeSignalSource(signal: SIGTERM, queue: .main)
        terminationSignal?.setEventHandler { MainActor.assumeIsolated { NSApp.terminate(nil) } }
        terminationSignal?.resume()
    }

    func applicationDidBecomeActive(_ notification: Notification) {
        controller?.reloadFromDisk()
        controller?.refreshSettings()
    }

    func applicationShouldTerminateAfterLastWindowClosed(_ sender: NSApplication) -> Bool { true }

    func applicationShouldTerminate(_ sender: NSApplication) -> NSApplication.TerminateReply {
        guard let controller, !controller.prepareToQuit() else { return .terminateNow }
        // Closing the window is what quits the app, so bring it back.
        controller.showWindow()
        return .terminateCancel
    }

    func applicationSupportsSecureRestorableState(_ app: NSApplication) -> Bool { true }
}
