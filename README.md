<p align="center"><img src="Assets/ClipCove.png" width="88" alt="ClipCove"></p>
<h1 align="center">ClipCove</h1>
<p align="center">按 <kbd>⌥ V</kbd> 找回之前复制的内容，按空格预览，把需要对照的资料贴在桌面上。</p>
<p align="center">简体中文 · <a href="README.en.md">English</a>　｜　macOS 14+　｜　<a href="LICENSE">MIT</a></p>

<p align="center">
  <a href="https://github.com/syq0228/ClipCove/releases/download/v1.3.0/ClipCove-arm64.dmg"><img src="Assets/README/arm64.svg" width="170" alt="下载 v1.3.0 Apple 芯片版"></a>
  <a href="https://github.com/syq0228/ClipCove/releases/download/v1.3.0/ClipCove-x86_64.dmg"><img src="Assets/README/x86_64.svg" width="170" alt="下载 v1.3.0 Intel 版"></a>
</p>
<p align="center"><a href="https://github.com/syq0228/ClipCove/releases/tag/v1.3.0">安装包与校验文件</a> · <a href="https://github.com/syq0228/ClipCove/releases">全部版本</a></p>

> 本页展示 **v1.3.0** 实际界面。安装包支持 Apple 芯片与 Intel Mac。

## 找回上一条复制的内容

先复制一段文字，再复制一个链接。回到要粘贴的位置，按 **⌥ V** 打开历史。用 **↑ ↓** 选中刚才的文字，按 **回车** 取回，再按 **⌘ V** 粘贴。也可以直接点卡片。

**按数字直接粘贴。** 打开历史后，按 **1–9** 会把当前分类对应编号的内容粘贴到原应用。数字键独立于「选中后自动粘贴」，需要辅助功能权限。未授权时会先取回到剪贴板，可按 ⌘ V 手动粘贴。要搜索以数字开头的内容，先点击搜索框或按 **⌘ F**。输入搜索词或多选时，数字键不会触发粘贴。

<p align="center"><img src="Assets/README/v1.3/history.png" width="360" alt="全高历史侧栏，依次展示星标链接、Markdown、公式、图片、Python、文件组和富文本"></p>

- **找一条记录**　输入关键词，或把「全部」切换到文本、图片、文件、代码、LaTeX 或收藏。搜索时会显示原文并标出命中位置。按 Esc 清空搜索，再按一次收起侧栏。
- **留在列表顶部**　点星标，或按 **⌃ 回车**。所有星标记录都能从「收藏」找到。卡片上的应用图标来自复制时的前台应用，后台复制时可能不准确。
- **看得更多**　拖动卡片底部的短横线调整高度，双击恢复自动高度。拖动侧栏边缘调整宽度或高度，在「偏好设置 → 预览」中可恢复全高。

<details>
<summary>查看分类菜单与关键词搜索</summary>

<p align="center">
  <img src="Assets/README/v1.3/filters.png" width="42%" alt="展开全部分类">
  <img src="Assets/README/v1.3/search.png" width="42%" alt="输入 ClipCove 后高亮匹配的链接、文字和文件">
</p>

</details>

## 首次使用和升级

打开 DMG，把 ClipCove 拖入「应用程序」后启动。菜单栏里的剪贴板图标也能打开历史。升级前先退出旧版，再替换应用。历史与偏好设置保存在应用包之外。

首次使用会显示六步导览。升级到 1.3.0 时，会用四步介绍分类与收藏、空格预览、桌面贴图和批量粘贴。用「上一步」「下一步」翻页，或者按回车继续。完成、跳过或关闭后，同一版本不再自动弹出。随时可以从 **偏好设置 → 更新 → 功能导览** 重新打开完整教程。

<p align="center">
  <img src="Assets/README/v1.3/welcome.png" width="48%" alt="首次使用，六步导览的第一步">
  <img src="Assets/README/v1.3/upgrade.png" width="48%" alt="更新后的四步新功能介绍，第三步讲解贴图">
</p>

## 预览、贴图和标注

清空搜索框，选中记录，按一次**空格**打开预览，再按一次关闭。点预览右上角的**图钉**，当前窗口就会留在原处，切换应用仍可看见。所有卡片都可以直接点图钉，包括文字、链接、富文本、Markdown、公式、代码、图片和文件。星标管历史排序，图钉管桌面显示。

<p align="center">
  <img src="Assets/README/v1.3/latex.png" width="43%" alt="LaTeX 预览右上角的图钉">
  <img src="Assets/README/v1.3/sticker.png" width="48%" alt="同一份公式和表格贴住后，按空格显示标注工具栏">
</p>

