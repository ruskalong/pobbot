<p align="center">
  <img src="./assets/pobbot-hero-banner.png" alt="PobBot — 天生跨平台，让本机 AI 回到平静纸面：macOS、Linux、Windows、CLI、Web、iOS、Android 与 Apple Watch，基于纯 ACP 协议与 E2EE 中继。" width="100%" />
</p>

<p align="center">
  <a href="./README.md">English</a> · <strong>简体中文</strong>
  &nbsp;&nbsp;|&nbsp;&nbsp;
  <a href="https://github.com/ruskalong/pobbot/releases/latest">Releases</a> ·
  <a href="https://github.com/ruskalong/pobbot-subagents">pobbot-subagents</a> ·
  <a href="./SECURITY.md">安全说明</a> ·
  <a href="https://pobbot.com">pobbot.com</a>
</p>

<p align="center">
  <sub><strong>天生跨平台：</strong>macOS · Linux · Windows · CLI · Web（Releases）&nbsp;|&nbsp; iOS（即将上线）&nbsp;|&nbsp; Android · Apple Watch（规划中）</sub>
</p>

---

## 为什么做 PobBot

在单一终端窗口里，如今的 AI 编程与研究助手已经很强。但一旦进入跨设备、长周期的真实工作，往往会撞上三堵结构性的墙：

1. **会话被锁死在单个终端里** — 任务跑在某一桌面机器的某个标签页上。离开工位后，既看不到执行进度，也难以在窄屏上读清长篇 Markdown，更无法快速完成一次关键审批。
2. **工具碎片化与重复防火墙** — 每个 AI CLI 各有一套界面、配置与授权弹窗。不少套壳工具还在宿主 Agent 的沙盒外面再叠一层脆弱的正则命令拦截器，既容易误伤，又没有带来真正的安全提升。
3. **公共复用与隐私上下文难分离** — 好用的子智能体角色与确定性工作流常常和私有笔记、本机路径、客户资料混在一起，想分享给团队或社区时极易误泄。

## 第一性原理：让本机 AI 回到平静纸面

PobBot 是一套**本地优先、极简纸面风格的多智能体工作台与移动端伴侣**，围绕三条清晰的边界构建：

