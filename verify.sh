#!/bin/zsh
set -eu
cd "$(dirname "$0")"
mkdir -p .build/verification-cache
# Content hashes catch new/deleted files and checkouts with preserved timestamps.
fingerprint=$(python3 - <<'PYHASH'
import hashlib, subprocess
from pathlib import Path
h = hashlib.sha256()
for p in sorted(Path("Sources/PRViewer").glob("*.swift")) + sorted(Path("Tests/PRViewerTests").glob("*.swift")) + [Path("verify.sh")]:
    h.update(str(p).encode()); h.update(p.read_bytes())
for command in [["xcrun", "--find", "swiftc"], ["swiftc", "--version"], ["xcrun", "--show-sdk-path"]]:
    h.update(subprocess.check_output(command))
print(h.hexdigest())
PYHASH
)
if [[ ! -x .build/verify || ! -f .build/verification-cache/source.sha256 || "$fingerprint" != "$(<.build/verification-cache/source.sha256)" ]]; then
    CLANG_MODULE_CACHE_PATH="$PWD/.build/verification-cache" swiftc -parse-as-library -D VERIFY Sources/PRViewer/*.swift Tests/PRViewerTests/*.swift -o .build/verify
    print -r -- "$fingerprint" > .build/verification-cache/source.sha256
else
    print "Reusing unchanged verification executable."
fi
.build/verify
