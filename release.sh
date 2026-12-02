#!/bin/zsh
# Create distributable artifacts from a clean release build, never a user's installed app.
set -eu
cd "$(dirname "$0")"
./verify.sh
./build-app.sh
version=$(/usr/libexec/PlistBuddy -c 'Print :CFBundleShortVersionString' Packaging/Info.plist)
architecture=$(/usr/bin/uname -m)
release_dir="$PWD/.build/releases/$version"
mkdir -p "$release_dir"
stage=$(/usr/bin/mktemp -d "${TMPDIR:-/tmp}/pr-viewer-release.XXXXXX")
trap '/bin/rm -rf "$stage"' EXIT
/usr/bin/ditto '.build/PR Viewer.app' "$stage/PR Viewer.app"
/bin/ln -s /Applications "$stage/Applications"
/bin/cp INSTALL.md "$stage/INSTALL.md"
/usr/bin/codesign --verify --deep --strict "$stage/PR Viewer.app"
/usr/bin/ditto -c -k --sequesterRsrc --keepParent "$stage/PR Viewer.app" "$release_dir/PR.Viewer.zip"
/usr/bin/hdiutil create -volname 'PR Viewer' -srcfolder "$stage" -format UDZO -ov "$release_dir/PR-Viewer-$version-macOS-$architecture.dmg"
/bin/cp INSTALL.md "$release_dir/INSTALL.md"
python3 - "$release_dir" <<'PY'
import sys, zipfile, shutil
from pathlib import Path
release = Path(sys.argv[1])
for signed in Path('Extensions/Firefox/signed').glob('*.xpi'):
    with zipfile.ZipFile(signed) as package:
        assert 'META-INF/mozilla.rsa' in package.namelist(), 'Missing Mozilla signature'
    shutil.copyfile(signed, release / signed.name)
out = release / 'PR-Viewer-integrations.zip'
with zipfile.ZipFile(out, 'w', zipfile.ZIP_DEFLATED) as archive:
    for parent in [Path('Extensions/Firefox'), Path('Extensions/Chrome')]:
        for file in sorted(parent.rglob('*')):
            if file.is_file() and '__pycache__' not in file.parts and file.suffix != '.pyc':
                archive.write(file, str(Path(parent.name) / file.relative_to(parent)))
PY
# Signing stays local. Publishing the release/feed is a separate, explicit step.
python3 Tools/Updates/make-feed.py "$release_dir"
python3 Tools/Updates/check-feed.py "$release_dir"
(cd "$release_dir" && /usr/bin/shasum -a 256 *.dmg *.zip *.xpi appcast.xml INSTALL.md > SHA256SUMS.txt)
printf '\nRelease artifacts: %s\n' "$release_dir"
