<p align="center"><img src="Assets/ClipCove.png" width="88" alt="ClipCove"></p>
<h1 align="center">ClipCove</h1>
<p align="center">Press <kbd>⌥ V</kbd> to retrieve a clip, preview it with Space, or keep it on screen while you work.</p>
<p align="center"><a href="README.md">简体中文</a> · English　｜　macOS 14+　｜　<a href="LICENSE">MIT</a></p>

<p align="center">
  <a href="https://github.com/syq0228/ClipCove/releases/download/v1.3.0/ClipCove-arm64.dmg"><img src="Assets/README/arm64.svg" width="170" alt="Download v1.3.0 for Apple silicon"></a>
  <a href="https://github.com/syq0228/ClipCove/releases/download/v1.3.0/ClipCove-x86_64.dmg"><img src="Assets/README/x86_64.svg" width="170" alt="Download v1.3.0 for Intel Macs"></a>
</p>
<p align="center"><a href="https://github.com/syq0228/ClipCove/releases/tag/v1.3.0">Installers and checksums</a> · <a href="https://github.com/syq0228/ClipCove/releases">All releases</a></p>

> This guide shows **v1.3.0**. Downloads are available for Apple silicon and Intel Macs.

## Retrieve the previous item

Copy a paragraph, then a link. Put the cursor where you want the paragraph and press **⌥ V**. Use **↑ ↓** to select the paragraph, press **Return** to put it back on the clipboard, then paste with **⌘ V**. Clicking a card also restores it.

**Paste by number.** Press **1–9** to paste the corresponding item from the current category into the previous app. This works independently of automatic paste on selection. Without Accessibility access, use ⌘ V after the item is copied. To start a search with a digit, click Search or press **⌘ F**. Number shortcuts are inactive during searches and batch selection.

<p align="center"><img src="Assets/README/v1.3/history-en.png" width="360" alt="Full-height history with a starred link, Markdown, a formula, an image, Python, grouped files and rich text"></p>

- **Find a clip.** Type a keyword or switch All to Text, Image, File, Code, LaTeX or Favorites. Search highlights matches in the source text. Esc clears the query, then dismisses the panel.
- **Keep a clip handy.** Click its star or press **⌃ Return**. Starred items stay at the top and appear in Favorites. The source icon identifies the foreground app at copy time, which can be inaccurate for background copies.
- **Adjust the view.** Drag the short line below a card to change its height. Double-click to restore automatic sizing. Drag a panel edge to resize it, or restore full height in Preferences → Preview.

<details>
<summary>See the category picker and highlighted search results</summary>

<p align="center">
  <img src="Assets/README/v1.3/filters-en.png" width="42%" alt="The seven category choices">
  <img src="Assets/README/v1.3/search.png" width="42%" alt="Matching text, files and links for ClipCove">
</p>

</details>

## First launch and updates

Open the DMG, drag ClipCove into Applications and launch it. The clipboard icon in the menu bar opens history. To upgrade manually, quit the previous copy before replacing it. History and preferences live outside the app bundle.

The six-step tour covers first use. Upgrading to 1.3.0 opens a shorter tour covering filters, previews, stickers and batch paste. Click **Next** or press Return to advance. Use **Back** to revisit a step. Finishing, skipping or closing the tour dismisses it for that version. Replay the full tour in **Preferences → Updates → Take a tour**.

<p align="center">
  <img src="Assets/README/v1.3/welcome-en.png" width="48%" alt="First of six welcome steps">
  <img src="Assets/README/v1.3/upgrade-en.png" width="48%" alt="First of four update highlights">
</p>

## Preview and annotate a reference

With the search field empty, select an item and press **Space**. Press it again to close the preview. Click the **pin** in the upper right to keep the same window above other apps. Every history card has a pin, including plain and rich text, links, Markdown, math, code, images and files. A star affects the history list, while a pin creates a desktop sticker.

<p align="center">
  <img src="Assets/README/v1.3/latex.png" width="43%" alt="A rendered LaTeX document with the pin at the upper right">
  <img src="Assets/README/v1.3/sticker.png" width="48%" alt="The same reference pinned with its annotation toolbar open">
