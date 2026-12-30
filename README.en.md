<p align="center"><img src="https://raw.githubusercontent.com/syq0228/ClipCove/v1.1.6/Assets/ClipCove.png" width="108" alt="ClipCove"></p>
<h1 align="center">ClipCove</h1>
<p align="center">Press <kbd>Option V</kbd> to find text, screenshots and files you copied earlier.</p>
<p align="center"><a href="README.md">简体中文</a> · English　·　v1.2.2　·　macOS 14+　·　MIT</p>

<p align="center">
  <a href="https://github.com/syq0228/ClipCove/releases/download/v1.2.2/ClipCove-arm64.dmg"><img src="https://raw.githubusercontent.com/syq0228/ClipCove/v1.2.2/Assets/README/arm64.svg" width="154" alt="Download Apple Silicon · arm64 DMG"></a>
  <a href="https://github.com/syq0228/ClipCove/releases/download/v1.2.2/ClipCove-x86_64.dmg"><img src="https://raw.githubusercontent.com/syq0228/ClipCove/v1.2.2/Assets/README/x86_64.svg" width="154" alt="Download Intel Mac · x86_64 DMG"></a>
</p>
<p align="center">
  <a href="https://github.com/syq0228/ClipCove/releases/tag/v1.2.2">Install guide and checksums</a>　·　<a href="https://github.com/syq0228/ClipCove/releases/tag/v1.1.6">Previous release v1.1.6</a>　·　<a href="https://github.com/syq0228/ClipCove/releases">All releases</a>
</p>

> **v1.2.2** introduces dedicated preferences, 21 interface languages and content-sized history cards.

## 🖥️ Interface

<p align="center"><img src="Assets/README/v1.2/history.png" width="354" alt="Actual vertical clipboard history with wrapped text and large image previews"></p>

<p align="center"><sub>Captured from v1.2.1 using the user's supplied images and text.</sub></p>

## ⚙️ Preferences

<p align="center"><img src="Assets/README/v1.2/settings-0.png" width="404" alt="General preferences in v1.2.2"></p>

| Page | Controls |
| --- | --- |
| 🎛️ General | Language, appearance, panel side, login and history limit |
| ⌨️ Actions | Shortcut, auto-paste, permissions and pause timers |
| 🖼️ Preview | Maximum width, text and image heights, plain text mode |
| 🚫 Ignored | Pause capture while selected apps are in the foreground |
| 📁 Folders | Open history, image cache and update folders |
| 🔄 Updates | Automatic and manual update checks |

<details><summary>🔍 More preferences screenshots</summary>

<p align="center"><img src="Assets/README/v1.2/actions-en.png" width="404" alt="Actions settings in English from v1.2.0"></p>
<p align="center"><img src="Assets/README/v1.2/settings-2.png" width="404" alt="Preview settings in v1.2.2"></p>
<p align="center"><img src="Assets/README/v1.2/settings-4.png" width="404" alt="Local folder settings in v1.2.2"></p>
<p align="center"><img src="Assets/README/v1.2/settings-5.png" width="404" alt="Update settings in v1.2.2"></p>

</details>

## 🌐 21 interface languages

Press **Option-V**, then choose **⚙️ → General → Language**. Follow the system language or choose one directly. The main interface and preferences update immediately.

简体中文 · 繁體中文 · English · 日本語 · 한국어 · Français · Deutsch · Español · Português · Italiano · Русский · Nederlands · Türkçe · Polski · Українська · Tiếng Việt · Bahasa Indonesia · ไทย · हिन्दी · العربية · Svenska

Some detailed prompts currently use Chinese or English. The written guides are available in [简体中文](README.md) and [English](README.en.md).

