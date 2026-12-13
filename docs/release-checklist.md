# Parrot upgrade and release checklist

## Current proof boundary

The Mac release target is v0.1.9. Windows 0.2.1 is a separate preview
with bundled CPU Parakeet inference. Source changes alone do not mean a public
Windows package or a notarized Mac release exists.

## Candidate verification

- While building, do not disturb an installed copy of Parrot, its local models,
  or the stable `com.digimata.parrot` identity.
- Run `swift test --disable-automatic-resolution` and a release build.
- Run `parrot models smoke parakeet-tdt-0.6b-v2` from the candidate build. The
  generated phrase must match after case and punctuation normalization.
- Run installer path tests and `bash -n scripts/install.sh`.
- On a disposable Mac, test system installation, user installation, refusal of
  conflicting locations, upgrade failure/rollback, login startup, real dictation,
  and retained permissions. Never run installer tests on a Mac where
  you use Parrot every day. They replace the installed app.
- Windows CI builds the executable and checks state transitions, package hashes,
  install/update behavior, and refusal of corrupt downloads. It also decodes
  pinned public speech fixtures with the actual bundled model, measures word
  errors and timing, and checks silence/quiet-noise output. This small suite is
  regression evidence, not a broad accuracy benchmark or Mac parity proof.
- On Windows with a standard account, run every runtime gate in windows/README.md.
  CI may run elevated; a green job is not proof of no-admin work-device acceptance.
- Run an independent code review on the final candidate.

Before publishing the Mac draft, [verify the build digest and sign the ZIP and update feed](mac-updates.md). Check that the download links in the README, guide and website use the same version.

## Publisher identity

The existing macOS release is ad hoc signed, not Developer ID signed or notarized.
The Windows preview is unsigned. Checksums protect against corruption but do not
authenticate a publisher when an attacker can replace both package and checksum.

For a notarized Mac release, obtain a Developer ID Application identity, enable
the required hardened runtime and justified entitlements, sign, submit through
`notarytool`, staple the accepted ticket, and verify Gatekeeper acceptance on the
downloaded artifact. Test TCC migration separately: changing signing requirements
can affect existing Microphone/Accessibility approval. Do not change the signing
identity of existing installs without warning. macOS ties Microphone and
Accessibility approval to it.

For signed Windows distribution, obtain an Authenticode signing identity or an
approved signing service, sign and timestamp the executable, and verify the
signature of the downloaded executable. Company policy may still require IT
approval even when the executable requests `asInvoker` and uses only user paths.

Reference: [Apple Developer ID](https://developer.apple.com/developer-id/) and
[Windows application manifests](https://learn.microsoft.com/en-us/windows/win32/sbscs/application-manifests).

## Updating

The Mac Finder app uses [Sparkle](https://sparkle-project.org/documentation/).
It checks GitHub and waits for the user to choose an update. Verify that an
active recording, a queued transcript or an unsaved Studio edit blocks a
restart. Confirm that the user's preferences survive the update.

People who installed Parrot with Terminal should run the same installer again.
Windows supports portable use or per-user installation. Keep the previous
release available for rollback.

## Publication

Before publishing, review the changed files, check the git author and email, get
maintainer approval, and run the checks on the exact revision you will release.
For Windows, attach the tested ZIP and checksum to a release marked as a
prerelease. Do not make the Windows preview the latest stable Mac release. After
publishing, download the release and verify the artifact. Record Windows
runtime acceptance separately from compilation and asset availability.
