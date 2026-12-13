import AVFoundation
import AppKit
import ApplicationServices
import ArgumentParser

/// A double-click has no Terminal for the doctor's instructions. Only a direct
/// app launch may open setup. Explicit commands and the login worker stay quiet.
enum FinderSetup {
    static func shouldGuide(isApp: Bool, hasTerminal: Bool, arguments: [String]) -> Bool {
        isApp && !hasTerminal && arguments.allSatisfy { $0.hasPrefix("-psn_") }
    }

    static func allowsFinderUpdates(guided: Bool, supervised: Bool,
                                    home: URL = FileManager.default.homeDirectoryForCurrentUser) -> Bool {
        guard guided, !supervised else { return false }
        let agent = home.appendingPathComponent("Library/LaunchAgents")
            .appendingPathComponent(ParrotLoginService.bundleIdentifier + ".plist")
        do {
            _ = try FileManager.default.attributesOfItem(atPath: agent.path)
            return false
        } catch CocoaError.fileReadNoSuchFile {
            return true
        } catch {
            return false
        }
    }

    enum Step: Equatable {
        case accessibility, requestMicrophone, microphoneSettings, microphoneUnavailable
        case globe, confirmGlobe, hotkey, ready
    }

    static func nextStep(
        trusted: Bool, audio: AVAuthorizationStatus,
        globe: @autoclosure () -> CheckStatus, hotkey: @autoclosure () -> CheckStatus,
        confirmedGlobe: Bool = false
    ) -> Step {
        guard trusted else { return .accessibility }
        switch audio {
        case .notDetermined: return .requestMicrophone
        case .denied: return .microphoneSettings
        case .restricted: return .microphoneUnavailable
        case .authorized: break
        @unknown default: return .microphoneUnavailable
        }
        switch globe() {
        case .fail: return .globe
        case .warn where !confirmedGlobe: return .confirmGlobe
        case .ok, .warn: break
        }
        if case .fail = hotkey() { return .hotkey }
        return .ready
    }

    @MainActor static func prepare() throws {
        let app = NSApplication.shared
        app.setActivationPolicy(.accessory)
        app.finishLaunching()
        app.activate()
        do {
            _ = try ParrotLoginService.resolveApplicationPath()
        } catch {
            let detail: String
            if case ParrotLoginService.ApplicationPathError.unsupportedBundle = error {
                detail = "Drag Parrot into Applications in Finder, then open it there. If you already have a copy, open that one."
            } else {
                detail = "Check for another copy of Parrot in your Applications folders. Use the original copy or check the installation guide."
            }
            try stop("Check where Parrot is installed", detail)
        }

        // A manual check only covers an unreadable setting on this launch.
        // A known conflict always blocks, even after confirmation.
        var confirmedGlobe = false
        while true {
            let step = nextStep(
                trusted: AXIsProcessTrusted(),
                audio: AVCaptureDevice.authorizationStatus(for: .audio),
                globe: DoctorReport.checkFnKeyMapping().status,
                hotkey: DoctorReport.checkHotkeyTap().status,
                confirmedGlobe: confirmedGlobe
            )
            switch step {
            case .accessibility:
                try settings(
                    "Let Parrot type for you",
                    "Open Privacy & Security > Accessibility. Turn on Parrot so it can type at your cursor. If it's missing, click + and choose Parrot in Applications. If it already looks on, quit and reopen Parrot after granting access.",
                    pane: "com.apple.preference.security?Privacy_Accessibility")
            case .requestMicrophone:
                try wait("Allow microphone access", "Parrot records only between shortcut presses. Parrot transcribes on this Mac.") { finish in
                    AVCaptureDevice.requestAccess(for: .audio) { _ in finish(.success(())) }
                }
            case .microphoneSettings:
                try settings(
                    "Turn on the microphone",
                    "In Privacy & Security, open Microphone and turn on Parrot.",
                    pane: "com.apple.preference.security?Privacy_Microphone")
            case .microphoneUnavailable:
                try stop("Microphone access is restricted", "Check your Mac's restrictions or ask your administrator for access.")
            case .confirmGlobe:
                confirmedGlobe = try settings(
                    "Check the Globe key",
                    "Parrot cannot read this setting. In System Settings > Keyboard, check that Press Globe key to is set to Do Nothing.",
                    pane: "com.apple.Keyboard-Settings.extension", confirm: true)
            case .globe:
                confirmedGlobe = false
                try settings(
                    "Free up the Globe key",
                    "In Keyboard, set Press Globe key to Do Nothing. This replaces its current action so you can use Control + Fn to dictate.",
                    pane: "com.apple.Keyboard-Settings.extension")
            case .hotkey:
                try stop("Parrot cannot use the shortcut yet", "Check Accessibility for Parrot in System Settings, then reopen Parrot.")
            case .ready: return
            }
        }
    }

