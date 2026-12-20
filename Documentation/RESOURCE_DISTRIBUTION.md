# Resource distribution review

The default local build and `WinShell-0.1.0-Local.dmg` contain the complete resource snapshot
from this Mac, including original Windows graphics, fonts, cursors, sounds, wallpapers,
themes, extracted icon groups and embedded shell artwork. No import or resource setup is
required when running that application. Nothing in this snapshot is replaced or redesigned.

Redistribution authorization has not been established for the files imported from Windows
11 Pro build 26100 or for user-supplied overrides. Inclusion in the local snapshot does not
relicense those files under WinShell's Apache license. Review separately before distributing:

| Resource family | Location inside Contents/Resources | Review needed |
| --- | --- | --- |
| Segoe UI, Segoe UI Variable, Fluent Icons and other fonts | WindowsAssets/raw/Windows/Fonts | Font application redistribution rights |
| Windows icons, File Explorer, Settings, Start and taskbar artwork | WindowsAssets/icons, WindowsAssets/embedded | Artwork and branding rights |
| Windows cursors and animated cursors | WindowsAssets/raw/Windows/Cursors | Redistribution rights |
| Wallpapers and Windows sounds | WindowsAssets/raw/Windows/Web, WindowsAssets/raw/Windows/Media | Redistribution rights |
| Windows themes, visual styles and source PE/PRI/MUN files | WindowsAssets/raw/Windows | Redistribution rights for original binaries and resources |
| Calculator and Terminal icons fetched by the existing importer | WindowsAssets/icons/web | Confirm original repository version, license notices and branding terms |
| User overrides and custom wallpaper, if present | Assets | Ownership or permission from the supplied asset's author |

Microsoft's font guidance distinguishes document embedding from app redistribution:
https://learn.microsoft.com/en-us/typography/fonts/font-faq
Upstream icon sources: https://github.com/microsoft/calculator and https://github.com/microsoft/terminal

`bash Scripts/package.sh --profile redistributable` is a separate release workflow. It includes
WinShell's code/artwork and any curated resource pack at `Resources/Redistributable`, whose
file-by-file license, source, bundled notice and SHA-256 records must appear in
`Resources/Redistribution.json`. It never reads personal Windows imports. CI uses this explicit
profile. The default local application and DMG retain all original resources.

Apple frameworks, macOS SF Symbols, installed macOS/third-party application icons and device
images remain operating-system or application-provided resources. WinShell does not copy
other installed applications into its bundle. Homebrew, Python, wimlib and sevenzip are not
needed to run the bundled shell; Python and wimlib are needed only to import another Windows
image, while Python and Xcode are build tools.
