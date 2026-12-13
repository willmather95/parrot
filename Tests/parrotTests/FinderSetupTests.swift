import AVFoundation
import Testing

@testable import parrot

@Test func automaticSetupIsLimitedToDirectAppLaunch() {
    #expect(FinderSetup.shouldGuide(isApp: true, hasTerminal: false, arguments: []))
    #expect(FinderSetup.shouldGuide(isApp: true, hasTerminal: false, arguments: ["-psn_0_42"]))
    #expect(!FinderSetup.shouldGuide(isApp: false, hasTerminal: false, arguments: []))
    #expect(!FinderSetup.shouldGuide(isApp: true, hasTerminal: true, arguments: []))
    for args in [["run", "--skip-doctor", "--login-quit-token", "test"], ["setup"], ["doctor"], ["-psn_0_42", "run"]] {
        #expect(!FinderSetup.shouldGuide(isApp: true, hasTerminal: false, arguments: args))
    }
}

@Test func guidedLaunchRechecksEachPrerequisite() {
    func step(
        _ trusted: Bool, _ audio: AVAuthorizationStatus, _ globe: CheckStatus = .ok,
        _ hotkey: CheckStatus = .ok
    ) -> FinderSetup.Step {
        FinderSetup.nextStep(trusted: trusted, audio: audio, globe: globe, hotkey: hotkey)
    }
    #expect(step(false, .notDetermined, .fail("busy"), .fail("untrusted")) == .accessibility)
    #expect(step(true, .notDetermined) == .requestMicrophone)
    #expect(step(true, .denied) == .microphoneSettings)
    #expect(step(true, .restricted) == .microphoneUnavailable)
    #expect(step(true, .authorized, .fail("busy")) == .globe)
    #expect(step(true, .authorized, .ok, .fail("unavailable")) == .hotkey)
    #expect(step(true, .authorized, .warn("unset")) == .confirmGlobe)
    #expect(step(true, .authorized) == .ready)
}

@Test func guidedLaunchDoesNotProbeKeyboardUntilPermissionsAreGranted() {
    var probes = 0
    func probe() -> CheckStatus {
        probes += 1
        return .ok
    }
    let missing = FinderSetup.nextStep(trusted: false, audio: .notDetermined, globe: probe(), hotkey: probe())
    #expect(missing == .accessibility)
    #expect(probes == 0)
    let pending = FinderSetup.nextStep(trusted: true, audio: .notDetermined, globe: probe(), hotkey: probe())
    #expect(pending == .requestMicrophone)
    #expect(probes == 0)
    let granted = FinderSetup.nextStep(trusted: true, audio: .authorized, globe: probe(), hotkey: probe())
    #expect(granted == .ready)
    #expect(probes == 2)
}

@Test func unreadableGlobeRequiresAManualCheckAndCannotOverrideKnownFailures() {
    func step(_ globe: CheckStatus, confirmed: Bool, hotkey: CheckStatus = .ok) -> FinderSetup.Step {
        FinderSetup.nextStep(trusted: true, audio: .authorized, globe: globe, hotkey: hotkey, confirmedGlobe: confirmed)
    }
    #expect(step(.warn("unknown"), confirmed: false) == .confirmGlobe)
    #expect(step(.warn("unknown"), confirmed: true) == .ready)
    #expect(step(.fail("emoji"), confirmed: true) == .globe)
    #expect(step(.warn("unknown"), confirmed: true, hotkey: .fail("no tap")) == .hotkey)
    #expect(step(.ok, confirmed: false) == .ready)
}
