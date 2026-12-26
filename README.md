<p align="center"><img src="https://raw.githubusercontent.com/syq0228/ClipCove/v1.1.6/Assets/ClipCove.png" width="108" alt="ClipCove"></p>
<h1 align="center">ClipCove</h1>
<p align="center">按 <kbd>⌥ V</kbd> 找回复制过的文字、截图和文件。</p>
<p align="center">简体中文 · <a href="README.en.md">English</a>　·　v1.1.6　·　macOS 14+　·　MIT</p>

<p align="center">
  <a href="https://github.com/syq0228/ClipCove/releases/download/v1.1.6/ClipCove-arm64.dmg"><img src="https://raw.githubusercontent.com/syq0228/ClipCove/v1.1.6/Assets/README/arm64.svg" width="154" alt="下载 Apple Silicon · arm64 DMG"></a>
  <a href="https://github.com/syq0228/ClipCove/releases/download/v1.1.6/ClipCove-x86_64.dmg"><img src="https://raw.githubusercontent.com/syq0228/ClipCove/v1.1.6/Assets/README/x86_64.svg" width="154" alt="下载 Intel Mac · x86_64 DMG"></a>
</p>
<p align="center">
  <a href="https://github.com/syq0228/ClipCove/releases/tag/v1.1.6">安装指南与校验文件</a>　·　<a href="https://github.com/syq0228/ClipCove/releases/tag/v1.1.3">上一版 v1.1.3</a>　·　<a href="https://github.com/syq0228/ClipCove/releases">所有版本</a>
</p>

<p align="center">
  <img src="https://raw.githubusercontent.com/syq0228/ClipCove/v1.1.6/Assets/README/light.png" width="48%" alt="浅色全高侧栏，含文档、视频、截图和置顶富文本">
  <img src="https://raw.githubusercontent.com/syq0228/ClipCove/v1.1.6/Assets/README/dark.png" width="48%" alt="深色全高侧栏，含四文件拼图和不同卡片高度">
</p>
<p align="center"><sub>浅色 · 多行文本与文件缩略图　　　　深色 · 放大的四文件拼图</sub><br><sub>v1.1.0 实拍，展示同一组 18 条记录在两种外观下的布局。点击图片查看原图。</sub></p>