</p>

| Task | How |
| --- | --- |
| Pin the current clipboard | **⌥ 2** supports images, plain and rich text, and files. Long text may be truncated |
| Move or resize | Drag outside edit mode. Pinch or scroll to scale proportionally |
| Adjust opacity | **↑** increases opacity and **↓** decreases it. Control-scroll also works |
| Annotate | Press Space and choose a rectangle, ellipse, line, arrow, pencil, marker, mosaic, text or eraser. The second row shows the relevant width, color or font controls |
| Keep the result | Undo, redo, copy or save a PNG. The checkmark or Space hides the toolbar. Esc closes the sticker |

Edits leave the history item intact. Text, rendered documents and file previews become images of the visible area. Scroll to the right section first. Export size depends on the current canvas. Copy or save annotations before closing the sticker.

<details>
<summary>Sticker menu and a formula to try</summary>

<p align="center"><img src="Assets/README/v1.3/sticker-menu.png" width="320" alt="Right-click to edit, copy, save or close a sticker"></p>

Copy this line and switch to LaTeX with the search field empty. The card renders a fraction and a square root. Return restores the source.

```latex
$$\frac{a}{b}+\sqrt{x}$$
```

Markdown, common math expressions, selected LaTeX document structures and syntax highlighting work offline. Headings, tables, lists and matrices are supported. Use a TeX editor for complex macros, external files or exact pagination. Unsupported and oversized snippets may appear as source. ClipCove does not execute copied code.

</details>

## Edit a copy or paste several items

Right-click a text card and choose **Edit a copy** to save changes as a new plain-text item. Use **Copy as plain text** or **⇧ ⌘ P** to strip formatting. Normal retrieval preserves available RTF or HTML. The receiving app chooses the format.

<p align="center">
  <img src="Assets/README/v1.3/text-menu.png" width="40%" alt="Text commands on a Python card, shown in Chinese">
  <img src="Assets/README/v1.3/edit.png" width="53%" alt="Editing a copy of a Python snippet">
</p>

Click **Select**, click the text items you need and click **Done**. Both options follow the list from top to bottom, regardless of click order.

| Option | Result |
| --- | --- |
| Copy together | Joins snippets with line breaks. Paste once with ⌘ V |
| Sequential paste | Inserts the first snippet into the previous app immediately. Move to the next field and press **⌃ ⇧ V** for each remaining snippet |

<p align="center"><img src="Assets/README/v1.3/batch.png" width="260" alt="Batch options in Chinese, with Copy together above Sequential paste"></p>

Batch actions accept text only. Sequential paste and automatic paste require Accessibility access. Manual paste works without it.

## Images, files and folders

Copying image pixels saves the image data. Right-click to reveal an available source file or cached PNG. Pinning a file card shows an image file directly or a document thumbnail when available. Folders, groups and files without a preview appear as names.

Copying a file in Finder stores its path. If the file moves, changes name or disappears, copy it again.

A group of files appears as a grid. Right-click a thumbnail to reveal one file or the whole group, set the grid width or choose the number of columns. Return restores the entire group. Space previews the first item. macOS supplies thumbnails and falls back to file icons.

<p align="center"><img src="Assets/README/v1.3/files.png" width="346" alt="Finder and grid commands for a group of files, shown in Chinese"></p>

## History and privacy

The default limit is **100 items**. Choose a limit from 1 to 10,000. Duplicate copies merge. The oldest unstarred items leave first when the list fills up. Starred items count toward the limit, with one slot reserved for new content. The × on a card removes it even if starred. **Clear unpinned items** preserves starred items and the system clipboard.

Pause in the lower left before copying sensitive information, or pause for 5, 15 or 60 minutes. Resuming skips copies made during the pause. The Ignored list checks the foreground app. ClipCove skips some confidential and temporary clipboard types but cannot detect every secret. Rapid copies may fall between checks.

History stays in an **unencrypted** local SQLite file at `~/Library/Application Support/ClipCove/history.db`. ClipCove does not upload or sync clipboard content. Update checks contact GitHub.

<details>
<summary>Preferences, limits and permissions</summary>

