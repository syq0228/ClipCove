<p align="center"><img src="https://raw.githubusercontent.com/syq0228/ClipCove/v1.0.4/Assets/ClipCove.png" width="108" alt="ClipCove"></p>
<h1 align="center">ClipCove</h1>
<p align="center">Press <kbd>Option V</kbd> to find text, screenshots and files you copied earlier.</p>
<p align="center"><a href="README.md">简体中文</a> · English　·　macOS 14+　·　MIT</p>

<p align="center">
  <a href="https://github.com/syq0228/ClipCove/releases/download/v1.0.4/ClipCove-arm64.dmg"><img src="https://raw.githubusercontent.com/syq0228/ClipCove/v1.0.4/Assets/README/arm64.svg" width="154" alt="Download Apple Silicon · arm64 DMG"></a>
  <a href="https://github.com/syq0228/ClipCove/releases/download/v1.0.4/ClipCove-x86_64.dmg"><img src="https://raw.githubusercontent.com/syq0228/ClipCove/v1.0.4/Assets/README/x86_64.svg" width="154" alt="Download Intel Mac · x86_64 DMG"></a>
</p>
<p align="center">
  <a href="https://github.com/syq0228/ClipCove/releases/tag/v1.0.4">Install guide and checksums</a>　·　<a href="https://github.com/syq0228/ClipCove/releases/tag/v1.0.1">Previous release v1.0.1</a>　·　<a href="https://github.com/syq0228/ClipCove/releases">All releases</a>
</p>

<p align="center">
  <img src="https://raw.githubusercontent.com/syq0228/ClipCove/v1.0.4/Assets/README/light.png" width="48%" alt="Light mode with a pinned note, image and file previews">
  <img src="https://raw.githubusercontent.com/syq0228/ClipCove/v1.0.4/Assets/README/dark.png" width="48%" alt="Dark mode with matching text and filenames highlighted">
</p>
<p align="center"><sub>Light · Browse history and previews　　 Dark · Search text and filenames</sub></p>

ClipCove lives in the Mac menu bar. Type to filter your history, press **Return** to copy a result, then **Command-V** to paste. Pin favorites and keep your history on your Mac. The interface is in Simplified Chinese.

**New in v1.0.4** · Press **Option-V** to open the panel along the left edge of the display under your pointer. It fills the available height by default. Drag the bottom edge to resize it. ClipCove remembers the height. To reset it, open the gear menu and select **窗口高度：铺满左侧**.

## Install

1. Check  → **About This Mac**. Choose **Apple Silicon** for M-series chips or **Intel Mac** for Intel processors. The Intel build was tested under Rosetta only.
2. Open the disk image, drag ClipCove to Applications and launch it from there.
3. Allow clipboard access if prompted. Click the clipboard icon in the menu bar to open the panel.

The provided build is ad hoc signed and has no Apple notarization. macOS may block it on another Mac. You can review the source and build locally. Quit any running copy of CopyClip first to free the shortcut. ClipCove uses separate preferences and storage and does not import older history.

## Controls

| Action | Default shortcut |
| --- | --- |
| Show or hide the panel | Option-V |
| Search | Type text or a filename |
| Move through results | Up / Down |
| Copy a result | Return or click |
| Paste in the previous window | Command-V |
| Toggle a pin | Control-Return or the pin button |
| Delete the selection | Command-Backspace, or Backspace with an empty search |
| Clear search, then hide the panel | Escape |

Open the gear menu to pause recording, change the shortcut or theme, or launch at login. Optional automatic paste is off by default. It requires Accessibility permission and may be ignored by some apps.

## Data and privacy

- **Text and images.** Plain text, HTML with a text fallback and common image formats are supported. Directly copied images take precedence over text and are stored as static PNGs. Combined text and HTML are limited to 4 MB. Stored PNGs are limited to 32 MB and 40 megapixels.
- **Finder items.** Only local paths are stored for files and folders. Previews read the originals on demand. Groups show up to four previews. Unsupported formats use file icons. Moving, renaming or deleting the originals can break a saved selection.
- **Retention.** The limit defaults to 100 entries including pins. Choose 1–10,000 in the gear menu, above the current pin count. Duplicates are merged. The oldest unpinned items expire first. Reducing the limit prompts for confirmation before deleting entries. Clearing history keeps pins.
- **Storage.** History is an unencrypted SQLite database at `~/Library/Application Support/ClipCove/history.db`. The app has no upload or sync feature. Thumbnails are cached in memory and macOS Quick Look may maintain its own cache. Some concealed and transient items are skipped. Pause recording before copying sensitive information since secrets are not always marked. Polling every 0.45 seconds may miss rapid changes.

## Build and test

Use an Apple silicon or Intel Mac with Apple Command Line Tools or Xcode. The project uses Objective-C++, C++20, AppKit, ImageIO, Quick Look and system SQLite. No third-party packages are required. Run this command from the repository root.

```sh
bash build.sh --test
```

The script builds in a temporary directory and uses a private pasteboard and temporary database for tests. Run it in a graphical login session. The shell architecture determines the output, either `build/ClipCove-arm64.dmg` or `build/ClipCove-x86_64.dmg`. To skip tests, use `bash build.sh`.

To uninstall, disable launch at login, quit ClipCove and move the app to the Trash. Remove the data directory above only if you also want to discard your history.

## Credits and license

ClipCove is an unofficial macOS port of [Walkercito/CopyClip](https://github.com/Walkercito/CopyClip/tree/7e60af586e96b6475036b6f666ca76d1ac4e7e73). It adapts the original history service, content hashing and data models with a native macOS interface, platform integration and a new icon. Distributed under the [MIT License](LICENSE). Keep the original copyright and license notice when redistributing.