| 想做什么 | 在贴图上操作 |
| --- | --- |
| 直接贴出剪贴板内容 | 按 **⌥ 2**，支持图片、文字、富文本和文件。长文贴图可能只显示前面一部分 |
| 移动、缩放 | 退出编辑后拖动贴图。捏合触控板或滚动滚轮可等比缩放 |
| 调整透明度 | **↑** 加深，**↓** 变淡，也可按住 Control 滚动 |
| 标注 | 按空格，选矩形、椭圆、直线、箭头、画笔、马克笔、马赛克、文字或橡皮擦。第二排会随工具显示粗细、颜色或字体 |
| 保留结果 | 用工具栏撤销、重做、复制或另存为 PNG。点勾或按空格收起工具栏，按 Esc 关闭贴图 |

贴图的修改不会覆盖历史原件。文字、网页排版和文件贴图使用当前可见区域，长文先滚到需要的位置。复制与导出使用当前画布尺寸，关闭前请保存需要保留的批注。

<details>
<summary>查看贴图右键菜单，试一段可渲染的公式</summary>

<p align="center"><img src="Assets/README/v1.3/sticker-menu.png" width="320" alt="右键贴图可编辑、复制、另存或关闭"></p>

复制下面一行，清空搜索框，切到 LaTeX 分类即可看到分式和根号。按回车取回的仍是原始代码。

```latex
$$\frac{a}{b}+\sqrt{x}$$
```

Markdown、常见数学公式、部分 LaTeX 文档结构和代码高亮都在本机完成。支持标题、列表、表格、矩阵等常见结构。复杂宏、外部文件和精确分页需要 TeX 编辑器。无法识别或卡片内容过长时会显示原文。预览不会执行复制的代码。

</details>

## 修改文字，或一次粘贴多条

右键点文字卡片，选「编辑副本」可以把改动保存成新的纯文本记录。只想去掉网页或 Word 样式时，选「复制为纯文本」或按 **⇧ ⌘ P**。正常取回富文本会保留可用的 RTF 或 HTML，最终样式取决于接收应用。

<p align="center">
  <img src="Assets/README/v1.3/text-menu.png" width="40%" alt="代码分类中的文字右键菜单">
  <img src="Assets/README/v1.3/edit.png" width="53%" alt="编辑 Python 片段的纯文本副本">
</p>

如果要把几段内容放进同一份笔记，点「多选」，逐条点选文字，再点「完成」。处理顺序是列表从上到下，与点击先后无关。

| 选择 | 结果 |
| --- | --- |
| 合并复制 | 将各段用换行连接，按一次 ⌘ V 粘贴全文 |
| 连续粘贴 | 立即向之前的应用粘贴第一条。把光标移到下一个位置，按 **⌃ ⇧ V** 继续 |

<p align="center"><img src="Assets/README/v1.3/batch.png" width="260" alt="多选完成后可合并复制或连续粘贴"></p>

多选只处理文字。连续粘贴和选中后自动粘贴需要辅助功能权限。手动取回再粘贴无需此权限。

## 图片、文件与文件夹

复制图片本身时，ClipCove 保存图像数据。右键可在访达中显示可用的来源文件或缓存 PNG。直接点文件卡片的图钉，图片文件会贴出原图，单个文档优先使用系统缩略图，文件夹、文件组或无法预览的文件会显示名称。

在访达里复制文件时，ClipCove 记录原路径。文件被移动、改名或删除后，需要重新复制。

一次复制多个文件会生成一张网格卡片。右键点缩略图可以定位单个文件、显示整组、调整组宽度和每行文件数。按回车取回整组，空格预览第一项。缩略图由 macOS 提供，无法预览时显示文件图标。

<p align="center"><img src="Assets/README/v1.3/files.png" width="346" alt="多文件网格的访达定位、组宽和列数菜单"></p>

## 记录范围和隐私

历史默认保留 **100 条**，可设为 1–10,000 条。重复复制会合并，超出上限时先移除最旧的未置顶记录。星标记录占用名额，至少要为新内容留一个位置。卡片右侧的 × 会删除该条，包括已加星的记录。「清空未置顶记录」会保留星标和系统剪贴板。

复制敏感信息前，可以点侧栏左下角暂停，或选择定时暂停 5、15、60 分钟。恢复后不会补录暂停期间的内容。「忽略」按前台应用生效。ClipCove 会跳过部分带保密或临时标记的内容，但无法识别所有密码。极短时间内连续复制可能漏掉中间项。

历史数据库位于 `~/Library/Application Support/ClipCove/history.db`，以**未加密**的 SQLite 文件保存在本机。ClipCove 不同步或上传剪贴板内容。更新检查会连接 GitHub。

<details>
<summary>展开查看偏好设置、历史上限与权限管理</summary>

点历史面板右下角的齿轮，或按 **⌘ ,**。主界面提供 21 种语言，部分提示和导览使用中文或英文。

