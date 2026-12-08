<img src="assets/icon-256.png" width="96" alt="TossOver 图标">

# TossOver

**框选屏幕上的任何内容：只拿走文字，或者连同截图、来源链接和你的批注，一次粘贴交给 AI agent。**

TossOver 是一个 macOS 菜单栏小工具，给经常读文章、PDF、各种应用，然后把材料交给 Claude Code、Codex 或网页版聊天的人用。原来要“截图 → 粘贴 → 解释这是哪里的”，现在是框一下、说一句或打一句批注、粘贴一行。

[English](README.md)

## 两种用法

| 快捷键 | 会发生什么 | 适合 |
|---|---|---|
| **⌘⇧2 只复制文字** | 框一块区域，文字就进了剪贴板，粘贴到哪里都行。不进收集盘，也不弹卡片。 | 只想要那几行字。 |
| **⌘⇧1 带批注交给 agent** | 框一块区域 → 在卡片上写批注 → 和截图、来源一起放进收集盘 → 给 agent 粘贴一行。卡片上也有 **只复制这段文字**。 | 在给 Claude Code、Codex 或聊天窗口收集材料。 |

## 能做什么

- **⌘⇧2 只要文字。** 框选后文字直接进剪贴板，换行接好，列表保留，中文标点修正。
- **⌘⇧1 放进收集盘。** 框选一块区域。TossOver 在本机识别文字（Apple Vision，支持多种语言），保存截图，并记下来源：应用、窗口标题、浏览器网址、能跳回原文那一段的链接，或本地文件路径。
- **写批注的小卡片。** 右下角出现一张卡片，显示识别出的第一行。批注框已经拿到键盘，可以直接打字，也可以用任何语音输入工具（macOS 听写、[Handy](https://github.com/cjpais/Handy) 等）。不理它，6 秒后自动消失，键盘回到你原来在看的应用。卡片上的 **只复制这段文字** 会把这一段的文字放进剪贴板，代替交接那一行；材料仍留在盘里。
- **剪贴板自动备好。** 每次截取后，剪贴板里是一行请 agent 读托盘文件的话；在菜单里可以改成放全文。
- **一个盘，自动开新盘。** 截取都进当前这一盘。当前盘被 agent 取走、30 分钟没有新截取、或你按 **⌘⇧N** 时，开新的一盘。盘按第一个来源自动取名，不会自动删除。
- **MCP 服务。** agent 可以自己来取最新一盘，连粘贴都省了。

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

1. 在 [Releases](https://github.com/kcaseymei/tossover/releases) 页面下载 `TossOver-0.3.2.zip` 并解压。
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

**MCP。** 注册一次自带的服务，之后对 agent 说“取我最新的 TossOver 托盘”：

```bash
claude mcp add --scope user tossover -- "$HOME/Applications/TossOver.app/Contents/MacOS/tossover-mcp"
```

（应用放在 `/Applications` 时，路径换成 `/Applications/TossOver.app/Contents/MacOS/tossover-mcp`。）

工具：`list_trays`、`get_tray`（会把这一盘标记为已取走，你下次截取就开新盘）、`mark_tray_fetched`。服务只读 `~/TossOver/trays`，从不删除。

## 需要知道的

- 界面有中文和英文，跟随系统语言；在菜单的“语言 / Language”里可以改。
- 三个快捷键都可以在菜单的“快捷键…”里修改或关掉。它们是全局快捷键：TossOver 运行时其他应用收不到同一组合键（默认的 ⌘⇧N 会占掉访达的新建文件夹、Chrome 的无痕窗口）。
- 跳转链接（`#:~:text=`）在 Chrome、Edge、Safari 等支持文本片段的浏览器里有效。
- 文字识别认不了 ⌘ 这类键盘符号，偶尔会漏掉列表编号；截图始终在，agent 可以对照。

## 开发

`./build.sh --package` 生成 `dist/TossOver-<版本>.zip`（通用二进制，临时签名）。`./test.sh` 不需要屏幕，检查托盘模型、文字排版和跳转链接。

## 许可证

[MIT](LICENSE)
