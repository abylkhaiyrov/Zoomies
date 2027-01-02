# Releasing

Pushing a tag `vX.Y.Z` runs `.github/workflows/release.yml`: tests, a universal Release build, signing, packaging, a
build provenance attestation and the GitHub release. `scripts/release-notes.sh` writes the release text from
`CHANGELOG.md`.

## Signing and notarization

`scripts/sign-and-package.sh` signs ad hoc when no signing secret is set. When all five are set it signs with the
Developer ID, sends the app to Apple with `notarytool submit --wait`, staples the ticket and then zips the app. With only
some of them set, the release fails, so that a half-configured repository cannot publish an unsigned build by mistake.

Add them under **Settings → Secrets and variables → Actions**. This needs a paid Apple Developer Program membership.

| Secret | Value |
| ------ | ----- |
| `DEVELOPER_ID_CERTIFICATE_P12` | A **Developer ID Application** certificate with its private key, exported from Keychain Access as `.p12`, then `base64 -i certificate.p12` |
| `DEVELOPER_ID_CERTIFICATE_PASSWORD` | The password chosen during that export |
| `NOTARY_KEY_P8` | An App Store Connect API key (**Users and Access → Integrations**), `base64 -i AuthKey_XXXXXXXXXX.p8` |
| `NOTARY_KEY_ID` | The key ID shown next to that key |
| `NOTARY_ISSUER_ID` | The issuer ID shown above the list of keys |

After the first notarized release, change the install steps in both READMEs and on the website: they say that Zoomies is
not notarized.

## Checking a download

```sh
gh attestation verify Zoomies-vX.Y.Z.zip --repo abylkhaiyrov/Zoomies
```
