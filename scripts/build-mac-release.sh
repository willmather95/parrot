#!/usr/bin/env bash
# Build a new distribution bundle. Never edit an installed app.
set -euo pipefail
cd "$(dirname "$0")/.."
name=Parrot
exe=parrot
output=${1:?Pass an empty staging directory}
mkdir -p "$output"
out=$(cd "$output" && pwd -P)
app="$out/$name.app"
[[ ! -e "$app" && ! -L "$app" ]] || { echo "Bundle already exists" >&2; exit 1; }
work=$(mktemp -d "$PWD/.build-sparkle.XXXXXX")
echo "Sparkle tools: $work/bin"
archive="$work/Sparkle.tar.xz"
curl --fail --silent --show-error --location --proto '=https' --proto-redir '=https' \
    https://github.com/sparkle-project/Sparkle/releases/download/2.10.1/Sparkle-2.10.1.tar.xz -o "$archive"
echo "1a856d2a9edb8e628de88121d7be04cf0e2167f8641650b78fca00b14244cf27  $archive" | shasum -a 256 -c -
tar -xf "$archive" -C "$work"
codesign --verify --deep --strict "$work/Sparkle.framework"

# Build the GUI separately so the standalone CLI never needs a framework search path.
flags=(--scratch-path .build-sparkle.swiftpm -c release --arch arm64 --disable-automatic-resolution -j 4
    -Xswiftc -DBUNDLED_UPDATES -Xswiftc "-F$work"
    -Xlinker -rpath -Xlinker '@executable_path/../Frameworks')
swift build "${flags[@]}" --product "$exe"
bin=$(swift build "${flags[@]}" --show-bin-path)
mkdir -p "$app/Contents/"{Frameworks,MacOS,Resources}
cp "$bin/$exe" "$app/Contents/MacOS/$exe"
otool -L "$app/Contents/MacOS/$exe" | grep -F '@rpath/Sparkle.framework/'
ditto "$work/Sparkle.framework" "$app/Contents/Frameworks/Sparkle.framework"
cp "$work/LICENSE" "$app/Contents/Resources/Sparkle-LICENSE"
cp AppBundle/Info.plist "$app/Contents/Info.plist"
scripts/build-app-icon.sh AppBundle/ParrotAppIcon.png "$app/Contents/Resources/Parrot.icns"
# Developer ID signing is a separate, explicit release step.
codesign --force --sign - --requirements '=designated => identifier "com.digimata.parrot"' "$app"
codesign --verify --deep --strict --verbose=2 "$app"
