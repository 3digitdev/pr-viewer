#!/bin/zsh
# Build a local, ad-hoc signed application for this Mac's architecture.
set -eu
cd "$(dirname "$0")"
swift build -c release
bin_dir="$(swift build -c release --show-bin-path)"
app_dir="$PWD/.build/PR Viewer.app"
mkdir -p "$app_dir/Contents/MacOS" "$app_dir/Contents/Resources"
cp Packaging/Info.plist "$app_dir/Contents/Info.plist"
cp "$bin_dir/PRViewer" "$app_dir/Contents/MacOS/PR Viewer"
cp Design/PRViewer.icns "$app_dir/Contents/Resources/PRViewer.icns"
# Put runtime data in the standard app resources directory, independent of SwiftPM build paths.
for resource in code-gem github-emoji; do
    cp "$bin_dir/PRViewer_PRViewer.bundle/$resource.json" "$app_dir/Contents/Resources/$resource.json"
done
cp "$bin_dir/PRViewer_PRViewer.bundle/mermaid.min.js" "$app_dir/Contents/Resources/mermaid.min.js"
cp "$bin_dir/PRViewer_PRViewer.bundle/mermaid-LICENSE.txt" "$app_dir/Contents/Resources/mermaid-LICENSE.txt"
extension_dir="$app_dir/Contents/Resources/BrowserExtensions"
mkdir -p "$extension_dir/Chrome" "$extension_dir/Firefox"
for resource in manifest.json policy.js background.js content.js popup.html popup.js; do
    cp "Extensions/Chrome/$resource" "$extension_dir/Chrome/$resource"
done
cp Extensions/Firefox/signed/PR-Viewer-Firefox-0.1.1.xpi "$extension_dir/Firefox/PR-Viewer-Firefox-0.1.1.xpi"
sparkle_dir="$PWD/.build/artifacts/sparkle/Sparkle"
mkdir -p "$app_dir/Contents/Frameworks"
ditto "$sparkle_dir/Sparkle.xcframework/macos-arm64_x86_64/Sparkle.framework" "$app_dir/Contents/Frameworks/Sparkle.framework"
cp "$sparkle_dir/LICENSE" "$app_dir/Contents/Resources/Sparkle-LICENSE"
router_dir="$app_dir/Contents/Helpers/PR Viewer Link Router.app"
mkdir -p "$router_dir/Contents/MacOS"
cp Packaging/LinkRouter-Info.plist "$router_dir/Contents/Info.plist"
swiftc -parse-as-library -swift-version 6 -target "$(uname -m)-apple-macosx14.0" -O Sources/PRViewer/PRLink.swift Tools/LinkRouter/main.swift -o "$router_dir/Contents/MacOS/PR Viewer Link Router"
codesign --force --sign - "$router_dir"
swiftc -parse-as-library -swift-version 6 -target "$(uname -m)-apple-macosx14.0" -O Sources/PRViewer/PRLink.swift Tools/FirefoxHost/main.swift -o "$app_dir/Contents/Helpers/PR Viewer Firefox Host"
codesign --force --sign - "$app_dir/Contents/Helpers/PR Viewer Firefox Host"
codesign --force --sign - "$app_dir"
codesign --verify --strict "$app_dir"
printf '\nBuilt: %s\n' "$app_dir"
