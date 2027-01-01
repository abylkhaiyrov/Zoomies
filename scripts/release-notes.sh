#!/bin/bash
set -euo pipefail
cd "$(dirname "$0")/.."

USAGE="usage: scripts/release-notes.sh <tag> <adhoc|notarized> <zip.sha256>"
TAG=${1:?$USAGE}
SIGNATURE=${2:?$USAGE}
CHECKSUM=${3:?$USAGE}

case "$SIGNATURE" in
    notarized)
        INSTALL="Unzip, move \`Zoomies.app\` to \`/Applications\` and open it. This build is signed with a Developer ID and notarized by Apple."
        ;;
    adhoc)
        INSTALL="Unzip and move \`Zoomies.app\` to \`/Applications\`. Zoomies is not notarized, so macOS blocks the first launch.

- macOS 15 and newer: try to open it, then go to **System Settings → Privacy & Security** and click **Open Anyway**.
- macOS 14: right-click the app and choose **Open**.
- Or run \`xattr -dr com.apple.quarantine /Applications/Zoomies.app\`."
        ;;
    *)
        echo "$USAGE" >&2
        exit 2
        ;;
esac

SECTION=$(python3 scripts/changelog-section.py "$TAG")
SHA256=$(cat "$CHECKSUM")

if [[ "$TAG" == *-* ]]; then
    printf '%s\n\n' "Release candidate. Please try it and report problems before the final release."
fi
cat <<NOTES
$SECTION

### SHA-256

\`\`\`
$SHA256
\`\`\`

### Verify

Check that this zip was built by this repository's release workflow:

\`\`\`sh
gh attestation verify Zoomies-$TAG.zip --repo abylkhaiyrov/Zoomies
\`\`\`

### Install

$INSTALL

Details: [README](https://github.com/abylkhaiyrov/Zoomies#install).
NOTES
