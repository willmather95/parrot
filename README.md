# Parrot

Speak a sentence. Get the words in your notes. Parrot turns speech into text on your computer, for free.

**[Download for Mac](https://github.com/willmather95/parrot/releases/download/v0.1.8/Parrot-0.1.8-Mac.zip)** · **[Download for Windows](https://github.com/willmather95/parrot/releases/download/windows-v0.2.1/parrot-windows-x64-preview.zip)**

[Watch the Mac demo](https://parrot-site-two.vercel.app/). No account needed. Skip the green Code button.

## macOS install

For Apple Silicon Macs with macOS 14 or newer. Check **Apple menu → About This Mac**.

1. Open the ZIP in Downloads. Drag **Parrot** to Applications and open it there.
2. Follow the prompts. Allow **Accessibility** for the shortcut and typing, and **Microphone** to hear you. Set **Press Globe key to** to **Do Nothing** in Keyboard settings. This replaces its usual action.
3. Wait for the bird in the menu bar. The first speech model download can take a few minutes.

Apple hasn't notarized this beta. [If macOS shows a warning](docs/guide.md#downloaded-the-zip-instead), check what it says before continuing. Stop if it reports malware, damage or a work policy block.

The ZIP won't start Parrot at login. If you used the Terminal installer before, [use that method to update](docs/guide.md#macos-install).

Open a blank note. Press **Control + Fn (Globe)** and let go. Say "Pick up coffee on the way home." Press the same keys again. If the words appear, you're done. Otherwise check the clipboard before you paste with **Command + V**.

The bird in your menu bar lets you pause dictation or open Studio.

### Mac updates

Open the bird in the menu bar. Choose **Check for Updates…** or select the version shown there. Finish dictating and save or cancel any phrase edits first. If you installed Parrot with Terminal, keep using the [Terminal installer](docs/guide.md#macos-install).

The next Finder release checks GitHub for updates. Turn off **Check Automatically** in the menu if you prefer. You choose when to install. If you installed an older Finder ZIP, download the new ZIP once it appears here, quit Parrot and replace it in Applications.

[How Mac releases are signed](docs/mac-updates.md)

## Windows download and open

For Windows 11 on a 64-bit Intel or AMD PC. The [Windows preview](https://github.com/willmather95/parrot/releases/download/windows-v0.2.1/parrot-windows-x64-preview.zip) is unsigned and includes the speech model. If your PC blocks it, leave security settings on.

1. Right-click the ZIP and choose **Extract All**. Keep the files together.
2. Open **Parrot.exe** and wait for the model to load.
3. Open Notepad. Press **Ctrl + Alt + Space**, speak, then press it again. When Parrot says it copied your words, press **Ctrl + V**.

If the shortcut is busy, click **Start recording** and **Stop recording** in Parrot. To discard a recording, click **Cancel**. Escape only works while Parrot has focus.

## Build from source

[Setup help, updates and build instructions](docs/guide.md) · [Windows guide](windows/README.md) · [How it works](docs/architecture.md) · [Releases](https://github.com/willmather95/parrot/releases)

[Will Mather](https://will-mather.vercel.app/#parrot) built this version from [Humanitas Labs' Parrot](https://github.com/humanitas-labs/parrot). [MIT license](LICENSE). Windows includes separately licensed speech software.