**v1.1.6**　现在可以在同一张卡片里预览中文正文、标题、公式和表格。[复制示例试一试](#latex-文档片段)

[识别类型与预览](#文本类型与离线预览) · [原始路径与图片缓存](#在访达中定位原始路径) · [快捷键](#快捷键)

## 三步取回刚才复制的内容

1. **呼出**　按 <kbd>⌥ V</kbd> 或点击菜单栏的剪贴板图标，面板会贴在鼠标所在屏幕左侧。首次使用请先复制一段新内容。
2. **查找**　直接输入文字或文件名，列表会忽略大小写筛选并突出显示匹配内容。按 ↑ 或 ↓ 选择记录。搜索依据是文字和显示名称，不会识别图片中的字或搜索文档正文。
3. **粘贴**　单击卡片或按回车，ClipCove 会把选中内容放回剪贴板，收起面板并返回原应用。按 <kbd>⌘ V</kbd> 粘贴。也可以在齿轮菜单开启「选中后自动粘贴」。

点击面板外部可以直接收起，不改变剪贴板，也不会把焦点抢回上一个应用。重新呼出会清空搜索词。设置菜单、确认弹窗和调整窗口高度时不会触发误关。

## 安装与升级

在  → **关于本机** 查看芯片。M 系列选 Apple Silicon，Intel 处理器选 Intel Mac。两个安装包都要求 macOS 14 或更高版本。

1. 下载对应的 DMG。升级前请从齿轮菜单退出旧版 ClipCove。
2. 打开 DMG，把 ClipCove 拖到「应用程序」。升级时选择替换，再从「应用程序」启动。
3. 首次启动时按需确认权限。原有 ClipCove 设置和历史记录保留在本机。旧版 CopyClip 使用独立数据库，不会自动迁移，请先退出它以免快捷键冲突。

> 两个安装包均为本机临时签名，未经 Apple 公证。macOS 可能阻止打开。可审阅源码后在本机构建。Intel 版仅在 Rosetta 下完成自测，尚未在 Intel 真机验证。

## 复制内容与预览

### 文本类型与离线预览

复制一段内容，按 **⌥ V**。每条文字记录的左侧图标下会显示识别结果。拖动卡片底部的短横线可以展开预览。按回车取回的是**原始内容**，公式、Markdown 标记、代码换行和缩进都会保留。

| 识别类型 | 预览效果 | 示例与说明 |
| --- | --- | --- |
| LaTeX | 公式与文档片段排版 | 复制 `$$\frac{a}{b}+\sqrt{x}$$`，预览分式和根号。支持上下标、求和、积分等常见数学语法 |
| Markdown | 标题、加粗、列表、表格、代码块 | `## 计划` 显示为标题，`**重点**` 显示为粗体。支持引用、行内代码和部分行内公式 |
| Python、C、C++、Java | 代码语法高亮 | 根据 `def`、`#include`、`std::`、`System.out.println` 等特征识别，用等宽字体区分关键字、字符串和注释 |
| JavaScript、TypeScript、Swift | 代码语法高亮 | 识别 `const`、箭头函数、类型声明和 `import SwiftUI` 等特征 |
| HTML、CSS、XML | 标记与语法高亮 | 可区分标签、属性、选择器和样式值。复制 HTML 源码显示代码，复制网页中带格式的正文则按富文本处理 |
| JSON、YAML、SQL | 结构化语法高亮 | 识别有效的 JSON 对象或数组、多行 YAML 键值对及 `SELECT … FROM` 等 SQL 语句。保留已有缩进，不自动改写内容 |
| Rust、Go、PHP、Ruby、Bash、C# | 代码语法高亮 | 识别 `fn`、`fmt.Print`、`<?php`、`puts`、`git status`、`Console.WriteLine` 等特征。命令和脚本不会执行 |
| 链接、邮箱 | 对应图标及类型标签 | 单独复制网址或邮箱地址时显示「链接」或「邮箱」。取回只会复制，不会自动打开网站或发送邮件 |
| 富文本 | 保留字体及样式 | 来源提供 RTF 或带纯文本的 HTML 时，预览常见字体和样式。粘贴时由接收应用选择格式 |
| 普通文本 | 原文显示 | 没有匹配到其他类型时标为「文本」。长内容显示节选，取回时保留完整的已保存文字 |

**公式怎么复制？** 支持 `$…$`、`$$…$$`、`\(…\)` 和 `\[…\]`，也能识别部分未加定界符的数学命令。KaTeX 只排版支持的数学表达式，不编译整份 TeX 文档。如果公式过大，先拉高卡片或加宽面板。

**为什么有时看到的是源码？** 搜索时切回原文并高亮匹配词，清空搜索后恢复预览。自动识别主要参考开头 4096 个字符，短片段和相似语言可能误判。超过 24000 个字符、语法不支持或解析失败时，保留文字预览。预览组件 KaTeX、Marked 和 highlight.js 随应用提供，离线运行，不执行复制来的代码，也不下载 Markdown 中的外部图片。

### LaTeX 文档片段

复制下面的代码，按 **⌥ V** 打开历史，清空搜索词，再把卡片底部的短横线向下拖。标题区会显示作者和当天日期，正文中的分式与三列表格会一起排版。**按回车取回的仍是原始 LaTeX 源码**，包括 `\today`、换行与反斜杠。

```latex
\title{我的第一个 \LaTeX 文档}
\author{张三}
\date{\today}
\maketitle

\section{成绩统计}
两次成绩的平均分为 $\frac{90+86}{2}=88$。

\begin{tabular}{|l|c|r|}
\hline
姓名 & 年龄 & 分数 \\
\hline
张三 & 20 & 90 \\
\hline
\end{tabular}
```

| 类型 | 常见命令和预览效果 |
| --- | --- |
| 标题与结构 | `\title`、`\author`、`\date`、`\maketitle`、摘要、章、节、子节和段落。支持基础 Beamer 的 `frame` 与 `block` |
| 正文与列表 | 粗体、斜体、下划线、删除线、上下标、简单颜色、引用和嵌套的 `itemize`、`enumerate`、`description` |
| 数学 | 行内与独立公式、`equation`、`align`、`gather`、`cases`、矩阵、数组及简单数学宏 |
| 表格 | `tabular`、`tabularx`、`longtable` 的基础布局。支持左中右对齐、横竖线、三线表和 `\multicolumn` 跨列 |
| 论文与代码 | 定理、引理、证明、图表标题、引用键，以及 `verbatim`、`lstlisting`、`minted` 代码块 |

**预览范围**　也支持标为 `latex`、`tex` 或 `math` 的独立围栏代码块。仅在预览时兼容部分聊天工具添加的行尾反斜杠。较长文档受卡片高度限制，可单独复制需要查看的段落。

ClipCove 在本机近似排版，不运行 TeX 引擎、不加载宏包或外部文件。图片仅显示文件名，交叉引用显示引用键。精确分页、自动编号、复杂宏和 TikZ 绘图仍需使用 TeX 编辑器。无法解析的片段可能显示源码。

### 文字、链接和带格式粘贴

- **纯文本与链接**　把常用地址、代码或段落复制一次即可搜索。长文本的卡片只显示节选，取回时会复制完整的已保存内容。
- **Word 等应用的 RTF**　预览可显示不同字体、字号、颜色、粗体、斜体、下划线和删除线。卡片内字号限制在 11–18 pt。选中时会同时写回原始 RTF 和纯文本，大字号不会因为预览缩小而改变。
- **网页 HTML**　来源同时提供纯文本时，可预览常见行内样式。预览不加载网页外部资源。复杂排版、缺失字体或无法匹配的内容会简化显示。粘贴效果取决于目标应用支持的格式和粘贴选项。
- **同文换格式**　同一段文字重新复制后采用最新格式，并保留置顶和卡片高度。若来源只提供纯文本，无法从纯文本还原字体。旧记录缺少格式时，请从原应用重新复制。

文字、RTF 与 HTML 合计上限为 4 MB。优先保留纯文本和可容纳的 RTF，再保留能放下的 HTML。纯文本本身超过上限时会跳过该条。较大的 HTML 可能只显示纯文本预览。

### 截图、文件和文件夹

| 复制方式 | 预览效果 | 实际保存 |
| --- | --- | --- |
| 截图到剪贴板、复制图片内容 | 缩略图和像素尺寸 | 静态 PNG，最多 32 MB、4000 万像素 |
| 在访达复制图片文件 | 缩略图和文件名 | 图片文件路径 |
| PDF、Word、Excel、PowerPoint | 首页、文档、表格或幻灯片缩略图 | 文件路径 |
| 视频、RTF、Markdown、CSV、TXT | 视频画面或系统可生成的预览 | 文件路径 |
| 文件夹、ZIP、DMG 等 | 文件夹或文件图标，部分格式有快速查看预览 | 本机路径 |
| 一次复制多个项目 | 数量、名称、可调列数的分页网格 | 整组路径，取回时包含全部项目 |

**多文件预览**　拖动窗口右边缘调整整列宽度。右键多文件记录，选择「这组预览的宽度」或「每行文件数」（自动或 1–12 列），每组独立记忆。可见列数受卡片宽度限制。底部短横线可在 150–480 pt 之间调整多文件卡片高度，双击恢复 210 pt。使用左右箭头翻页，单击卡片仍取回全部文件。

### 在访达中定位原始路径

在文件或图片卡片上**点鼠标右键**，或用触控板双指点按，选择 **在访达中显示**。访达会打开所在文件夹并选中目标，不会直接运行文件或替换剪贴板。要查看完整路径，可在访达中按 **⌥ ⌘ P** 显示路径栏。

| 记录 | 右键操作与结果 |
| --- | --- |
| 单个文件、文件夹、访达里的图片文件 | 指向原始路径。悬停在缩略图上也能查看路径。文件移动、改名或删除后，重新复制即可记录新位置 |
| 多文件记录 | 右键某张缩略图定位对应原件。选择「在访达中显示全部文件」可定位整组，包括其他页的文件。若部分失效，可以只显示仍可访问的文件 |
| 带本地来源的图片内容 | 优先定位可读的原图。也可选择「在访达中显示缓存图片」查看复制时保存的 PNG |
| 截图、纯图片像素、无路径的网页图片及旧图片记录 | 使用「在访达中显示」自动生成并选中缓存 PNG。已有原图路径但当前不可访问时也会回退到缓存 |

**缓存目录** 为 `~/Library/Caches/app.clipcove.mac/Images/`。可按 **⇧ ⌘ G** 前往。缓存仅在需要时生成，清理后只要图片历史还在就能重建。删除对应历史会清理缓存，想长期保留请先复制到其他目录。只有图片内容记录保存了像素。访达文件记录只存路径，原件丢失后无法从缩略图恢复。普通文本、网址和代码没有本地原文件定位入口。

<p align="center">
<img src="https://raw.githubusercontent.com/syq0228/ClipCove/v1.1.6/Assets/README/expanded.png" width="49%" alt="拉高的 PDF 卡片和视频、Word、Excel、PowerPoint 文件">
<img src="https://raw.githubusercontent.com/syq0228/ClipCove/v1.1.6/Assets/README/group.png" width="47%" alt="四文件拼图和 RTF、CSV、Markdown、TXT、DMG、文件夹">
</p>

按 <kbd>⌃ ⇧ ⌘ 4</kbd> 框选区域，可直接把截图复制到剪贴板。用访达复制同一张图的文件时，ClipCove 只记录路径。**路径记录不是文件备份。** 移动、改名或删除原件后，请重新复制。取回多文件记录时，若有项目找不到，原剪贴板会保留。

缩略图由 macOS 图像解码和快速查看服务生成，结果随系统、文件内容和已安装的预览组件而异。没有内容预览时会显示图标。若来源同时提供带文本的 RTF 和位图，优先保留富文本。其他图片与普通文字同时出现时，优先保留图片。

<details>
<summary>展开查看十种图片文件的实际缩略图</summary>

<p align="center"><img src="https://raw.githubusercontent.com/syq0228/ClipCove/v1.1.6/Assets/README/formats.png" width="370" alt="PNG、JPEG、HEIC、HEIF、GIF、TIFF、BMP、WebP、AVIF 和 SVG 文件实拍"></p>

这里用同一个 ClipCove 图标对照不同文件格式。GIF 的缩略图是静态画面。复制图片内容和复制文件是两种不同的操作。

</details>

## 调整侧栏和卡片

| 想调整的部分 | 操作 | 生效范围 |
| --- | --- | --- |
| 整个面板的高度 | 拖动底边。选「窗口高度：铺满左侧」恢复全高 | 记住上次高度，默认避开菜单栏和程序坞 |
| 整列卡片的宽度 | 齿轮 → 默认预览宽度。拖动滑块实时预览或输入整数，点击保存 | 320–1200 pt，默认 442 pt。取消会还原，窄屏自动适配 |
| 单条卡片（多文件组除外） | 上下拖动卡片底部短横线，双击恢复默认 | 48–480 pt，默认 64 pt。搜索、置顶和重启后保留 |
| 界面外观 | 齿轮 → 跟随系统、深色或浅色 | 立即切换面板外观 |

<p align="center"><img src="https://raw.githubusercontent.com/syq0228/ClipCove/v1.1.6/Assets/README/width.png" width="296" alt="默认预览宽度设置，滑块、数字输入和恢复默认按钮"></p>

拉高文字卡片可显示多行，图片和文件卡片拉到 150 pt 后会把预览放在标题上方。压低到 60 pt 以下会隐藏时间。左右基础留白各 6 pt，滚动条滑块宽 4 pt，鼠标可拖动的区域更宽。常显滚动条会占用列表右侧 8 pt。

## 历史记录与隐私

<p align="center"><img src="https://raw.githubusercontent.com/syq0228/ClipCove/v1.1.6/Assets/README/limit.png" width="302" alt="历史记录上限设置，默认 100 条"></p>

- **去重与置顶**　重复复制的内容合并为一条。点击图钉、按 ⌃ 回车或按住 Control 单击卡片切换置顶。置顶记录排在前面，超过上限时先移除最旧的未置顶记录。
- **设置上限**　齿轮 → 历史记录上限。默认 100 条，范围 1–10000，必须大于当前置顶数量。调低上限涉及删除时会先请求确认。
- **删除与清空**　卡片右侧 × 删除单条，包括置顶条目。顶部垃圾桶在确认后清空全部未置顶记录，保留置顶项和系统剪贴板。右上角的圆圈 × 只隐藏面板。
- **暂停记录**　复制密码、验证码或机密信息前，在齿轮菜单选择「暂停记录」。菜单栏图标会变成暂停符号。选择「继续记录」后只捕获接下来的变化，不补录暂停期间的内容。
- **本机存储**　历史保存在未加密的 SQLite 数据库 `~/Library/Application Support/ClipCove/history.db`。应用不上传或同步剪贴板。缩略图在内存中缓存，系统快速查看可能另有缓存。应用会忽略部分带保密、临时或自动生成标记的内容，但无法识别所有敏感信息。约每 0.45 秒检查一次剪贴板，短时间连续复制可能漏掉中间内容。

## 权限、登录启动与更新

<p align="center"><img src="https://raw.githubusercontent.com/syq0228/ClipCove/v1.1.6/Assets/README/permissions.png" width="264" alt="ClipCove 权限管理窗口，含重新检查和打开系统设置"></p>

**权限管理**　首次启动会检查剪贴板并请求辅助功能权限。macOS 决定系统提示的出现时机。跳过辅助功能授权仍可手动粘贴。齿轮 → 权限管理可重新检查或打开系统设置。升级后若授权失效，请在「系统设置 → 隐私与安全性 → 辅助功能」重新确认 ClipCove。

**自动粘贴**　授权不会自动打开这个功能。勾选「选中后自动粘贴」后，ClipCove 会在原应用恢复焦点且剪贴板未发生新变化时尝试发送 ⌘ V。若目标应用不接受模拟按键，仍可手动粘贴。

**登录时启动**　勾选后，ClipCove 在登录 Mac 时常驻菜单栏。系统若要求批准，请到「登录项」确认。取消勾选即可关闭。点击面板外部只隐藏窗口，完全退出请用齿轮菜单。

**自动与手动更新**　运行时默认每天检查一次 [GitHub 正式版](https://github.com/syq0228/ClipCove/releases/latest)。只下载比本机更新且匹配芯片的 DMG，核对文件大小与 SHA-256。选择「安装并重新启动」才会替换应用。选择「稍后」保留当前版本。关闭「自动检查并下载更新」后仍可手动点击「检查更新」。更新请求不含剪贴板内容。若检查失败、安装目录不可写或旧版没有更新菜单，请从发布页手动升级。

## 快捷键

| 操作 | 按键 |
| --- | --- |
| 打开或收起 | ⌥ V。齿轮菜单可改为 ⇧ ⌘ V、⌃ ⌥ V 或 ⌥ ⌘ V |
| 查找、切换选中项 | 直接输入，↑ / ↓ |
| 取回、粘贴 | 回车或单击，随后 ⌘ V |
| 切换置顶 | ⌃ 回车 |
| 删除记录 | ⌘ 退格。搜索框为空时也可直接退格或向前删除 |
| 清空搜索、隐藏面板 | Esc。已有搜索词时再按一次收起 |
| 退出应用 | 面板中按 ⌘ Q |

### 校验下载文件

将 DMG 和对应的校验文件下载到同一目录，在该目录运行与芯片匹配的一行。输出 `OK` 表示文件和校验值一致。

```sh
shasum -a 256 -c SHA256SUMS.txt         # Apple silicon
shasum -a 256 -c SHA256SUMS-x86_64.txt  # Intel
```

## 从源码构建


在 Apple 芯片或 Intel Mac 上安装 Apple Command Line Tools 或 Xcode。项目使用 Objective-C++、C++20、AppKit、ImageIO、Quick Look 和系统 SQLite，预览依赖已随源码放在 Preview 目录，无需额外下载。在仓库根目录运行以下命令。

```sh
bash build.sh --test
```

脚本使用临时目录，在独立剪贴板和临时数据库上运行自测，默认按当前终端架构输出 `build/ClipCove-arm64.dmg` 或 `build/ClipCove-x86_64.dmg`。自测需要图形登录会话。只打包可以运行 `bash build.sh`。如需移除，先关闭登录启动并退出应用，再将应用移至废纸篓。只有在确定要丢弃记录时才删除上面的数据目录。

## 来源和许可

ClipCove 是 [Walkercito/CopyClip](https://github.com/Walkercito/CopyClip/tree/7e60af586e96b6475036b6f666ca76d1ac4e7e73) 的非官方 macOS 移植版。保留并修改了原项目的历史管理、内容哈希和数据模型，使用原生 macOS 界面、平台适配和独立图标。项目遵循 [MIT 许可](LICENSE)，再分发时请保留原版权与许可声明。
