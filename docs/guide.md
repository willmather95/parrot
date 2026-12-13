# Parrot setup and reference

[Quick start](../README.md)

## Windows: optional installation and updates

Portable use is enough. To install into `%LOCALAPPDATA%\Programs\Parrot`, close Parrot, open PowerShell **in the extracted folder containing Parrot.exe and Install.ps1**, and run:

```powershell
powershell.exe -NoProfile -File .\Install.ps1
```

This optional installer requests no administrator rights. For an update, download and extract the new package, quit Parrot, and run the new package's installer. It verifies files and supports rollback. Do not change execution policy or run as administrator if company policy blocks the script.

## Windows: troubleshooting

- **"bash is not recognized":** you used the Mac command. Use the [Windows quick start](../README.md#windows-download-and-open).
- **Missing model or DLL:** extract the whole package and keep its files together. Do not launch the executable inside a ZIP or copy only Parrot.exe.
- **Microphone unavailable:** check Windows microphone access for desktop apps and your default input device.
- **Nothing pasted:** wait for the copied status, then press Ctrl+V yourself.
- **Transcription stalls while cancelling:** quit and reopen Parrot. Cancellation prevents delivery but cannot interrupt the current native inference call.

For a diagnostic, run this from the extracted app folder in PowerShell:

```powershell
.\Parrot.exe --doctor
```

Doctor checks initialization, not successful live dictation. See the [Windows guide](../windows/README.md) and [measured quality checks](../docs/windows-transcription-quality.md) for details.

## macOS: install

For a new Mac installation, [download the ZIP and open Parrot in Applications](../README.md#macos-install). The optional Terminal installer below starts Parrot at login. It runs downloaded code. [Read the script](../scripts/install.sh) and continue only if you trust it.

Open Terminal: press Command-Space, type Terminal, and press Return. Then paste this entire line and press Return:

```sh
curl -fsSL https://github.com/willmather95/parrot/releases/latest/download/install.sh | bash
```

To update, run the same line again. Your permissions and settings carry over, except that the installer sets the Globe key back to "Do Nothing" each time it runs (see below). If you used the per-user `--user` install described further down, update with this line instead:

```sh
curl -fsSL https://github.com/willmather95/parrot/releases/latest/download/install.sh | bash -s -- --user
```

Parrot is an open-source beta, and its Mac app is not notarized by Apple. If you download the app in a browser, macOS warns that it can't check Parrot for malware and won't open it. Run the installer only if you trust the project. It checks the archive and app identity and can remove the quarantine flag. You can [read the installer](../scripts/install.sh) before you run it.

The installer walks you through the two macOS permission prompts, downloads the local speech model, verifies your microphone, and starts Parrot automatically whenever you log in.

Parrot runs one private local inference before it reports ready. A cold launch can therefore take longer, but the one-time Core ML initialization cost is paid before your first dictation instead of after you stop speaking. The warmup uses generated synthetic audio, plays nothing, and retains no transcript.

At login, a crash-aware supervisor opens Parrot as the signed app through macOS Launch Services. That keeps its menu-bar bird and bottom-of-screen listening pill attached to the active desktop instead of stranding them on the desktop that happened to exist during startup. A deliberate menu-bar Quit stays quit; a crash or fatal hotkey failure is restarted automatically.

It also sets the Globe key to "Do Nothing" so macOS does not intercept Parrot's shortcut. You can change that later in System Settings > Keyboard.

**Requires:** macOS 14 or newer on an Apple Silicon Mac (M1 or newer). The first install downloads the on-device speech model and can take a few minutes.

For a per-user installation without administrator access, the installer also supports `--user`. It installs into `~/Applications`. Keep one installation location.

### Downloaded the ZIP instead?

The [0.1.9 ZIP](https://github.com/willmather95/parrot/releases/download/v0.1.9/Parrot-0.1.9-Mac.zip) includes setup and checks for updates. If you installed an earlier ZIP, quit Parrot and replace it in Applications once. For future updates, click the bird and choose **Check for Updates…**. If you installed with Terminal, keep using the same installer.

Apple hasn't notarized Parrot. **Stop if your Mac reports malware, damage or a work policy block.** If the only warning is that Apple can't verify the developer or check the app, [read Apple's guide](https://support.apple.com/en-us/102445). Only if you trust the source, try opening the app once, then go to **System Settings → Privacy & Security → Open Anyway**.

## macOS: use it

Try a short sentence in a blank note before you use Parrot with other apps.

1. Click the text field where you want your words to appear.
2. Press `Control + Fn/Globe` once, then release both keys. You do not need to hold them while you talk.
3. Speak naturally. You can dictate a quick thought or talk for a minute. The pill at the bottom of the screen confirms that Parrot is listening.
4. When you are finished, press `Control + Fn/Globe` once again, then release both keys.
5. Parrot transcribes your recording locally and quickly. Check for text before pasting in Codex.

In some apps, Parrot inserts the transcript automatically. If text appears, skip the paste. Otherwise, check the clipboard before pasting. A blocked field or failed copy can leave old text there. This clipboard workflow is the most dependable way to use Parrot across different apps.

Codex desktop currently does not expose its composer as a focused Accessibility control. Parrot therefore uses the safe clipboard fallback there instead of guessing which opaque control owns focus. Auto-insert continues to work in apps that expose a specific editable field.

Parrot will not start in a password or other secure field. If focus moves into one while Parrot is working, it discards that transcript instead of putting it on the clipboard.

### Pause from the menu bar

Parrot stays in the bird icon at the top of your screen, without a Dock icon. Open its menu and uncheck **Dictation** to pause the shortcut. If you are recording, Parrot stops the microphone and finishes that clip. Check **Dictation** again to resume, then use Control + Fn/Globe when you want to record. Closing Parrot Studio keeps dictation running.

## macOS: troubleshooting

For a download warning, [check what the warning says](#downloaded-the-zip-instead) before you continue.

Run one check that verifies permissions, the real microphone path, and the selected local model:

```sh
parrot doctor --live-audio --model-ready
```

If `parrot` is not on your PATH, use the full executable path:
`/Applications/Parrot.app/Contents/MacOS/parrot` for the system install, or
`"$HOME/Applications/Parrot.app/Contents/MacOS/parrot"` for a per-user install.

If macOS permissions were changed after installation, run:

```sh
parrot setup
parrot install --launch-at-login
```

After a restart, the idle bird should appear in the menu bar. During recording, macOS shows its microphone privacy indicator and Parrot shows the listening pill near the bottom of the active display. If either Parrot surface is missing, reinstalling the login item with the command above reattaches the app to the current GUI session.

## macOS: useful commands

```sh
parrot doctor                          # check permissions and shortcut settings
parrot models list                     # list available speech models
parrot models download <id>            # download a model before selecting it
parrot --model whisper-large-v3-turbo  # use the larger multilingual model
parrot install --uninstall             # stop launching Parrot at login
```

## What this fork adds

This is a customized fork of [Humanitas Labs' Parrot](https://github.com/humanitas-labs/parrot). The original authors retain credit under the MIT license.

The Mac fork adds:

- A Parakeet model tuned for fast English dictation
- Safer cursor insertion that verifies the original field before typing
- Clipboard fallback when focus changes
- Protection for secure and unobservable fields
- Runtime recovery for microphone route changes and repeated dictation
- Clear clipboard fallback diagnostics when an app does not expose a focused Accessibility control
- Launch Services startup so the menu-bar item and overlay follow the active desktop after login
- A checksum-verified app installer with launch-at-login setup and rollback

The Windows preview adds CPU-based local Parakeet dictation, a global shortcut, visible capture status, protected-focus checks, clipboard delivery, and portable/per-user packaging. Its startup and installation behavior are described separately above.

The stable `com.digimata.parrot` app identity is intentionally preserved so macOS can retain existing Accessibility and microphone permissions across updates.

## Build from source

### macOS

```sh
swift build -c release
.build/release/parrot --help
```

See [docs/architecture.md](../docs/architecture.md) for the macOS design and safety model.

### Windows

On Windows 11 x64, from the repository root in PowerShell:

```powershell
.\windows\Package.ps1
```

`Package.ps1` runs `Build.ps1` and its self-tests first.

The build downloads pinned, checksum-verified model/runtime dependencies. It uses the in-box .NET Framework compiler. The resulting ZIP includes the model and required libraries. See the [Windows guide](../windows/README.md) for validation and hardware test limits.

## How the macOS release is verified

The installer downloads the latest GitHub release, verifies its published SHA-256 checksum, checks the app signature and stable identity, and installs `/Applications/Parrot.app`. Updates are staged transactionally. If a running replacement cannot become ready, the installer restores the prior app and service.

This is an open-source beta. The release is ad hoc signed and is not Apple-notarized. The installer removes quarantine only after the checksum, archive paths, signature, and app identity pass verification. You can [read the installer](../scripts/install.sh) before running it.

## License

Parrot's source remains available under the original project's [MIT License](../LICENSE). The Windows package also includes separately licensed model/runtime components and their license and attribution notices.
