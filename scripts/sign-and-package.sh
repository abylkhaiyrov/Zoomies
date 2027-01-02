#!/bin/bash
set -euo pipefail

APP=${1:?usage: scripts/sign-and-package.sh <Zoomies.app> <output.zip>}
ZIP=${2:?usage: scripts/sign-and-package.sh <Zoomies.app> <output.zip>}
SECRETS=(
    DEVELOPER_ID_CERTIFICATE_P12
    DEVELOPER_ID_CERTIFICATE_PASSWORD
    NOTARY_KEY_P8
    NOTARY_KEY_ID
    NOTARY_ISSUER_ID
)

present=()
missing=()
for name in "${SECRETS[@]}"; do
    if [ -n "${!name:-}" ]; then present+=("$name"); else missing+=("$name"); fi
done
if [ ${#present[@]} -gt 0 ] && [ ${#missing[@]} -gt 0 ]; then
    echo "FAIL: signing is only half configured, missing: ${missing[*]}" >&2
    exit 1
fi

package() {
    rm -f "$ZIP"
    ditto -c -k --keepParent "$APP" "$ZIP"
}

report() {
    echo "signature=$1"
    if [ -n "${GITHUB_OUTPUT:-}" ]; then echo "signature=$1" >> "$GITHUB_OUTPUT"; fi
}

if [ ${#present[@]} -eq 0 ]; then
    codesign --force --deep --options runtime -s - "$APP"
    codesign --verify --deep --strict "$APP"
    package
    report adhoc
    exit 0
fi

WORK=$(mktemp -d)
KEYCHAIN="$WORK/signing.keychain-db"
KEYCHAIN_PASSWORD=$(uuidgen)
PREVIOUS_KEYCHAINS=()
while IFS= read -r keychain; do
    if [ -n "$keychain" ]; then PREVIOUS_KEYCHAINS+=("$keychain"); fi
done < <(security list-keychains -d user | sed -E 's/^[[:space:]]*"(.*)"$/\1/')

cleanup() {
    if [ ${#PREVIOUS_KEYCHAINS[@]} -gt 0 ]; then
        security list-keychains -d user -s "${PREVIOUS_KEYCHAINS[@]}" || true
    fi
    security delete-keychain "$KEYCHAIN" >/dev/null 2>&1 || true
    rm -rf "$WORK"
}
trap cleanup EXIT

(umask 077
    base64 --decode <<< "$DEVELOPER_ID_CERTIFICATE_P12" > "$WORK/certificate.p12"
    base64 --decode <<< "$NOTARY_KEY_P8" > "$WORK/notary.p8")

security create-keychain -p "$KEYCHAIN_PASSWORD" "$KEYCHAIN"
security set-keychain-settings -lut 3600 "$KEYCHAIN"
security unlock-keychain -p "$KEYCHAIN_PASSWORD" "$KEYCHAIN"
security import "$WORK/certificate.p12" -k "$KEYCHAIN" -P "$DEVELOPER_ID_CERTIFICATE_PASSWORD" -T /usr/bin/codesign
security set-key-partition-list -S apple-tool:,apple: -s -k "$KEYCHAIN_PASSWORD" "$KEYCHAIN" >/dev/null
security list-keychains -d user -s "$KEYCHAIN" ${PREVIOUS_KEYCHAINS[@]+"${PREVIOUS_KEYCHAINS[@]}"}

IDENTITY=$(security find-identity -v -p codesigning "$KEYCHAIN" \
    | awk -F'"' '/Developer ID Application/ { print $2; exit }')
if [ -z "$IDENTITY" ]; then
    echo "FAIL: the certificate holds no 'Developer ID Application' identity" >&2
    exit 1
fi

codesign --force --options runtime --timestamp --keychain "$KEYCHAIN" -s "$IDENTITY" "$APP"
codesign --verify --deep --strict "$APP"
package

NOTARY_ACCESS=(--key "$WORK/notary.p8" --key-id "$NOTARY_KEY_ID" --issuer "$NOTARY_ISSUER_ID")
xcrun notarytool submit "$ZIP" "${NOTARY_ACCESS[@]}" --wait --output-format json > "$WORK/result.json"
status=$(plutil -extract status raw -o - "$WORK/result.json")
if [ "$status" != Accepted ]; then
    echo "FAIL: notarization ended with status $status" >&2
    xcrun notarytool log "$(plutil -extract id raw -o - "$WORK/result.json")" "${NOTARY_ACCESS[@]}" >&2 || true
    exit 1
fi

xcrun stapler staple "$APP"
xcrun stapler validate "$APP"
package
report notarized