| 页面 | 可以调整的内容 |
| --- | --- |
| 通用 | 界面语言、外观、左右停靠、登录启动、历史上限、清理与退出 |
| 操作 | 打开历史的快捷键、自动粘贴、权限管理、暂停和定时恢复 |
| 预览 | 默认最大宽度 320–1,200 pt、文字和图片的最大高度、纯文本显示 |
| 忽略 | 选中应用在前台时暂停记录 |
| 文件夹 | 打开历史、图片缓存和更新包所在目录 |
| 更新 | 自动检查并下载、手动检查、打开发布页、重看导览 |

<p align="center">
  <img src="Assets/README/v1.3/general.png" width="48%" alt="通用设置">
  <img src="Assets/README/v1.3/preview.png" width="48%" alt="预览宽高与纯文本选项">
</p>
<p align="center">
  <img src="Assets/README/v1.3/ignored.png" width="48%" alt="暂停记录的应用示例">
  <img src="Assets/README/v1.3/folders.png" width="48%" alt="本地数据目录">
</p>
<p align="center">
  <img src="Assets/README/v1.3/limit.png" width="38%" alt="历史记录上限">

</p>
<p align="center"><img src="Assets/README/v1.3/updates.png" width="404" alt="更新与功能导览入口"></p>

</details>

## 快捷键速查

| 位置 | 按键 | 动作 |
| --- | --- | --- |
| 全局 | ⌥ V | 显示或隐藏历史，可改成 ⇧ ⌘ V、⌃ ⌥ V 或 ⌥ ⌘ V |
| 全局 | ⌥ 2 / ⌃ ⇧ V | 贴出剪贴板内容 / 连续粘贴下一条 |
| 历史 | 1–9 / ⌘ F | 直接粘贴第 1–9 条 / 搜索数字 |
| 历史 | ↑ ↓ / 回车 | 选择记录 / 取回 |
| 历史 | ⌃ 回车 / ⇧ ⌘ P | 切换星标 / 取回纯文本 |
| 历史 | ⌘ 退格 | 删除选中记录。搜索框为空时退格也会删除 |
| 历史 | Esc / ⌘ Q | 清空搜索或收起面板 / 退出应用 |
| 历史、预览、贴图 | 空格 | 分别用于打开预览、关闭预览、切换标注 |

## 安装校验与源码构建

已发布的 DMG 使用临时签名，未经 Apple 公证。将安装包和同版本、同架构的校验文件放在一起，按芯片选择一行执行。更新器默认每天检查 GitHub 正式版，核对下载大小和 SHA-256，选择安装并重启后才会替换应用。

```sh
shasum -a 256 -c SHA256SUMS.txt         # Apple 芯片
shasum -a 256 -c SHA256SUMS-x86_64.txt  # Intel
```

在已安装 Xcode 或 Command Line Tools 的 Mac 上，进入包含 `build.sh` 的仓库根目录。在图形登录会话中运行以下命令，使用独立剪贴板与临时数据库完成自测，生成当前架构的 `build/ClipCove-arm64.dmg` 或 `build/ClipCove-x86_64.dmg`。

```sh
bash build.sh --test
```

### 正式发布签名

本地开发构建默认使用临时签名。临时签名随构建变化，更新后 macOS 可能不再认可之前的辅助功能授权。面向其他用户发布时，应始终使用同一个 Apple Developer Team 的 Developer ID Application 证书，并保持应用的 Bundle Identifier 不变。首次从旧的临时签名版本迁移时，已有用户仍可能需要重新授权。

在签名证书已导入钥匙串后，运行以下命令生成带 Hardened Runtime 和时间戳的构建。发布前还须提交 Apple 公证并装订公证凭证。如果暂时没有证书，可使用下面的临时签名发布命令。更新后若辅助功能开关已打开却仍提示未授权，请在「系统设置 → 隐私与安全性 → 辅助功能」中移除 ClipCove，重新添加「应用程序」中的 ClipCove 并重启。临时签名版未经公证。

```sh
CLIPCOVE_ALLOW_ADHOC_RELEASE=1 bash build.sh --release
```

有证书时，可用下面的命令签名。

```sh
export CLIPCOVE_SIGNING_IDENTITY='Developer ID Application: 名称 (TEAMID)'
bash build.sh --release
```

本项目移植自 [Walkercito/CopyClip](https://github.com/Walkercito/CopyClip/tree/7e60af586e96b6475036b6f666ca76d1ac4e7e73)，沿用并修改了历史管理、内容哈希和数据模型。界面使用 AppKit。参见 [MIT 许可](LICENSE) 和 [KaTeX、Marked、highlight.js 许可说明](Preview/NOTICE.txt)。