    @MainActor @discardableResult
    private static func settings(_ title: String, _ detail: String, pane: String, confirm: Bool = false) throws -> Bool {
        let alert = NSAlert()
        alert.messageText = title
        let action = confirm ? "I Checked" : "Check Again"
        alert.informativeText = detail + " Return here and click \(action)."
        alert.addButton(withTitle: "Open Settings")
        alert.addButton(withTitle: action)
        alert.addButton(withTitle: "Quit").keyEquivalent = "\u{1b}"
        switch alert.runModal() {
        case .alertFirstButtonReturn:
            guard let url = URL(string: "x-apple.systempreferences:" + pane),
                NSWorkspace.shared.open(url)
            else {
                try stop("Open System Settings manually", detail + " Then reopen Parrot.")
            }
            return false
        case .alertSecondButtonReturn: return confirm
        default: throw ExitCode.success
        }
    }

    @MainActor static func stop(_ title: String, _ detail: String) throws -> Never {
        let alert = NSAlert()
        alert.messageText = title
        alert.informativeText = detail
        alert.addButton(withTitle: "Quit").keyEquivalent = "\u{1b}"
        alert.runModal()
        throw ExitCode.failure
    }

    /// Keep AppKit responsive while the first model downloads. The timer runs
    /// only in this modal session, so late callbacks cannot close a later alert.
    @MainActor static func wait(
        _ title: String, _ detail: String,
        start: (@escaping @Sendable (Result<Void, Error>) -> Void) -> Void
    ) throws {
        let result = AsyncResultBox()
        let alert = NSAlert()
        alert.messageText = title
        alert.informativeText = detail
        alert.addButton(withTitle: "Quit").keyEquivalent = "\u{1b}"
        let timer = Timer(timeInterval: 0.1, repeats: true) { _ in
            if result.load() != nil {
                MainActor.assumeIsolated { NSApp.stopModal(withCode: .stop) }
            }
        }
        RunLoop.current.add(timer, forMode: .modalPanel)
        defer { timer.invalidate() }
        start { result.store($0) }
        guard alert.runModal() == .stop, let outcome = result.load() else { throw ExitCode.success }
        try outcome.get()
    }
}

/// Sparkle can skip its postponement hook when resuming an earlier installation.
/// Check again at the actual termination boundary, including an ordinary Finder quit.
@MainActor
final class FinderQuitGuard: NSObject, NSApplicationDelegate {
    var hasAudio: () -> Bool = { false }
    var hasDraft: () -> Bool = { false }
    var onBlocked: () -> Void = {}

    var reason: String? {
        if hasAudio() { return "Finish dictating before updating" }
        if hasDraft() { return "Save or cancel Studio edits first" }
        return nil
    }

    func applicationShouldTerminate(_ sender: NSApplication) -> NSApplication.TerminateReply {
        guard reason != nil else { return .terminateNow }
        onBlocked()
        return .terminateCancel
    }
}