**LaTeX** · Preview titles, paragraphs, equations and tables in one card. [Try the example](#latex-document-fragments)

[Preview types](#offline-text-previews) · [Original paths and cache](#reveal-the-original-in-finder) · [Shortcuts](#keyboard-shortcuts)

## Preferences

Press Option-V and click the lower-right gear, or press Command-comma. General controls language, appearance, side, login and history. Actions includes the shortcut, paste, permissions and pause timers. Preview controls width, text and image height limits and plain text display. Ignored lists foreground exclusions. Folders opens the local history, image cache and update directories. Updates includes version and download controls.

The panel and preferences support 21 languages and follow the system by default. Some detailed prompts use Chinese or English. The default panel is 354 pt wide with a 342 pt content area. Text wraps and grows up to 200 pt by default. Images scale proportionally up to 320 pt by default. Manual heights take priority. Double-click the grip to restore automatic layout.

## 1.1.7

- New clips preserve selection. Pinning reserves one rolling slot, including for legacy all-pinned histories.
- Right-click text to inspect the full source or override its preview. GFM tables, task lists, strikethrough and mixed fraction/matrix previews are supported.
- Pause for 5, 15 or 60 minutes or exclude foreground applications. This uses the foreground app at polling time and cannot identify every background source.
- New image sources use metadata checks before revealing originals. Changed files use saved pixels.
- History remains unencrypted. The updater attempts rollback on confirmed launch failure or early exit, without replacing a running application.

## Find and reuse a clip

1. **Open** the panel with <kbd>Option V</kbd> or the clipboard icon in the menu bar. It appears on the left of the display under the pointer. On first use, copy something new.
2. **Search** by typing part of the text or a filename. Matches are case-insensitive and highlighted. Press ↑ or ↓ to navigate. Search uses text and displayed names, not OCR or the contents of files.
3. **Paste** by pressing Return or clicking a card, then pressing <kbd>Command V</kbd> in the original app. To combine the two steps, enable **选中后自动粘贴** in the gear menu.

Clicking outside dismisses the panel without changing the clipboard or pulling focus away from the click target. Menus, alerts and live window resizing are protected from accidental dismissal. A new invocation clears the search.

## Install or upgrade

Open  → **About This Mac**. Choose Apple Silicon for M-series chips or Intel Mac for Intel processors. Both require macOS 14 or later. The interface is in Simplified Chinese.

1. Download the appropriate DMG. Quit any running copy of ClipCove from the gear menu.
2. Open the disk image, drag ClipCove into Applications, choose Replace when upgrading and launch it from Applications.
3. Review the first-run permissions. ClipCove retains its local history and preferences. The separate CopyClip app uses a different database. Quit it to avoid shortcut conflicts. Its history is not imported.

> Both builds are ad hoc signed and unnotarized. macOS may block launch. You can review and build the source locally. The Intel build was tested under Rosetta only.

## Captured content and previews

### Offline text previews

Copy a snippet and press **Option-V**. The label under the icon shows the detected type. Drag the bottom grip to expand the card. Return restores the original content, including formula source, Markdown markers, line breaks and indentation.

| Detected type | Preview | Examples and behavior |
| --- | --- | --- |
| LaTeX | Math and document previews | `$$\frac{a}{b}+\sqrt{x}$$` shows a fraction and a radical. Common scripts, sums and integrals are supported |
| Markdown | Headings, bold, lists, tables and code blocks | Try `## Plan` and `**important**`. Also supports quotes, inline code and some inline math |
| Python, C, C++, Java | Syntax highlighting | Recognizes patterns like `def`, `#include`, `std::` and `System.out.println`. Monospaced text distinguishes keywords, strings and comments |
| JavaScript, TypeScript, Swift | Syntax highlighting | Looks for declarations, arrow functions, type annotations and imports such as `import SwiftUI` |
| HTML, CSS, XML | Markup and syntax highlighting | Highlights tags, attributes, selectors and values. HTML source differs from styled text selected on a page |
| JSON, YAML, SQL | Structured highlighting | Detects valid JSON objects and arrays, multiline YAML mappings and statements like `SELECT … FROM`. Keeps existing indentation |
| Rust, Go, PHP, Ruby, Bash, C# | Syntax highlighting | Examples include `fn`, `fmt.Print`, `<?php`, `puts`, `git status` and `Console.WriteLine`. Scripts are never executed |
| Links and email addresses | Dedicated icons and labels | A standalone URL or address gets a label. Restoring it does not open a site or send email |
| Rich text | Font and style preview | Uses RTF or HTML with a plain-text fallback. The receiving app chooses the paste format |
| Plain text | Original text | Unrecognized content gets a text label. Long previews show an excerpt while retaining the full saved text |

**Math input.** Use `$…$`, `$$…$$`, `\(…\)` or `\[…\]`. Some bare math commands are detected too. KaTeX typesets supported expressions without compiling full TeX documents. Expand the card or widen the panel for large expressions.

**Source view.** Searching shows the matching source. Clear the query to restore rendering. Detection mainly uses the first 4,096 characters. Short or ambiguous snippets can be misclassified. Text over 24,000 characters, unsupported syntax and failed renders fall back to text. KaTeX, Marked and highlight.js run offline. ClipCove does not execute snippets or fetch external Markdown images.

### LaTeX document fragments

Copy the snippet, press **Option-V**, clear the search and drag the bottom grip down. Look for the author, today's date, the inline fraction and the three-column table. **Return restores the original source**, including `\today`, line breaks and backslashes.

```latex
\title{My first \LaTeX document}
\author{Alex}
\date{\today}
\maketitle

\section{Scores}
The average score is $\frac{90+86}{2}=88$.

\begin{tabular}{|l|c|r|}
\hline
Name & Age & Score \\
\hline
Alex & 20 & 90 \\
\hline
\end{tabular}
```

| Type | Supported examples |
| --- | --- |
| Structure | `\title`, `\author`, `\date`, `\maketitle`, abstracts, chapters, sections and paragraphs. Basic Beamer frames and blocks |
| Prose and lists | Bold, italics, underline, strikeout, scripts, simple colors, quotations and nested `itemize`, `enumerate` and `description` lists |
| Math | Inline and display math, `equation`, `align`, `gather`, `cases`, matrices, arrays and simple math macros |
| Tables | Basic `tabular`, `tabularx` and `longtable` layouts, left/center/right alignment, borders, booktabs rules and `\multicolumn` |
| Papers and code | Theorems, lemmas, proofs, captions, citation keys and `verbatim`, `lstlisting` and `minted` blocks |

**Scope.** Standalone fenced blocks labeled `latex`, `tex` or `math` also work. Some extra line-ending backslashes from chat exports are normalized for display only. For long documents, copy the section you want to inspect.

The offline preview approximates layout without running TeX, loading packages or opening external files. Graphics show filenames and references show keys. Use a TeX editor for pagination, numbering, complex macros and TikZ diagrams. Unsupported fragments may appear as source.

### Text, links and formatted paste

- **Plain text and URLs** are searchable. A long entry shows an excerpt, but selecting it restores the full saved text.
- **RTF from Word and other apps** can show fonts, color, bold, italics, underlines and strikethrough. The preview limits type size to 11–18 pt. ClipCove restores the original RTF alongside plain text, so the preview size does not change the saved font size.
- **HTML with fallback text** supports common inline styles. The preview does not fetch external web resources. Complex layouts, missing fonts and mismatched text may fall back to simpler previews. The receiving app chooses which available format to paste.
- **Recopying the same text** updates its formatting and retains pin state and card height. If the source only provided plain text, the original style cannot be inferred. Recopy older entries from the source app to capture missing formats.

Text, RTF and HTML share a 4 MB limit. Plain text takes priority, followed by RTF and then HTML if they fit. Plain text above the limit is skipped. Large HTML may have a plain preview.

### Screenshots, files and folders

| What you copy | Card preview | What is stored |
| --- | --- | --- |
| Screenshot or image pixels | Thumbnail and pixel dimensions | Static PNG, up to 32 MB and 40 megapixels |
| Image file in Finder | Thumbnail and filename | Local path |
| PDF, Word, Excel, PowerPoint | First page, document, spreadsheet or slide | Local path |
| Video, RTF, Markdown, CSV, TXT | Video frame or system preview | Local path |
| Folder, ZIP, DMG and other files | System icon or Quick Look thumbnail | Local path |
| Multiple Finder items | Count, names and a paginated, adjustable thumbnail grid | All selected paths |

**File grids.** Drag the right edge to resize the panel. Right-click a group to set its preview width and column count (automatic or 1–12, subject to available space). Each group remembers both settings. Drag the bottom grip for 150–480 pt or double-click to return to 210 pt. Use the arrows to page through thumbnails. Selecting the card restores all files.

### Reveal the original in Finder

Right-click a file or image card, or use a two-finger click, and choose **在访达中显示** (Show in Finder). Finder selects the item in its folder without launching it or changing the clipboard. Press **Option-Command-P** in Finder to toggle the path bar.

| Entry | What Finder selects |
| --- | --- |
| Single file, folder or image copied in Finder | The original at its recorded path. Hover over the thumbnail to see the path. Recopy moved or renamed items |
| Multiple files | Right-click a thumbnail to reveal that item. 在访达中显示全部文件 reveals the whole group across pages. If some are missing, you can reveal the remaining items |
| Image pixels with a local source | The readable original when available. 在访达中显示缓存图片 selects the saved PNG instead |
| Screenshots, web images without local paths, older pixel entries or inaccessible image sources | A PNG generated on demand from the saved image |

Use **Shift-Command-G** to visit `~/Library/Caches/app.clipcove.mac/Images/`. The cache can be recreated while the image remains in history. Removing an entry clears its cached PNG. Copy it elsewhere to keep it. Finder file entries store only paths, so a lost original cannot be reconstructed from a thumbnail. Text, URLs and code have no source-file action.

<p align="center">
<img src="https://raw.githubusercontent.com/syq0228/ClipCove/v1.1.6/Assets/README/expanded.png" width="49%" alt="Expanded PDF with video, Word, PowerPoint and Excel entries">
<img src="https://raw.githubusercontent.com/syq0228/ClipCove/v1.1.6/Assets/README/group.png" width="47%" alt="Four-file grid, RTF, CSV, Markdown, TXT, DMG and folder">
</p>

Press <kbd>Control Shift Command 4</kbd> to capture a selection to the clipboard. Copying a file in Finder stores a reference, not a backup. After moving, renaming or deleting an original, copy it again. If an item in a group is missing, ClipCove leaves the current clipboard unchanged.

Previews depend on macOS decoders, Quick Look providers and file contents. A system icon appears if no thumbnail is available. RTF with text takes priority over a bitmap. Otherwise an available image takes priority over ordinary text.

<details>
<summary>See ten image file formats side by side in the list</summary>

<p align="center"><img src="https://raw.githubusercontent.com/syq0228/ClipCove/v1.1.6/Assets/README/formats.png" width="370" alt="PNG, JPEG, HEIC, HEIF, GIF, TIFF, BMP, WebP, AVIF and SVG files in ClipCove"></p>

These files use the same ClipCove icon for comparison. GIF thumbnails are static. Copying image pixels differs from copying an image file in Finder.

</details>

## Customize the panel

| Control | How to use it | Behavior |
| --- | --- | --- |
| Panel height | Drag the bottom edge. Choose 窗口高度：铺满左侧 to reset | Remembers the height. The default fills the area between the menu bar and Dock |
| Shared preview width | Choose 默认预览宽度. Drag the slider or enter a number and save | 320–1200 pt, default 342 pt. Cancel restores the previous width. Narrow displays limit it automatically |
| Individual card (except file groups) | Drag the short line at the bottom of a card. Double-click to reset | 76–480 pt manually, automatic by default. Persists through search, pinning and restarts |
| Appearance | Choose 跟随系统, 深色 or 浅色 | Follow the system, dark or light |

<p align="center"><img src="https://raw.githubusercontent.com/syq0228/ClipCove/v1.1.6/Assets/README/width.png" width="296" alt="Width slider, numeric input and reset button"></p>

Taller text cards wrap across multiple lines. At 150 pt, image and file cards place a large preview above the title. Below 60 pt the timestamp disappears. The panel has 6 pt side margins and a 4 pt scrollbar thumb with a wider drag target. A persistent scrollbar takes 8 pt of list width.

## History and privacy

<p align="center"><img src="https://raw.githubusercontent.com/syq0228/ClipCove/v1.1.6/Assets/README/limit.png" width="302" alt="History limit set to 100"></p>

- **Deduplicate and pin.** Repeated copies merge. Click the pin, Control-click a card or press Control-Return to toggle a pin. Pins stay at the top. Oldest unpinned entries are evicted first.
- **Capacity.** Choose 历史记录上限 to set 1–10,000 entries, including pins. The default is 100. The limit must exceed the pin count. Reducing capacity requires confirmation if entries would be deleted.
- **Delete or clear.** The × on a card removes that item, even if pinned. The trash button asks before clearing all unpinned entries. Pins and the current clipboard remain intact. The circled × at the top hides the panel.
- **Pause.** Click the lower-left pause button or choose 暂停记录 in Preferences → Actions before copying sensitive material. The menu bar icon changes to a pause symbol. 继续记录 resumes capture without importing what you copied while paused.
- **Storage.** History resides in an unencrypted SQLite database at `~/Library/Application Support/ClipCove/history.db`. ClipCove does not upload or sync clips. Thumbnails are cached in memory. Quick Look may maintain its own cache. Some concealed, temporary and autogenerated items are ignored, but secrets are not always marked. Polling every 0.45 seconds can miss rapid changes.

## Permissions, login and updates

<p align="center"><img src="https://raw.githubusercontent.com/syq0228/ClipCove/v1.1.6/Assets/README/permissions.png" width="264" alt="Permissions dialog with recheck and system settings options"></p>

**Permissions.** First launch checks clipboard access and requests Accessibility. macOS controls when prompts appear. You can paste manually without Accessibility. Use 权限管理 to recheck access or open System Settings. If a grant stops working after an upgrade, review ClipCove under Privacy & Security → Accessibility.

**Auto-paste.** Granting permission does not enable this option. With 选中后自动粘贴 enabled, ClipCove tries Command-V after the original app regains focus, provided the clipboard has not changed. Some apps ignore simulated keys. Paste manually in those apps.

**Launch at login.** Enable 登录时启动 to keep ClipCove in the menu bar after login. Approve the login item in System Settings if prompted. Uncheck it to disable. Click outside to hide the panel or choose 退出 ClipCove to quit.

**Updates.** By default, ClipCove checks [GitHub Releases](https://github.com/syq0228/ClipCove/releases/latest) daily while running. It downloads a newer stable DMG for the machine and checks its size and SHA-256. Choose 安装并重新启动 to install and relaunch or 稍后 to defer. Turning off 自动检查并下载更新 leaves manual checks available under 检查更新. Requests contain no clipboard data. Use the release page if your installed version lacks the updater, the check fails or the installation directory is read-only.

## Keyboard shortcuts

| Action | Keys |
| --- | --- |
| Show or hide | Option-V. Alternatives in settings include Shift-Command-V, Control-Option-V and Option-Command-V |
| Search and navigate | Type, then ↑ or ↓ |
| Restore and paste | Return or click, then Command-V |
| Toggle pin | Control-Return |
| Remove selected item | Command-Delete. With an empty search, Delete or Forward Delete also works |
| Clear search and dismiss | Escape. Press again to hide after clearing |
| Quit | Command-Q with the panel active |

### Verify a download

Save the DMG and matching checksum file together. In that directory run the command for your chip. Look for `OK`.

```sh
shasum -a 256 -c SHA256SUMS.txt         # Apple silicon
shasum -a 256 -c SHA256SUMS-x86_64.txt  # Intel
```

## Build and test


Use an Apple silicon or Intel Mac with Apple Command Line Tools or Xcode. The project uses Objective-C++, C++20, AppKit, ImageIO, Quick Look and system SQLite. Preview dependencies and their licenses are bundled in Preview/. Run this command from the repository root.

```sh
bash build.sh --test
```

The script builds in a temporary directory and uses a private pasteboard and temporary database for tests. Run it in a graphical login session. The shell architecture determines the output, either `build/ClipCove-arm64.dmg` or `build/ClipCove-x86_64.dmg`. To skip tests, use `bash build.sh`.

To uninstall, disable launch at login, quit ClipCove and move the app to the Trash. Remove the data directory above only if you also want to discard your history.

## Credits and license

ClipCove is an unofficial macOS port of [Walkercito/CopyClip](https://github.com/Walkercito/CopyClip/tree/7e60af586e96b6475036b6f666ca76d1ac4e7e73). It adapts the original history service, content hashing and data models with a native macOS interface, platform integration and a new icon. Distributed under the [MIT License](LICENSE). Keep the original copyright and license notice when redistributing.
