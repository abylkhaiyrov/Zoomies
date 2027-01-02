#!/bin/bash
set -euo pipefail
cd "${1:-$(dirname "$0")/..}"

NETWORK_FILES=(
    Packages/ZoomiesCore/Sources/ZoomiesCore/ExternalIPService.swift
)
PROCESS_FILES=(
    Packages/ZoomiesCore/Sources/ZoomiesCore/ToolProcess.swift
    Zoomies/App/Relauncher.swift
)
NETWORK_PATTERN='URLSession|NSURLConnection|NWConnection'
PROCESS_PATTERN='(^|[^A-Za-z0-9_])(Process(\(|\.init|\.run\(|\.launchedProcess)|NSTask|posix_spawn)'

failed=0
check() {
    local label=$1 pattern=$2 file allowed
    shift 2
    while IFS= read -r file; do
        for allowed in "$@"; do
            if [ "$file" = "$allowed" ]; then continue 2; fi
        done
        echo "FAIL: $label is used in $file, which is not in the allowed list" >&2
        failed=1
    done < <(grep -rlE "$pattern" --include='*.swift' Zoomies Packages/ZoomiesCore/Sources | sort)
}

check "network access" "$NETWORK_PATTERN" "${NETWORK_FILES[@]}"
check "a child process" "$PROCESS_PATTERN" "${PROCESS_FILES[@]}"

if [ "$failed" -ne 0 ]; then
    echo "Update docs/privacy.md and this script together." >&2
    exit 1
fi
echo "ok: network access and child processes only in the listed files"
