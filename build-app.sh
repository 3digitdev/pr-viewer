#!/bin/zsh
# Build a local, ad-hoc signed application for this Mac's architecture.
set -eu
cd "$(dirname "$0")"
copy_if_changed() {
    if ! cmp -s "$1" "$2"; then cp "$1" "$2"; fi
}
configuration=release
preview=false
for argument in "$@"; do
    case "$argument" in
        --debug) configuration=debug ;;
        --preview) preview=true; configuration=debug ;;
        *) print -u2 "Usage: ./build-app.sh [--debug] [--preview]"; exit 2 ;;
    esac
done
swift build -c "$configuration"
bin_dir="$(swift build -c "$configuration" --show-bin-path)"
app_name="PR Viewer"
if $preview; then app_name="PR Viewer Preview"; fi
app_dir="$PWD/.build/$app_name.app"
mkdir -p "$app_dir/Contents/MacOS" "$app_dir/Contents/Resources"
cp Packaging/Info.plist "$app_dir/Contents/Info.plist"
if $preview; then
    python3 - "$app_dir/Contents/Info.plist" <<'PYPLIST'
import plistlib, sys
from pathlib import Path
p = Path(sys.argv[1])
info = plistlib.loads(p.read_bytes())
info.update(CFBundleIdentifier="local.prviewer.preview", CFBundleName="PR Viewer Preview", CFBundleDisplayName="PR Viewer Preview")
info.pop("CFBundleURLTypes", None)
info["SUEnableAutomaticChecks"] = False
p.write_bytes(plistlib.dumps(info))
PYPLIST
fi
# Replacing the executable inode also leaves any mapped old executable intact.
cp "$bin_dir/PRViewer" "$app_dir/Contents/MacOS/.PR Viewer.new"
mv "$app_dir/Contents/MacOS/.PR Viewer.new" "$app_dir/Contents/MacOS/PR Viewer"
# Resources are tiny apart from Mermaid; don't rewrite unchanged files.
# The production path still performs the full helper/framework packaging.
copy_if_changed Design/PRViewer.icns "$app_dir/Contents/Resources/PRViewer.icns"
# Put runtime data in the standard app resources directory, independent of SwiftPM build paths.
for resource in code-gem github-emoji; do
    copy_if_changed "$bin_dir/PRViewer_PRViewer.bundle/$resource.json" "$app_dir/Contents/Resources/$resource.json"
done
copy_if_changed "$bin_dir/PRViewer_PRViewer.bundle/mermaid.min.js" "$app_dir/Contents/Resources/mermaid.min.js"
copy_if_changed "$bin_dir/PRViewer_PRViewer.bundle/mermaid-LICENSE.txt" "$app_dir/Contents/Resources/mermaid-LICENSE.txt"
extension_dir="$app_dir/Contents/Resources/BrowserExtensions"
mkdir -p "$extension_dir/Chrome" "$extension_dir/Firefox"
for resource in manifest.json policy.js background.js content.js popup.html popup.js; do
    copy_if_changed "Extensions/Chrome/$resource" "$extension_dir/Chrome/$resource"
done
copy_if_changed Extensions/Firefox/signed/PR-Viewer-Firefox-0.1.1.xpi "$extension_dir/Firefox/PR-Viewer-Firefox-0.1.1.xpi"
sparkle_dir="$PWD/.build/artifacts/sparkle/Sparkle"
mkdir -p "$app_dir/Contents/Frameworks"
framework_source="$sparkle_dir/Sparkle.xcframework/macos-arm64_x86_64/Sparkle.framework"
framework_target="$app_dir/Contents/Frameworks/Sparkle.framework"
if ! $preview || ! cmp -s "$framework_source/Resources/Info.plist" "$framework_target/Resources/Info.plist"; then
    ditto "$framework_source" "$framework_target"
fi
copy_if_changed "$sparkle_dir/LICENSE" "$app_dir/Contents/Resources/Sparkle-LICENSE"
if ! $preview; then
router_dir="$app_dir/Contents/Helpers/PR Viewer Link Router.app"
mkdir -p "$router_dir/Contents/MacOS"
cp Packaging/LinkRouter-Info.plist "$router_dir/Contents/Info.plist"
swiftc -parse-as-library -swift-version 6 -target "$(uname -m)-apple-macosx14.0" -O Sources/PRViewer/PRLink.swift Tools/LinkRouter/main.swift -o "$router_dir/Contents/MacOS/PR Viewer Link Router"
codesign --force --sign - "$router_dir"
swiftc -parse-as-library -swift-version 6 -target "$(uname -m)-apple-macosx14.0" -O Sources/PRViewer/PRLink.swift Tools/FirefoxHost/main.swift -o "$app_dir/Contents/Helpers/PR Viewer Firefox Host"
codesign --force --sign - "$app_dir/Contents/Helpers/PR Viewer Firefox Host"
fi
codesign --force --sign - "$app_dir"
codesign --verify --strict "$app_dir"
printf '\nBuilt: %s\n' "$app_dir"
