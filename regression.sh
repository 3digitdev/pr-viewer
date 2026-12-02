#!/bin/zsh
# Full local regression checks. No requests that modify GitHub or browser settings.
set -eu
cd "$(dirname "$0")"
node_command="${PR_VIEWER_NODE:-node}"
if ! command -v "$node_command" >/dev/null; then
    print -u2 'Node.js is required for browser-extension tests. Put node on PATH or set PR_VIEWER_NODE.'
    exit 1
fi
./verify.sh
"$node_command" --test Extensions/Firefox/*.test.js Extensions/Chrome/*.test.js
python3 - <<'PY'
import json
from pathlib import Path
files = list(Path('Tools').rglob('*.py')) + list(Path('Extensions').rglob('*.py'))
for path in files:
    compile(path.read_text(), str(path), 'exec')
for path in Path('Extensions').glob('*/manifest.json'):
    json.loads(path.read_text())
print(f'PASS: Python syntax ({len(files)} files) and browser manifests')
PY
for script in *.sh; do zsh -n "$script"; done
print 'PASS: shell script syntax'
