# Releasing

1. Bump `CFBundleShortVersionString` (and `CFBundleVersion`) in `resources/Info.plist`,
   add a section to `CHANGELOG.md`, update `docs/release-notes.md`.
2. For a full local snapshot: `bash scripts/package.sh` → `dist/WinShell-<version>-Local.dmg`,
   `.zip`, `.sha256`. Everything needed for the configured Windows appearance is bundled.
   Run `bash scripts/verify-package.sh` to mount, copy, relocate and test the actual packaged app
   with an empty resource state and a system-only PATH. Run `python3 -m unittest discover -s tests -v`
   and `bash scripts/compare-visual-resources.sh` for recovery, snapshot and rendering verification.
   For the separately reviewed release profile: `bash scripts/package.sh --profile redistributable`
   → `dist/WinShell-<version>.dmg`, `.zip`, `.sha256`.
3. Commit, then tag and push: `git tag v<version> && git push origin main v<version>`
4. GitHub Actions validates the separate redistributable profile and can create a **draft**.
   Upload the verified `*-Local.dmg`, `*-Local.zip` and `*-Local.sha256` from the complete local
   build to that draft. Remove obsolete resource-free attachments after verifying the full uploads.
   CI never overwrites existing draft assets. Review the draft and click **Publish release** manually.

For slow local uploads, `python3 scripts/upload-draft.py dist/WinShell-<version>-Local.dmg`
uploads checked, resumable parts and dispatches `assemble-draft.yml`. GitHub reconstructs the
byte-identical DMG, checks its signature and resource inventory, produces the ZIP and checksums,
and updates only the existing draft. Temporary parts and superseded attachments are removed
after all uploaded asset hashes match. This workflow never publishes a release.

## Signing (recommended before a public release)
Without a Developer ID the app is ad-hoc signed: users see "developer cannot be verified" on first
open, and macOS treats every update as a new app (background-item notice again, Accessibility
permission reset). With an Apple Developer account ($99/year):

- Local: `SIGN_ID="Developer ID Application: Name (TEAMID)" NOTARY_PROFILE=ws bash scripts/package.sh --profile redistributable`
  after `xcrun notarytool store-credentials ws --apple-id … --team-id … --password …`
- CI: add the secrets listed at the top of `.github/workflows/release.yml`.

## Resource profiles
The default `local` profile includes every file from the configured local `WindowsAssets` and
`Assets` folders and verifies a per-file SHA-256 inventory before signing. Portable appearance
defaults and a selected custom wallpaper are captured without exporting private recent-file lists,
session state, backups, developer source paths or logs. Existing destination preferences remain
higher priority. Users of the complete app need no import tools or resource configuration.

The `redistributable` profile reads no personal resource directory or preferences. Optional
approved assets belong in `resources/Redistributable`, recorded by relative path in
`resources/Redistribution.json` under `files`. Each entry requires `sha256`, `source`, `license`
and `notice` (the path of a license file also present in the pack). Unlisted files fail the build.
The pack accepts only `WindowsAssets/`, `Assets/` and `Licenses/` paths. CI uses this profile.
The complete snapshot is uploaded to the draft explicitly, after verification. Microsoft and
other original creators are credited in [credits.md](credits.md), in the app and in the DMG.
Imported Windows resources and installation media remain outside source control.

Build products are staged and signed outside synced Desktop folders, then retained in the
user's build cache. `build/WinShell.app` is a shortcut; packaged apps are real, self-contained
directories. The source installer resolves the shortcut before copying, preserving standalone
installation. `WINSHELL_ARCH=arm64|x86_64|universal` selects architectures; default is the host.
