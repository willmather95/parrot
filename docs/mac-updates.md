# Mac updates

The Finder app uses Sparkle 2.10.1. It checks GitHub daily and shows the new version in the menu without taking focus. GitHub receives network request information such as your IP address and the app version. System profiling and automatic installation are off. The updater sends no settings, recordings or transcripts. Turning off **Check Automatically** leaves manual checks available.

Earlier builds need a manual replacement once. The updater replaces only the app bundle. Back up the signing keys through a secure process before changing Macs. Losing a key can require another manual install.

## Release checklist

1. Increase both version fields in `AppBundle/Info.plist`. Keep the build number increasing. Match the release tag to the display version.
2. Run the normal tests, then `scripts/build-mac-release.sh build/release-N` in a new directory. The script checks the pinned archive before extraction, embeds the framework and prints its tools path. The ordinary Swift build has no updater.
3. Verify the candidate. The default local signature is ad hoc. Apple Developer ID signing and notarization are separate from Sparkle signing. Do any Apple signing, notarization and stapling before making the final ZIP.
4. In the staging directory, package the app with `ditto -c -k --sequesterRsrc --keepParent Parrot.app Parrot-VERSION-Mac.zip`. Run `shasum -a 256 Parrot-VERSION-Mac.zip > Parrot-VERSION-Mac.zip.sha256`. Replace VERSION with the display version. If CI has already staged the ZIP, use the exact downloaded draft and checksum instead of repacking. Record the SHA-256 from the independently tested build or the verified CI run for this commit. Never take this value from the release page or its checksum file.
5. From the repository root on the release Mac, run `scripts/sign-update.sh /absolute/staging/directory /absolute/Sparkle/bin "$TESTED_SHA256"`. The Keychain account is `willmather95.parrot.updates`. The script checks the public key, bundle and archive before signing the ZIP and the feed. Never export a private key to the repository or to CI.
6. Add the verified `appcast.xml`, ZIP and checksum to the same draft. After approval, publish it as the latest stable release. Windows builds must remain prereleases. Keep the previous stable release intact.
7. Download [the public feed](https://github.com/willmather95/parrot/releases/latest/download/appcast.xml) and ZIP. Verify both against the local files. Test an upgrade on a separate Mac. If the feed fails, point latest back to the previous working stable release. Existing users on a newer build need a higher build number to receive a fix.
