# Releasing

1. Bump `CFBundleShortVersionString` (and `CFBundleVersion`) in `Resources/Info.plist`,
   add a section to `CHANGELOG.md`, update `Documentation/RELEASE_NOTES.md`.
2. Build locally and test the DMG on a clean user account:
   `bash Scripts/package.sh` → `dist/WinShell-<version>.dmg`, `.zip`, `.sha256`
3. Commit, then tag and push: `git tag v<version> && git push origin main v<version>`
4. GitHub Actions builds the DMG and creates a **draft** release with the files attached.
   Review it on GitHub and click **Publish release**.

## Signing (recommended before a public release)
Without a Developer ID the app is ad-hoc signed: users see "developer cannot be verified" on first
open, and macOS treats every update as a new app (background-item notice again, Accessibility
permission reset). With an Apple Developer account ($99/year):

- Local: `SIGN_ID="Developer ID Application: Name (TEAMID)" NOTARY_PROFILE=ws bash Scripts/package.sh`
  after `xcrun notarytool store-credentials ws --apple-id … --team-id … --password …`
- CI: add the secrets listed at the top of `.github/workflows/release.yml`.

## What must never be in the repository or the DMG
Anything imported from Windows media (icons, fonts, wallpapers, sounds, `.wim/.esd`). They are
imported at runtime into `~/Library/Application Support/WinShell/` (`WindowsAssets`, `Assets`) only.
