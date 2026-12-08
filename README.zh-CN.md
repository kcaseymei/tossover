<img src="assets/icon-256.png" width="96" alt="TossOver 图标">

# TossOver

**框选屏幕上的任何内容，说一句批注，交给你的 AI agent：文字、截图、来源链接和批注，一次粘贴，或让 agent 自己来取。**

TossOver 是一个 macOS 菜单栏小工具，给经常读文章、PDF、各种应用，然后把材料交给 Claude Code、Codex 或网页版聊天的人用。原来要“截图 → 粘贴 → 解释这是哪里的”，现在是框一下、说一句或打一句批注、粘贴一行。

[English](README.md)

## 怎么用

1. **⌘⇧1**（或点悬浮按钮）：框选屏幕上的一段内容。
2. **加一句批注**：在框旁边弹出的小条里打字、语音输入、从 ▾ 里选，或者不写。
3. **交出去**：把剪贴板里那一行粘贴给 Claude Code、Codex 或任何聊天窗口；或者让已连接的 agent 自己来取。

只要文字？**⌘⇧2** 框一下就把文字放进剪贴板，不进收集盘，也不弹卡片。

## 能做什么

- **⌘⇧1 放进收集盘。** 框选一块区域。TossOver 在本机识别文字（Apple Vision，支持多种语言），保存截图，并记下来源：应用、窗口标题、浏览器网址、能跳回原文那一段的链接，或本地文件路径。
- **框旁边的按钮。** 框选完，框的旁边会弹出一小条，显示识别出的第一行和一个已经拿到键盘的批注框。可以直接打字，也可以用任何语音输入工具（macOS 听写、[Handy](https://github.com/cjpais/Handy) 等）；麦克风开着时它不会消失。
  - **交给 AI**（或按回车）：保存批注，剪贴板里放好给 agent 的那一行。**▾** 可以直接填一个常用要求：总结、解释、翻译、找出处。
  - **复制**：只把这一段的文字放进剪贴板，粘贴到哪里都行。
  - 不管点哪个，这段材料都已经在盘里了：⌘⇧1 总是会放进去。不理它，6 秒后自动收起，剪贴板里是交接那一行；键盘回到你原来在看的应用。
- **悬浮按钮。** 屏幕边上有一个小圆按钮。点它可以选一种框选方式（交给 AI、复制文字、放进新的一盘），或打开当前收集盘；可以拖到任何位置，会记住。它会动一点：鼠标移上去会放大，纸飞机抬头、轻轻上下飘；点下去纸飞机像弹弓一样往后拉；框选时纸飞机拖着虚线飞出去，等那一小条关掉、交接文字备好，纸飞机再滑回来，闪一圈橙色（系统打开“减少动态效果”时不动）。可以在“设置”里隐藏或显示。
- **图表和公式会被标出来。** 框里文字很少、散落在大片区域（图表、示意图、表格图片），或者完全没有文字（公式），或者文字很难认，这段材料会多一行“⚠ 这段以截图为准”，`get_tray` 也会单独列出来，让 agent 去看截图，而不是只信识别出的文字。
- **剪贴板自动备好。** 每次截取后，剪贴板里是一行请 agent 读托盘文件的话；在“设置”里可以改成放全文。
- **一个盘，自动开新盘。** 交出去之前，截取都进当前这一盘。按了 **交给 AI**（或在托盘窗口里复制了交接那一行或全文）、当前盘被 agent 取走、30 分钟没有新截取、或你按 **⌘⇧N** 时，下一次截取开新的一盘。交出去以后，如果下一段还是同一个网页、PDF 或窗口，就接着放进这一盘，交接那一行会告诉 agent 哪几段是新加的（“第 1–3 段之前已经交过……只处理第 4 段起新加的”）。盘按第一个来源自动取名。
- **旧托盘按你的设置清理。** 托盘只存在你的 Mac 上：`~/TossOver/trays`，一盘一个文件夹，文字在 `tray.md` 里。默认截图 30 天后移到废纸篓（文字留着，agent 还能搜到），整盘一年后移到废纸篓。在“设置 → 托盘”里可以改时间或全部留着，每个选项下面写明会失去什么。正在用的这盘不会被清理，也从不直接删除：清空废纸篓之前都能拖回来。
- **设置。** 菜单或悬浮按钮里的“设置…”（⌘,）：开机启动、悬浮按钮、语言、剪贴板放什么、旧托盘清理、快捷键。
- **一键连接 agent。** 菜单里的“连接到 agent…”可以接上 Claude Code、Codex 或 Cursor，agent 自己来取收集盘，也能搜索以前的盘。
- **⌘⇧2 只要文字。** 框选后文字直接进剪贴板，换行接好，列表保留，中文标点修正。

一盘就是一个普通的 markdown 文件：

```markdown
# 2026-12-07 · How to fix your entire life in 1 day

## 材料 1 · Google Chrome · How to fix your entire life in 1 day
来源：https://example.com/life
跳到原文：https://example.com/life#:~:text=You%20are%20not%20where,who%20would%20be%20there
截图：/Users/you/TossOver/trays/2026-12-07 · How to fix your entire life in 1 day/1.png

> You are not where you want to be because you are not the person who would be there.

批注：用这句做开头引语

## 我的要求
```

## 安装

需要 macOS 13 或更新版本，Apple 芯片和 Intel 的 Mac 都可以。

**下载安装**

1. 在 [Releases](https://github.com/kcaseymei/tossover/releases) 页面下载 `TossOver-0.6.1.zip` 并解压。
2. 把 `TossOver.app` 拖进“应用程序”文件夹，打开它。
3. 第一次打开会被 macOS 拦住，因为这个应用没有经过苹果公证。点**完成**（不要点“移到废纸篓”），再打开**系统设置 → 隐私与安全性**，往下找到提示，点**仍要打开**。（macOS 14 及更早版本也可以右键点应用选“打开”。）
4. TossOver 会说明屏幕录制权限。打开权限后重新启动 TossOver，菜单栏里会出现纸飞机图标。

**从源码构建**（需要 Xcode 命令行工具：`xcode-select --install`）：

```bash
git clone https://github.com/kcaseymei/tossover.git && cd tossover && ./build.sh
```

脚本会生成 `~/Applications/TossOver.app` 并启动它，菜单栏里会出现纸飞机图标。

没有签名证书时应用用临时签名，每次重新构建后 macOS 会再问一次屏幕录制权限。想避免的话，在“钥匙串访问”里建一个自签名的代码签名证书，把名字传进去：`TOSSOVER_SIGN_IDENTITY="My Cert" ./build.sh`。

## 权限

| 权限 | 用来做什么 | 什么时候要 |
|---|---|---|
| 屏幕录制 | 截取你框选的区域 | 必须；第一次启动时 TossOver 会说明 |
| 自动化（每个浏览器一次） | 读取网页网址 | 第一次在浏览器里截取时询问 |
| 辅助功能 | 读取 PDF、Word 等文档的文件路径 | 可选，在菜单里开启 |

文字识别在本机完成。截取的内容只保存在 `~/TossOver/trays`，TossOver 不向任何地方发送数据。

## 和 agent 一起用

**粘贴。** 截取后到 Claude Code 或 Codex 里粘贴：那一行指向托盘文件，agent 会去读文字和截图。

**连接（MCP）。** 在菜单里选 **连接到 agent…**。TossOver 会列出它找到的 agent（Claude Code、Codex、Cursor），先告诉你具体会改什么，你确认后才改。改之前会备份配置文件（`<文件>.tossover-backup-<时间>`），已有别的 tossover 条目时不会悄悄覆盖，也可以随时点“断开”。之后对 agent 说“取我最新的 TossOver 收集盘”就行。

| Agent | 会改什么 |
|---|---|
| Claude Code | 运行 `claude mcp add --scope user tossover -- <应用>/Contents/MacOS/tossover-mcp`（改 `~/.claude.json`） |
| Codex | 在 `~/.codex/config.toml` 里加一段 `[mcp_servers.tossover]` |
| Cursor | 在 `~/.cursor/mcp.json` 的 `mcpServers` 里加上 `tossover` |

连接前请先把 TossOver 拖进“应用程序”：刚下载的应用在挪动之前是从临时位置运行的。

工具：

- `list_trays`：最近的收集盘和每盘的材料数。
- `get_tray`：一盘的 markdown 和截图路径；会把这一盘标记为已取走，你下次截取就开新盘，除非还是同一个网页或文件（`mark_fetched: false` 只看不标记）。接着放过的盘，会写明哪几段是新加的。
- `search_trays`：在所有收集盘里（包括以前的）搜一个词或一句话，不分大小写。每条结果给出盘名、日期、第几段材料、来源和一小段上下文。只读。
- `mark_tray_fetched`：不读内容，直接把一盘标记为已取走。

服务只读 `~/TossOver/trays`（以及更早的 `~/TossOver/baskets`），唯一的写入是每盘一个 `fetched` 标记文件，从不删除。

## 需要知道的

- 界面有中文和英文，跟随系统语言；在“设置 → 通用”里可以改。
- 三个快捷键都可以在“设置 → 快捷键”里修改或关掉。它们是全局快捷键：TossOver 运行时其他应用收不到同一组合键（默认的 ⌘⇧N 会占掉访达的新建文件夹、Chrome 的无痕窗口）。
- 跳转链接（`#:~:text=`）在 Chrome、Edge、Safari 等支持文本片段的浏览器里有效。
- 文字识别认不了 ⌘ 这类键盘符号，偶尔会漏掉列表编号；截图始终在，agent 可以对照。

## 开发

`./build.sh --package` 生成 `dist/TossOver-<版本>.zip`（通用二进制，临时签名）。`./test.sh` 不需要屏幕，检查托盘模型、文字排版和跳转链接。

## 许可证

[MIT](LICENSE)
