#!/usr/bin/env bash
# On the release Mac only. Sign the final ZIP without changing its bytes.
set -euo pipefail
cd "$(dirname "$0")/.."
dir=${1:?Pass the directory containing the final ZIP}
tools=${2:?Pass the Sparkle bin directory printed by build-mac-release.sh}
name=Parrot
repo=parrot
account="willmather95.$repo.updates"
plist=AppBundle/Info.plist
version=$(plutil -extract CFBundleShortVersionString raw "$plist")
build=$(plutil -extract CFBundleVersion raw "$plist")
zip="$name-$version-Mac.zip"
expected=${3:?Pass the SHA-256 recorded independently when testing the candidate}
[[ "$expected" =~ ^[0-9a-f]{64}$ ]] || { echo 'Invalid build digest' >&2; exit 1; }
umask 077
work=$(mktemp -d)
file="$work/$zip"
feed="$dir/appcast.xml"
[[ $version =~ ^[0-9]+\.[0-9]+\.[0-9]+$ && $build =~ ^[0-9]+$ ]]
[[ ! -e "$feed" && ! -L "$feed" ]] || { echo 'Use a new release folder' >&2; exit 1; }
echo "43c249771bafc3aa581228abae00731a012d324691b8292860896635050be76b  $tools/sign_update" | shasum -a 256 -c -
echo "c37679f98d9121981cf7b2d18592fdc8b44931bffa604acf10c9e11791b6222e  $tools/generate_keys" | shasum -a 256 -c -
[[ $("$tools/generate_keys" --account "$account" -p) == "$(plutil -extract SUPublicEDKey raw "$plist")" ]] ||
    { echo 'The Keychain account does not match the embedded public key' >&2; exit 1; }
# Check this exact asset, not arbitrary paths listed by a downloaded checksum.
[[ -f "$dir/$zip" && ! -L "$dir/$zip" ]]
cp "$dir/$zip" "$file"
actual=$(shasum -a 256 "$file" | awk '{print $1}')
[[ "$actual" == "$expected" && $(cat "$dir/$zip.sha256") == "$actual  $zip" ]] ||
    { echo 'The ZIP does not match the tested digest or release checksum' >&2; exit 1; }
ditto -x -k "$file" "$work/extracted"
app="$work/extracted/$name.app"
cmp "$plist" "$app/Contents/Info.plist"
codesign --verify --deep --strict "$app"
test -f "$app/Contents/Frameworks/Sparkle.framework/Sparkle"
otool -L "$app/Contents/MacOS/parrot" | grep -F '@rpath/Sparkle.framework/'
sign=("$tools/sign_update" --account "$account")
signature=$("${sign[@]}" -p "$file")
"${sign[@]}" --verify "$file" "$signature"
length=$(stat -f %z "$file")
cat > "$work/appcast.xml" <<XML
<?xml version="1.0" encoding="utf-8"?>
<rss version="2.0" xmlns:sparkle="http://www.andymatuschak.org/xml-namespaces/sparkle">
  <channel>
    <title>$name for Mac</title>
    <sparkle:bundleIdentifier>$(plutil -extract CFBundleIdentifier raw "$plist")</sparkle:bundleIdentifier>
    <item>
      <title>$name $version</title>
      <sparkle:version>$build</sparkle:version>
      <sparkle:shortVersionString>$version</sparkle:shortVersionString>
      <sparkle:minimumSystemVersion>14.0</sparkle:minimumSystemVersion>
      <enclosure url="https://github.com/willmather95/$repo/releases/download/v$version/$zip"
        length="$length" type="application/octet-stream" sparkle:edSignature="$signature" />
    </item>
  </channel>
</rss>
XML
"${sign[@]}" "$work/appcast.xml"
"${sign[@]}" --verify "$work/appcast.xml"
cmp "$file" "$dir/$zip"
cp -n "$work/appcast.xml" "$feed"
cmp "$feed" "$work/appcast.xml"
echo "Verified $zip and $feed. Nothing uploaded."
