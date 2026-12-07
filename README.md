# AI Agent 检测器 / AI Agent Scanner

[中文](#中文) | [English](#english)

---

## 中文

一个**单文件 PowerShell + WinForms** 的 Windows 桌面小工具，用来盘点「这台电脑上到底装了哪些 AI Agent」——CLI、桌面客户端、WebUI 服务三类，外加本机的 Skill 与 MCP 服务。免安装、免编译，`.ps1` 上套一个 `.cmd` 启动器和一个 `.lnk` 快捷方式即可使用。

### 功能

- **三类盘点**：CLI Agent（Claude Code、Codex、Gemini CLI、Qwen Code、Pi Agent 等）、桌面客户端（豆包工作、WorkBuddy、Cherry Studio、OpenCode Desktop、Penguin Harness 等）、WebUI 服务（Open WebUI、Dify、ComfyUI、LibreChat 等）。
- **状态区分**：`运行中` / `已安装` / `仅残留配置` / `未发现`，残留配置可右键移入回收站清理。
- **版本对比**：读取当前版本，并按 npm registry、PyPI、GitHub Releases、electron-updater 的 `app-update.yml` 等公开源查最新版本；新增「是否更新」列，可一键升级或在终端里手动升级。
- **进度可见**：更新时有总进度百分比、当前项进度、已用时与最近输出，超过 30/90 秒会提示「可能卡住」并给出处理建议。
- **Skill 与 MCP**：扫描全局 Skill 目录与 MCP 配置文件（`mcp.json`、`config.toml`、`claude_desktop_config.json` 等），列出名称、描述、来源路径。
- **导出**：复制清单、导出 CSV / JSON。

### 使用方法

1. 下载本仓库，**整个文件夹一起拷贝**（`AIAgentScanner.ps1`、`AI Agent 检测器.cmd`、`创建快捷方式.cmd`）。
2. 双击 `AI Agent 检测器.cmd` 启动；首次运行会自动扫描并查询版本。
3. 想放到桌面/开始菜单，运行一次 `创建快捷方式.cmd`，它会生成 `app.ico` 和 `AI Agent 检测器.lnk`。

也可以直接命令行运行：

```powershell
pwsh -NoProfile -STA -ExecutionPolicy Bypass -File .\AIAgentScanner.ps1
```

### 环境要求

| 项目 | 要求 |
| --- | --- |
| 操作系统 | Windows 10 / 11（依赖 WinForms、注册表、`Get-NetTCPConnection`） |
| PowerShell | Windows 自带 5.1 或 PowerShell 7，两者均已实测结果一致 |
| 管理员权限 | 不需要（读取 HKLM 卸载项、用户目录均无需提权） |
| 网络 | 查询最新版本需要联网；更新需要对应的包管理器（npm / uv / winget） |

> 注意：`AIAgentScanner.ps1` 必须保持 **UTF-8 with BOM**。用记事本「另存为 UTF-8」会丢掉 BOM，导致 PowerShell 5.1 下中文乱码、脚本报错。

### 扫描逻辑（数据来源）

| 类型 | 数据来源 |
| --- | --- |
| CLI Agent | `PATH` 中的命令、`~\.xxx` 配置目录、npm/PyPI 包 |
| 桌面客户端 | 注册表卸载项（`DisplayName` / `InstallLocation` / `DisplayIcon`）、安装目录、运行中进程 |
| WebUI 服务 | 本机监听端口 + 首页指纹（如 `Ollama is running`） |
| 当前版本 | 注册表 `DisplayVersion`、可执行文件版本、`--version`、npm package.json、版本文件 |
| 最新版本 | npm registry / PyPI / GitHub Releases / electron-updater `app-update.yml` |
| Skill | `~\.claude\skills`、`~\.codex\skills`、`~\.workbuddy\skills` 等全局目录（解析 `SKILL.md` 的 YAML frontmatter） |
| MCP | `mcp.json`、`config.toml`、`claude_desktop_config.json`、`.mcp.json` 等配置 |

### 已知限制

- **按名单识别**：只认内置规则表里的产品，名单外的应用（哪怕装着）不会出现。有新工具需要支持，改 `Get-Catalog()` 加一行规则即可。
- **无公开版本源的产品**：豆包工作、WorkBuddy、OpenOfficeAI 等把版本检查放在应用内、没有可读的公开清单，这类条目「最新版本」列显示 **应用内**，点击只会询问是否打开应用。
- **仅 Windows**：macOS / Linux 不支持。
- 个别残留目录会被安全软件保护，删除时会失败并弹出诊断窗（给出原因与处理建议）。

### 扩展规则

在 `$EngineSource` 里的 `Get-Catalog()` 增加一行即可，例如：

```powershell
New-A -Id 'penguin' -Name 'Penguin Harness' -Vendor 'Prism-Shadow' -Cat 'Desktop' `
  -Reg 'PenguinHarness' -Proc 'PenguinHarness' `
  -Cfg '%LOCALAPPDATA%\Programs\PenguinHarness' -Repo 'Prism-Shadow/penguin-harness'
```

常用参数：`-Cmd`（命令名）、`-Cfg`（配置目录）、`-Reg`（注册表显示名正则）、`-Proc`（进程名）、`-Npm` / `-Pypi` / `-Repo`（版本来源）、`-Ports` + `-Fp`（WebUI 端口与首页指纹）、`-Upd`（升级方式）。

### 许可证

MIT License，见 [LICENSE](LICENSE)。

---

## English

A **single-file PowerShell + WinForms** desktop utility for Windows that inventories which AI agents are actually installed on a machine — CLI agents, desktop clients and WebUI services — plus local Skills and MCP servers. No installer, no build step: a `.ps1` wrapped in a `.cmd` launcher and a `.lnk` shortcut.

### Features

- **Three categories**: CLI agents (Claude Code, Codex, Gemini CLI, Qwen Code, Pi Agent, …), desktop clients (Doubao Work, WorkBuddy, Cherry Studio, OpenCode Desktop, Penguin Harness, …), WebUI services (Open WebUI, Dify, ComfyUI, LibreChat, …).
- **Status states**: `running` / `installed` / `leftover config only` / `not found`; leftover configs can be sent to the Recycle Bin from the context menu.
- **Version checks**: reads the installed version and compares it against public sources — npm registry, PyPI, GitHub Releases, electron-updater `app-update.yml`. A dedicated "update?" column supports one-click upgrades or a terminal-based manual upgrade.
- **Visible progress**: overall percentage, per-item progress, elapsed time and recent output while updating; after 30/90 seconds without progress it warns that the task may be stuck and suggests what to do.
- **Skills & MCP**: scans global skill directories and MCP config files (`mcp.json`, `config.toml`, `claude_desktop_config.json`, …) and lists name, description and source path.
- **Export**: copy the list, export to CSV / JSON.

### Usage

1. Download this repository and **copy the whole folder** (`AIAgentScanner.ps1`, `AI Agent 检测器.cmd`, `创建快捷方式.cmd`).
2. Double-click `AI Agent 检测器.cmd`. It scans and checks versions on first run.
3. To get a desktop/Start-menu shortcut, run `创建快捷方式.cmd` once; it generates `app.ico` and the `.lnk`.

Command line also works:

```powershell
pwsh -NoProfile -STA -ExecutionPolicy Bypass -File .\AIAgentScanner.ps1
```

### Requirements

| Item | Requirement |
| --- | --- |
| OS | Windows 10 / 11 (uses WinForms, registry, `Get-NetTCPConnection`) |
| PowerShell | Built-in 5.1 or PowerShell 7; both verified to produce identical results |
| Admin | Not required |
| Network | Needed for latest-version lookups; upgrades need npm / uv / winget |

> Keep `AIAgentScanner.ps1` encoded as **UTF-8 with BOM**. Saving it as plain UTF-8 breaks non-ASCII text and throws parse errors under PowerShell 5.1.

### Data sources

| What | Where it comes from |
| --- | --- |
| CLI agents | Commands on `PATH`, `~\.xxx` config dirs, npm/PyPI packages |
| Desktop clients | Registry uninstall entries (`DisplayName` / `InstallLocation` / `DisplayIcon`), install dirs, running processes |
| WebUI services | Listening ports + landing-page fingerprint (e.g. `Ollama is running`) |
| Installed version | Registry `DisplayVersion`, file version, `--version`, npm package.json, version file |
| Latest version | npm registry / PyPI / GitHub Releases / electron-updater `app-update.yml` |
| Skills | Global dirs such as `~\.claude\skills`, `~\.codex\skills`, `~\.workbuddy\skills` (parses `SKILL.md` frontmatter) |
| MCP | `mcp.json`, `config.toml`, `claude_desktop_config.json`, `.mcp.json` |

### Known limitations

- **Catalog-based detection**: only products present in the built-in rule table are recognized. New tools require a one-line rule in `Get-Catalog()`.
- **Products without a public version feed** (Doubao Work, WorkBuddy, OpenOfficeAI, …) check for updates inside their own UI. Their "latest version" cell shows **in-app**, and clicking it only asks whether to open the application.
- **Windows only** — macOS/Linux are not supported.
- Some leftover directories are protected by security software; deletion then fails and opens a diagnostic dialog with the reason and next steps.

### License

MIT — see [LICENSE](LICENSE).
