#!/usr/bin/env python3
"""Prepare and verify a signed appcast locally; never upload or modify the live feed."""
import argparse
import plistlib
import shutil
import subprocess
import tempfile
import zipfile
from pathlib import Path

parser = argparse.ArgumentParser()
parser.add_argument('release_dir', type=Path)
args = parser.parse_args()
root = Path(__file__).resolve().parents[2]
release = args.release_dir.resolve()
tools = root / '.build/artifacts/sparkle/Sparkle/bin'
info = plistlib.loads((root / '.build/PR Viewer.app/Contents/Info.plist').read_bytes())
with zipfile.ZipFile(release / 'PR.Viewer.zip') as archive:
    shipped = plistlib.loads(archive.read('PR Viewer.app/Contents/Info.plist'))
for field in ['CFBundleIdentifier', 'CFBundleVersion', 'CFBundleShortVersionString', 'SUPublicEDKey']:
    if shipped.get(field) != info.get(field):
        raise SystemExit(f'The ZIP differs from the built app ({field}); rebuild before signing.')
if not shipped.get('SURequireSignedFeed') or not shipped.get('SUVerifyUpdateBeforeExtraction'):
    raise SystemExit('The update must require signed feeds and pre-extraction verification.')
account = 'pr-viewer-updates' 
key = subprocess.check_output([str(tools / 'generate_keys'), '--account', account, '-p'], text=True).strip()
if key != info['SUPublicEDKey']:
    raise SystemExit('The Keychain signing key does not match SUPublicEDKey. Do not publish this update.')
version = info['CFBundleShortVersionString']
with tempfile.TemporaryDirectory(prefix='pr-viewer-appcast-') as temporary:
    stage = Path(temporary)
    shutil.copyfile(release / 'PR.Viewer.zip', stage / 'PR.Viewer.zip')
    notes = release / 'RELEASE-NOTES.md'
    if notes.exists():
        shutil.copyfile(notes, stage / 'PR.Viewer.md')
    subprocess.run([str(tools / 'generate_appcast'), '--account', account,
                    '--maximum-deltas', '0', '--embed-release-notes',
                    '--download-url-prefix', f'https://github.com/3digitdev/pr-viewer/releases/download/v{version}/',
                    '--link', 'https://github.com/3digitdev/pr-viewer',
                    '-o', str(release / 'appcast.xml'), str(stage)], check=True)
subprocess.run([str(tools / 'sign_update'), '--account', account, '--verify', str(release / 'appcast.xml')], check=True)
print(f'Signed feed prepared locally: {release / "appcast.xml"}')
print('Nothing published. Upload release assets before publishing this feed.')
