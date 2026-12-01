#!/usr/bin/env python3
"""Register the bridge for this macOS user; does not change the default browser."""
import argparse, json, re
from pathlib import Path
parser = argparse.ArgumentParser()
parser.add_argument('--app', type=Path, required=True, help='Full path to PR Viewer.app')
parser.add_argument('--extension-id', required=True, help='ID shown on chrome://extensions')
args = parser.parse_args()
if not re.fullmatch(r'[a-p]{32}', args.extension_id): parser.error('Expected a 32-character Chrome extension ID (a-p)')
app = args.app.expanduser().resolve()
host = app / 'Contents/Helpers/PR Viewer Firefox Host'
if not host.is_file(): parser.error('Install PR Viewer first; native host is missing from the selected app')
target = Path.home() / 'Library/Application Support/Google/Chrome/NativeMessagingHosts/local.prviewer.json'
target.parent.mkdir(parents=True, exist_ok=True)
target.write_text(json.dumps({'name':'local.prviewer','description':'Open eligible PRs in PR Viewer','path':str(host),'type':'stdio','allowed_origins':[f'chrome-extension://{args.extension_id}/']}, indent=2) + '\n')
print(f'Installed Chrome bridge manifest: {target}')