- **统一协议（`Pure ACP`）** — 通过标准 ACP stdio JSON-RPC 连接你本机已有的 AI 宿主（Antigravity、Claude Code、Codex CLI、DeepSeek Harness、OpenCode、Gemini CLI、Kimi CLI、Qwen Code、Goose、Kiro CLI、Augment，以及 `PATH` 中任意 `*-acp` 可执行文件）。**零自定义 Shell 命令防火墙**，命令沙盒与执行策略完全由上游宿主 AI 负责。
- **平静阅读面（`Safari-Paper`）** — 桌面端提供仅绑定 `127.0.0.1` 且启用严格 CSP 的本地网页工作台；手机端（**iOS & Android**）坚持纯粹的双标签结构（**`会话 · 纸页`**），底层直接读写本地或 iCloud Obsidian Markdown Vault。
- **开源方法论，私有数据留本地（`pobbot-subagents`）** — 通用角色与确定性技能存放在公开 MIT 仓库 [`ruskalong/pobbot-subagents`](https://github.com/ruskalong/pobbot-subagents)，个人/团队私有规则与客户上下文（`shareable: false`）严格留在本地设备，通过 Git 式三路合并保持同步。

| 维度 | 常见 AI 套壳工具 | PobBot |
| --- | --- | --- |
| **宿主接入协议** | 私有适配或绑定单一厂商 | 纯 ACP stdio JSON-RPC + 动态 `*-acp` 自动扫描 |
| **执行安全边界** | 重复叠加正则黑名单 / 保姆拦截层 | 完全委托上游 ACP 宿主（`AllowAllGuarded` / `ReadOnlyAuto` / `AskEveryTime`） |
| **知识与记忆** | 封闭云端数据库 | 本地 / iCloud Obsidian Markdown Vault + SQLite FTS5 |
| **移动端远程连接** | 云端会话托管与回放 | 局域网直连（`_pobbot._tcp`）+ E2EE v2 WebSocket 中继（`wss://relay.pobbot.com`） |
| **子智能体复用** | 复制粘贴提示词，易混入隐私 | 双层公私隔离 + Git 式三路同步 + 默认阻断的 `--strict-oss` 晋升门禁 |

---

## 全平台分发矩阵

> 天生跨平台 — macOS、Linux、Windows、CLI 与 Web 通过 Releases 分发；iOS 即将上线；Android 与 Apple Watch 规划中。本公开仓库（`ruskalong/pobbot`）是**洁净室对外门面、安装脚本与 Release 分发中心**，不包含客户端源码。

| 平台 | 分发形态 | 安装 / 入口 | 状态 |
| --- | --- | --- | --- |
| **macOS** | Apple Silicon / Universal DMG + 菜单栏/Dock 应用 + `pob` CLI | [Releases](https://github.com/ruskalong/pobbot/releases/latest) 或 `install.sh` | Releases |
| **Linux** | `x86_64` / `aarch64` `pob` CLI + 系统托盘 + `.desktop` 启动器 + Web 工作台 | `install.sh` + `pob tray` / `pob serve` | Releases |
| **Windows** | `x86_64` `pob.exe` CLI + 系统托盘 + 开始菜单快捷方式 + Web 工作台 | `install.ps1` + `pob tray` / `pob serve` | Releases |
| **CLI 与本地 Web 工作台** | 跨平台 `pob` 二进制（AI-Native `--json`）+ `127.0.0.1` Safari-Paper 工作台 | `pob serve`（`pob web` 别名） | Releases |
| **iOS** | 纯粹双标签（`会话 · 纸页`）、E2EE 中继 + LAN 直连、iCloud Obsidian Vault | App Store / TestFlight | 即将上线 |
| **Android** | 纯粹双标签（`会话 · 纸页`）、E2EE 中继 + LAN 直连、本地 Markdown Vault | APK / Play Store | 规划中 / 即将上线 |
| **Apple Watch** | 腕上单键确认（批准 / 拒绝 / 继续）伴侣 | App Store / TestFlight | 规划中 / 即将上线 |

---

## 1 分钟快速开始

安装脚本强制仅走 HTTPS，解压前执行 `SHA256SUMS.txt` 校验（失败即终止），严格拒绝路径穿越与符号链接，并采用原子替换安装。

### macOS 与 Linux

```bash
curl -fsSL https://raw.githubusercontent.com/ruskalong/pobbot/main/install.sh | sh
```

本地下载运行支持参数：`--version <ver>`、`--install-dir <abs-path>`、`--no-desktop`、`--no-modify-path`。

### Windows（PowerShell）

```powershell
irm https://raw.githubusercontent.com/ruskalong/pobbot/main/install.ps1 | iex
```

本地运行支持参数：`-Version <ver>`、`-InstallDir <abs-path>`、`-NoDesktop`、`-NoModifyPath`。

### 首次运行与 AI-Native 命令

```bash
# 校验已安装版本
pob --version

# 查看工作区、模型与 PATH 中自动发现的 ACP 宿主
pob status --json

# 列出内置 ACP 预设与动态扫描到的 *-acp 可执行文件
pob acp list --json

# 启动本地 Safari-Paper 网页工作台（严格仅绑定 127.0.0.1）
pob serve

# 启动跨平台系统托盘并守护本地工作台服务
pob tray
```

---

## 工作原理

<p align="center">
  <img src="./assets/pobbot-architecture.png" alt="PobBot 系统架构图 — 本机 ACP 宿主通过纯 ACP 协议连接 PobBot Local Hub（CLI、托盘、127.0.0.1 Web 工作台、Obsidian Vault），通过局域网或 E2EE v2 中继连接双标签手机端（iOS &amp; Android），并与双层 pobbot-subagents 生态执行三路双向同步。" width="100%" />
</p>

```mermaid
flowchart LR
    subgraph Hosts["本机 ACP 宿主"]
        H1["Antigravity · Claude Code · Codex"]
        H2["DeepSeek Harness · OpenCode · Gemini"]
        H3["Kimi · Qwen · Goose · Kiro · Augment · *-acp"]
    end

    subgraph Hub["PobBot Local Hub（macOS / Linux / Windows）"]
        CLI["pob CLI（--json）与系统托盘"]
        WEB["本地 Web 工作台（127.0.0.1 · 严格 CSP）"]
        VAULT["Obsidian Markdown Vault（本地 / iCloud · FTS5）"]
    end

    subgraph Mobile["手机与手表端（iOS · Android · Apple Watch）"]
        MOB["纯粹双标签：会话 · 纸页"]
        WATCH["Apple Watch（规划中）：批准 · 拒绝 · 继续"]
    end

    subgraph Fleet["双层子智能体生态"]
        PUB["公开 MIT 核心：ruskalong/pobbot-subagents"]
        FW["隐私防火墙（--strict-oss · 28 KB 预算护栏）"]
        PRIV["私有本地库（shareable: false）"]
    end

    Hosts <-->|"纯 ACP（stdio JSON-RPC）"| Hub
    Hub <-->|"LAN 直连（_pobbot._tcp）或 E2EE v2 中继"| Mobile
    Hub <-->|"pob atoms sync / pob-subagents sync（三路）"| FW
    PUB -->|"拉取（SHA-256）"| FW
    FW <-->|"YAML 字段级合并 + diff3"| PRIV
```

### 纯 ACP 宿主桥接

PobBot 内置 11 个 ACP 预设（`antigravity`、`claude-code`、`codex`、`dsh`、`opencode`、`gemini-cli`、`kimi-cli`、`qwen-code`、`goose`、`kiro-cli`、`augment`），并自动扫描登录 Shell `PATH` 中的任意 `*-acp` 程序。

PobBot 直接遵循 ACP 权限模式（`AllowAllGuarded`、`ReadOnlyAuto`、`AskEveryTime`），**不实现**自定义 Shell 命令正则防火墙或重复拦截层；执行安全始终由上游宿主 AI 自身负责。

### 双层子智能体生态（`pobbot-subagents`）

PobBot 与开源子智能体及确定性技能仓库深度配合：

- **公开社区核心**：[`https://github.com/ruskalong/pobbot-subagents`](https://github.com/ruskalong/pobbot-subagents)（MIT 协议，国内同步镜像 `pobbot.com`；旧名 `pobbot-atoms` 保留 GitHub 自动重定向）。
  - **57 个公开子智能体**：**44 个标准核心角色**（覆盖 9 个清晰前缀：`dev`、`qa`、`review`、`design`、`data`、`find`、`note`、`ops`、`team`）+ **13 个垂类包角色**（2 个包：`game-2d` 9 个、`industry-research` 4 个）。
  - **15 个确定性技能**：含新增 **`slides-craft`**（厂商中立的 16:9 PPTX / 幻灯片构建、预检与只读审查 CLI，绑定 `note-slides` 与 `review-slides`）。
- **个人 / 团队私有库（`shareable: false`）**：私有项目流、团队规则与客户资料仅留存在本地设备，默认禁止晋升至公开仓库。
- **Git 式三路双向同步（`pob atoms sync` / `pob-subagents sync`，兼容别名 `pob-atoms`）**：
  - 子命令：`status`、`diff`、`merge`、`resolve`、`promote`、`rollback`。
  - 支持 YAML frontmatter 字段级合并、纯 `diff3` 正文合并、以及基于 SHA-256 的二进制资产追踪。
  - 写入前强制执行 **`28 KB`（`28,000 B`）宿主路由预算护栏**（`E_HOST_BUDGET_EXCEEDED`），防止宿主因总字节超限静默丢弃专家角色。
  - **默认阻断（Fail-Closed）的开源晋升**：`promote` 在数据离开本机前强制运行 `--strict-oss` 与本地 `deny-terms` 扫描。

外部 AI Agent 或社区贡献者无需安装 PobBot 客户端，可直接访问 [`ruskalong/pobbot-subagents`](https://github.com/ruskalong/pobbot-subagents) 浏览或贡献公开子智能体与技能。

---

## 明确的产品边界与非目标

为了保持克制、稳定与可预期，PobBot 明确坚持以下边界：

- **不包含本地语音识别（ASR）、听写或麦克风录音** — PobBot 没有内置 ASR 模型、录音页面或「速记」入口。手机端（iOS & Android）严格保持 **2 个标签：`会话 · 纸页`**。
- **最小化移动端系统权限** — iOS 仅声明 `NSLocalNetworkUsageDescription`（Bonjour 局域网配对）、`NSCameraUsageDescription`（扫码配对与拍照）和 `NSFaceIDUsageDescription`（Secure Enclave 解锁与审批签名）。不包含 `NSMicrophoneUsageDescription`、`NSSpeechRecognitionUsageDescription` 或 `RECORD_AUDIO`。
- **不依赖 OpenSSL / AWS-LC 原生 TLS** — 跨平台 Rust 网络层统一使用 `rustls` + `ring`。
- **不叠加自定义 Shell 命令防火墙** — 命令沙盒与执行策略完全委托给上游 ACP 宿主。

---

## 仓库拆分说明

| 仓库 | 可见性 | 职责 |
| --- | --- | --- |
| [`ruskalong/pobbot`](https://github.com/ruskalong/pobbot) | 公开 | 对外门面文档、安装脚本（`install.sh` / `install.ps1`）、Release 分发物与 Issue 追踪 |
| [`ruskalong/pobbot-subagents`](https://github.com/ruskalong/pobbot-subagents) | 公开（MIT） | 57 个公开子智能体、2 个垂类包、15 个确定性技能与 `pob-subagents` CLI（旧名 `pobbot-atoms` 自动重定向） |
| `ruskalong/pobbot-src` | 私有 | 客户端应用与 Rust 核心源码 |

---

## 问题反馈与安全

- 缺陷报告：请使用 [Bug Report 模板](./.github/ISSUE_TEMPLATE/bug_report.md)。
- 功能建议：请使用 [Feature Request 模板](./.github/ISSUE_TEMPLATE/feature_request.md)。
- 安全漏洞：请先阅读 [`SECURITY.md`](./SECURITY.md)，通过私密渠道披露。
