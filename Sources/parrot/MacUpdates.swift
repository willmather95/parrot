#if BUNDLED_UPDATES
import AppKit
import Sparkle

/// Linked only into distribution apps. The CLI and previews never start Sparkle.
@MainActor
final class MacUpdates: NSObject, SPUUpdaterDelegate, @preconcurrency SPUStandardUserDriverDelegate {
    private lazy var controller = SPUStandardUpdaterController(
        startingUpdater: false, updaterDelegate: self, userDriverDelegate: self
    )
    private let check = NSMenuItem(title: "Check for Updates…", action: #selector(checkNow), keyEquivalent: "")
    private let automatic = NSMenuItem(title: "Check Automatically", action: #selector(toggleChecks), keyEquivalent: "")
    private var pendingTitle: String?
    private var blockedReason: () -> String? = { nil }
    private var busy: Bool { blockedReason() != nil }
    private(set) var restarting = false
    private var deferred: (() -> Void)?

    func attach(to menu: NSMenu, blockedReason: @escaping () -> String?) {
        self.blockedReason = blockedReason
        check.target = self
        automatic.target = self
        menu.addItem(check)
        menu.addItem(automatic)
        menu.addItem(.separator())
        controller.startUpdater()
        refresh()
    }

    func refresh() {
        check.title = blockedReason() ?? pendingTitle ?? "Check for Updates…"
        check.isEnabled = !restarting && deferred == nil && !busy && controller.updater.canCheckForUpdates
        automatic.state = controller.updater.automaticallyChecksForUpdates ? .on : .off
    }

    @objc private func checkNow() {
        guard !busy, !restarting, deferred == nil else { return }
        NSApp.activate()
        controller.checkForUpdates(nil)
    }

    @objc private func toggleChecks() {
        controller.updater.automaticallyChecksForUpdates.toggle()
        refresh()
    }

    // A background check must never steal focus from another app.
    var supportsGentleScheduledUpdateReminders: Bool { true }
    func standardUserDriverShouldHandleShowingScheduledUpdate(
        _ update: SUAppcastItem, andInImmediateFocus immediateFocus: Bool
    ) -> Bool { false }

    func standardUserDriverWillHandleShowingUpdate(
        _ handleShowingUpdate: Bool, forUpdate update: SUAppcastItem, state: SPUUserUpdateState
    ) {
        if !state.userInitiated {
            pendingTitle = "Update to \(update.displayVersionString)…"
            refresh()
        }
    }

    func standardUserDriverWillFinishUpdateSession() {
        pendingTitle = nil
        refresh()
    }

    func updater(_ updater: SPUUpdater, didAbortWithError error: Error) {
        cancelRestart()
    }

    func cancelRestart() {
        restarting = false
        deferred = nil
        refresh()
    }

    // A user can start another recording between opening the prompt and installing.
    func updater(_ updater: SPUUpdater, shouldPostponeRelaunchForUpdate item: SUAppcastItem,
                 untilInvokingBlock installHandler: @escaping () -> Void) -> Bool {
        guard busy else { restarting = true; return false }
        deferred = installHandler
        waitForIdle()
        return true
    }

    private func waitForIdle() {
        guard let install = deferred else { return }
        if busy {
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.5) { [weak self] in self?.waitForIdle() }
        } else {
            deferred = nil
            restarting = true
            install()
        }
    }
}
#endif
