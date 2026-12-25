<p align="center"><img src="https://raw.githubusercontent.com/syq0228/ClipCove/v1.0.4/Assets/ClipCove.png" width="108" alt="ClipCove"></p>
<h1 align="center">ClipCove</h1>
<p align="center">按 <kbd>⌥ V</kbd> 找回复制过的文字、截图和文件。</p>
<p align="center">简体中文 · <a href="README.en.md">English</a>　·　macOS 14+　·　MIT</p>

<p align="center">
  <a href="https://github.com/syq0228/ClipCove/releases/download/v1.0.4/ClipCove-arm64.dmg"><img src="https://raw.githubusercontent.com/syq0228/ClipCove/v1.0.4/Assets/README/arm64.svg" width="154" alt="下载 Apple Silicon · arm64 DMG"></a>
  <a href="https://github.com/syq0228/ClipCove/releases/download/v1.0.4/ClipCove-x86_64.dmg"><img src="https://raw.githubusercontent.com/syq0228/ClipCove/v1.0.4/Assets/README/x86_64.svg" width="154" alt="下载 Intel Mac · x86_64 DMG"></a>
</p>
<p align="center">
  <a href="https://github.com/syq0228/ClipCove/releases/tag/v1.0.4">安装指南与校验文件</a>　·　<a href="https://github.com/syq0228/ClipCove/releases/tag/v1.0.1">上一版 v1.0.1</a>　·　<a href="https://github.com/syq0228/ClipCove/releases">所有版本</a>
</p>

<p align="center">
  <img src="https://raw.githubusercontent.com/syq0228/ClipCove/v1.0.4/Assets/README/light.png" width="48%" alt="浅色模式下的置顶记录、图片与文件预览">
  <img src="https://raw.githubusercontent.com/syq0228/ClipCove/v1.0.4/Assets/README/dark.png" width="48%" alt="深色模式下搜索海湾，匹配文字和文件名高亮">
</p>
<p align="center"><sub>浅色 · 浏览历史和缩略图　　　　　深色 · 搜索文字和文件名</sub></p>

ClipCove 常驻 Mac 菜单栏。输入关键词筛选记录，按 **回车** 取回选中项，再用 **⌘ V** 粘贴。常用内容可以置顶，历史记录只保存在本机。

**v1.0.4 新版侧栏** · 按 **⌥ V**，面板会贴着鼠标所在屏幕的左侧打开，默认占满可用高度。拖动底边可调整高度，重新打开时保留设置。要恢复全高，点击齿轮，选择「窗口高度：铺满左侧」。

## 安装

1. 在  → **关于本机** 查看芯片。M 系列选 **Apple Silicon**，Intel 处理器选 **Intel Mac**。Intel 版仅在 Rosetta 下完成自测。
2. 打开磁盘映像，将 ClipCove 拖到「应用程序」，再从「应用程序」打开。
3. 当系统询问是否允许读取剪贴板时，允许后才能记录新内容。可点击菜单栏的剪贴板图标打开面板。

此构建只使用本地临时签名，未经 Apple 公证。其他 Mac 可能阻止打开。如遇限制，可审阅源码后在本机编译。若已运行旧版 CopyClip，请先退出它以释放快捷键。ClipCove 使用独立的设置和历史库，不自动导入旧记录。

## 日常操作

| 操作 | 默认按键 |
| --- | --- |
| 打开或隐藏面板 | ⌥ V |
| 筛选历史 | 直接输入文字或文件名 |
| 上下选择 | ↑ / ↓ |
| 放回剪贴板 | 回车或单击记录 |
| 粘贴到原窗口 | ⌘ V |
| 置顶或取消置顶 | ⌃ 回车或图钉按钮 |
| 删除选中记录 | ⌘ 退格，搜索为空时也可直接退格 |
| 清空搜索，再隐藏面板 | Esc |

齿轮菜单可暂停记录、修改快捷键、切换外观和开启登录启动。「选中后自动粘贴」默认关闭，开启时需要辅助功能权限，部分应用可能不接受模拟按键。

## 保存哪些内容

- **文字和图片** 支持纯文本、带纯文本的 HTML 和常见图片格式。直接复制的图片以静态 PNG 保存，图片和文字同时存在时优先保存图片。文字和 HTML 合计上限 4 MB，保存的 PNG 上限 32 MB，最多 4000 万像素。
- **访达文件** 只保存文件或文件夹的本机路径。预览时按需读取原文件，多选最多展示前四项。系统不支持预览时显示图标。移动、改名或删除原文件后，记录可能无法使用。
- **历史上限** 默认共 100 条，可设为 1 至 10000 条，需大于已置顶条数。重复内容会合并，超出上限时先移除最旧的未置顶记录。调低上限涉及删除时会先确认。清空历史会保留置顶项。
- **隐私** 历史以未加密 SQLite 文件保存在 `~/Library/Application Support/ClipCove/history.db`。应用没有上传或同步功能。缩略图在内存中缓存，macOS 快速查看可能有独立缓存。程序跳过一些带保密或临时标记的内容，无法识别所有密码和验证码，复制敏感信息前请暂停记录。每 0.45 秒检查一次剪贴板，快速连续复制时可能漏掉中间内容。

## 从源码构建

在 Apple 芯片或 Intel Mac 上安装 Apple Command Line Tools 或 Xcode。项目使用 Objective-C++、C++20、AppKit、ImageIO、Quick Look 和系统 SQLite，无需下载第三方库。在仓库根目录运行以下命令。

```sh
bash build.sh --test
```

脚本使用临时目录，在独立剪贴板和临时数据库上运行自测，默认按当前终端架构输出 `build/ClipCove-arm64.dmg` 或 `build/ClipCove-x86_64.dmg`。自测需要图形登录会话。只打包可以运行 `bash build.sh`。如需移除，先关闭登录启动并退出应用，再将应用移至废纸篓。只有在确定要丢弃记录时才删除上面的数据目录。

## 来源和许可

ClipCove 是 [Walkercito/CopyClip](https://github.com/Walkercito/CopyClip/tree/7e60af586e96b6475036b6f666ca76d1ac4e7e73) 的非官方 macOS 移植版。保留并修改了原项目的历史管理、内容哈希和数据模型，使用原生 macOS 界面、平台适配和独立图标。项目遵循 [MIT 许可](LICENSE)，再分发时请保留原版权与许可声明。
