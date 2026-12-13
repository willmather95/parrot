import AppKit
import SwiftUI

/// Status bar item in the top-right of the menu bar. Shows recording state at
/// a glance and provides the only persistent control surface for the daemon
/// (since we run as `.accessory` - no dock icon, no main window).
@MainActor
final class MenuBarController: NSObject, NSMenuDelegate {
    #if BUNDLED_UPDATES
    private var updates: MacUpdates?
    private let quitGuard = FinderQuitGuard()
    #endif

    var installingUpdate: Bool {
        #if BUNDLED_UPDATES
        return updates?.restarting == true
        #else
        return false
        #endif
    }

    func menuNeedsUpdate(_ menu: NSMenu) {
        #if BUNDLED_UPDATES
        updates?.refresh()
        #endif
    }

    private let statusItem: NSStatusItem
    private let stateLabel: NSMenuItem
    private let dictationItem: NSMenuItem
    private(set) var dictationEnabled = true
    private var activity: StudioRunState = .ready
    private var onDictationChanged: (@MainActor (Bool) -> Void)?
    private let modelID: String
    private let onQuit: @MainActor () -> Void
    private let studioModel: StudioModel
    private var studioWindow: StudioWindow?
    private var previouslyActiveApplication: NSRunningApplication?

    init(
        modelID: String,
        finderUpdates: Bool = false,
        hasPendingAudio: @escaping () -> Bool = { false },
        onQuit: @escaping @MainActor () -> Void = { NSApp.terminate(nil) }
    ) {
        self.modelID = modelID
        self.onQuit = onQuit
        self.studioModel = StudioModel(modelID: modelID)
        statusItem = NSStatusBar.system.statusItem(withLength: NSStatusItem.variableLength)

        let menu = NSMenu()
        menu.autoenablesItems = false

        stateLabel = NSMenuItem(
            title: "Ready · Control + Fn/Globe to record",
            action: nil,
            keyEquivalent: ""
        )
        stateLabel.isEnabled = false
        menu.addItem(stateLabel)

        dictationItem = NSMenuItem(title: "Dictation", action: #selector(toggleDictationClicked), keyEquivalent: "")
        super.init()
        dictationItem.target = self
        dictationItem.state = .on
        menu.addItem(dictationItem)

        menu.addItem(.separator())

        let studio = NSMenuItem(
            title: "Open Parrot Studio…",
            action: #selector(openStudioClicked),
            keyEquivalent: ","
        )
        studio.keyEquivalentModifierMask = .command
        studio.target = self
        menu.addItem(studio)

        menu.addItem(.separator())

        #if BUNDLED_UPDATES
        // Sparkle relaunches via Finder. A supervised CLI session must keep its login token.
        if finderUpdates && NSApp.delegate == nil {
            let updater = MacUpdates()
            updates = updater
            menu.delegate = self
            quitGuard.hasAudio = hasPendingAudio
            quitGuard.hasDraft = { [weak self] in self?.studioModel.drafts.isEmpty == false }
            quitGuard.onBlocked = { [weak updater, weak self] in
                updater?.cancelRestart()
                if !hasPendingAudio() { self?.openStudioClicked() }
                NSSound.beep()
            }
            NSApp.delegate = quitGuard
            updater.attach(to: menu) { [weak quitGuard] in quitGuard?.reason }
        }
        #endif

        let quit = NSMenuItem(
            title: "Quit parrot",
            action: #selector(quitClicked),
            keyEquivalent: "q"
        )
        quit.target = self
        menu.addItem(quit)

        statusItem.menu = menu
        configureButton(recording: false)
    }

    var isReady: Bool {
        guard let window = statusItem.button?.window else { return false }
        return window.windowNumber > 0 && window.screen != nil
    }

    func setRecording(_ recording: Bool) {
        activity = recording ? .recording : .ready
        studioModel.setState(!recording && !dictationEnabled ? .paused : activity)
        stateLabel.title = recording
            ? "● recording · press control + fn/globe to stop"
            : dictationEnabled ? "Ready · Control + Fn/Globe to record" : "Dictation paused"
        configureButton(recording: recording)
    }

    func setTranscribing(_ message: String = "transcribing…") {
        activity = .transcribing
        studioModel.setState(.transcribing)
        stateLabel.title = message
        guard let button = statusItem.button else { return }
        button.image = ParrotBrand.recordingMark
        button.alphaValue = 1
        button.setAccessibilityLabel("Parrot transcribing")
        button.toolTip = "Parrot is transcribing on this Mac"
    }

    func setCaptureError(_ message: String) {
        activity = .error(message)
        studioModel.setState(activity)
        stateLabel.title = message
        guard let button = statusItem.button else { return }
        let image = NSImage(
            systemSymbolName: "mic.slash",
            accessibilityDescription: "Parrot microphone unavailable"
        )
        image?.isTemplate = true
        button.image = image
        button.setAccessibilityLabel("Parrot needs attention")
        button.toolTip = message
    }

    /// Install the app-owned local preference store. The UI never reads settings directly.
    func configurePreferences(
        load: @escaping () throws -> DictationPreferences,
        save: @escaping (DictationPreferences) throws -> Void
    ) {
        studioModel.configurePreferences(load: load, save: save)
    }

    /// Optional elapsed time supplied by the capture lifecycle, never inferred by the UI.
    func setElapsedSeconds(_ seconds: TimeInterval?) {
        studioModel.elapsedSeconds = seconds
    }

    /// Real audio level from the capture pipeline. Safe to call from any thread.
    nonisolated func pushLevel(_ level: Float) {
        Task { @MainActor in
            self.studioModel.pushLevel(level)
        }
    }

    private func configureButton(recording: Bool) {
        guard let button = statusItem.button else { return }
        button.image = recording ? ParrotBrand.recordingMark : ParrotBrand.mark
        button.alphaValue = dictationEnabled ? 1 : 0.5
        button.setAccessibilityLabel(recording ? "Parrot recording" : dictationEnabled ? "Parrot ready" : "Parrot paused")
        button.toolTip = recording
            ? "Parrot is recording · press Control + Fn/Globe to stop"
            : dictationEnabled ? "Parrot dictation · press Control + Fn/Globe to record" : "Parrot dictation paused"
    }

    func configureDictationToggle(_ onChange: @escaping @MainActor (Bool) -> Void) {
        onDictationChanged = onChange
    }

    @objc func toggleDictationClicked() {
        guard let onDictationChanged else { return }
        dictationEnabled.toggle()
        dictationItem.state = dictationEnabled ? .on : .off
        // Gate capture first. The callback may move a recording to transcribing.
        onDictationChanged(dictationEnabled)
        if activity == .ready { setRecording(false) }
    }

    @objc private func quitClicked() {
        onQuit()
    }

    @objc private func openStudioClicked() {
        if studioWindow?.isVisible != true {
            previouslyActiveApplication = NSWorkspace.shared.frontmostApplication
        }
        studioModel.reloadPreferences()
        if studioWindow == nil {
            let window = StudioWindow(
                contentRect: NSRect(x: 0, y: 0, width: 790, height: 580),
                styleMask: [.titled, .closable, .miniaturizable, .resizable],
                backing: .buffered,
                defer: false
            )
            window.title = "Parrot Studio"
            window.minSize = NSSize(width: 540, height: 430)
            window.center()
            window.isReleasedWhenClosed = false
            window.onClose = { [weak self] in
                guard let self,
                      let previous = self.previouslyActiveApplication,
                      previous.processIdentifier != NSRunningApplication.current.processIdentifier
                else { return }
                previous.activate(options: [])
            }
            window.contentView = NSHostingView(rootView: StudioView(model: studioModel))
            studioWindow = window
        }
        studioWindow?.makeKeyAndOrderFront(nil)
        NSApp.activate(ignoringOtherApps: true)
    }
}

/// Escape closes the accessory app's Studio without terminating dictation.
final class StudioWindow: NSWindow {
    var onClose: (() -> Void)?

    override func cancelOperation(_ sender: Any?) {
        performClose(sender)
    }

    override func close() {
        super.close()
        onClose?()
    }
}