Click the gear in the lower right or press **⌘ ,**. The main interface supports 21 languages. Some prompts and the tour use Chinese or English.

| Page | Controls |
| --- | --- |
| General | Language, appearance, panel side, launch at login, history limit, clear and quit |
| Actions | Global shortcut, automatic paste, permission checks, pause and timed resume |
| Preview | Maximum width from 320 to 1,200 pt, text and image heights, plain text and reset |
| Ignored | Pause while selected apps are active |
| Folders | Reveal history, image cache and downloaded updates in Finder |
| Updates | Automatic downloads, manual checks, releases and the tour |

<p align="center">
  <img src="Assets/README/v1.3/general-en.png" width="48%" alt="General preferences">
  <img src="Assets/README/v1.3/preview-en.png" width="48%" alt="Preview size and plain text controls">
</p>
<p align="center">
  <img src="Assets/README/v1.3/ignored-en.png" width="48%" alt="An example set of ignored apps">
  <img src="Assets/README/v1.3/folders-en.png" width="48%" alt="Local folders">
</p>
<p align="center">

  <img src="Assets/README/v1.3/updates-en.png" width="58%" alt="Check for updates and replay the tour">
</p>

</details>

## Keyboard reference

| Where | Keys | Action |
| --- | --- | --- |
| Global | ⌥ V | Toggle history. Alternatives include ⇧ ⌘ V, ⌃ ⌥ V and ⌥ ⌘ V |
| Global | ⌥ 2 / ⌃ ⇧ V | Pin clipboard / paste next item in a sequence |
| History | 1–9 / ⌘ F | Paste by number / search for digits |
| History | ↑ ↓ / Return | Select / restore |
| History | ⌃ Return / ⇧ ⌘ P | Toggle a star / copy plain text |
| History | ⌘ Delete | Delete selected item. Delete alone also removes it when search is empty |
| History | Esc / ⌘ Q | Clear search or dismiss / quit |
| History, preview, sticker | Space | Open preview, close preview or toggle annotation tools |

## Verify a download or build locally

Published DMGs are ad hoc signed and not notarized. Put the installer and matching checksum file together and run the appropriate command. The updater checks stable GitHub releases daily by default, verifies size and SHA-256, and waits for approval to install and restart.

```sh
shasum -a 256 -c SHA256SUMS.txt         # Apple silicon
shasum -a 256 -c SHA256SUMS-x86_64.txt  # Intel
```

Install Xcode or Command Line Tools. In a graphical login session, run the following from the repository root. Tests use a private pasteboard and temporary database. The shell architecture determines the output, either `build/ClipCove-arm64.dmg` or `build/ClipCove-x86_64.dmg`.

```sh
bash build.sh --test
```

### Signing a release

Local development builds use ad hoc signatures by default. These can change between builds, so macOS may stop recognizing a previously granted Accessibility authorization. For distribution, consistently sign updates with a Developer ID Application certificate from the same Apple Developer team and keep the bundle identifier unchanged. Users migrating from an older ad hoc build may still need to reauthorize it.

With the identity in your keychain, the release build enables the hardened runtime and a trusted timestamp. Submit the resulting distribution for Apple notarization and staple the ticket before publishing. Without a certificate, explicitly opt in to an unnotarized ad hoc release below. If Accessibility remains unavailable after an update despite the switch being on, remove ClipCove from System Settings → Privacy & Security → Accessibility, add the copy in Applications again and restart.

```sh
CLIPCOVE_ALLOW_ADHOC_RELEASE=1 bash build.sh --release
```

When a certificate is available, sign with the command below.

```sh
export CLIPCOVE_SIGNING_IDENTITY='Developer ID Application: Name (TEAMID)'
bash build.sh --release
```

ClipCove is an unofficial macOS port of [Walkercito/CopyClip](https://github.com/Walkercito/CopyClip/tree/7e60af586e96b6475036b6f666ca76d1ac4e7e73). It adapts the history service, content hashing and data models with an AppKit interface. See the [MIT license](LICENSE) and [KaTeX, Marked and highlight.js notices](Preview/NOTICE.txt).
