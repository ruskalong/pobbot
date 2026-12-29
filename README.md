<p align="center">
  <img src="./assets/pobbot-hero-banner.png" alt="PobBot — Born cross-platform. Your host AIs, on calm paper: macOS, Linux, Windows, CLI, Web, iOS, Android, and Apple Watch over pure ACP and E2EE relay." width="100%" />
</p>

<p align="center">
  <strong>English</strong> · <a href="./README.zh-CN.md">简体中文</a>
  &nbsp;&nbsp;|&nbsp;&nbsp;
  <a href="https://github.com/ruskalong/pobbot/releases/latest">Releases</a> ·
  <a href="https://github.com/ruskalong/pobbot-subagents">pobbot-subagents</a> ·
  <a href="./SECURITY.md">Security</a> ·
  <a href="https://pobbot.com">pobbot.com</a>
</p>

<p align="center">
  <sub><strong>Born cross-platform:</strong> macOS · Linux · Windows · CLI · Web (Releases) &nbsp;|&nbsp; iOS (Coming Soon) &nbsp;|&nbsp; Android · Apple Watch (Planned)</sub>
</p>

---

## Why This Exists

Modern AI coding and research agents are strong at reasoning inside a single terminal, yet working with them across devices and long projects still hits three structural walls:

1. **Terminal-bound workspaces** — Sessions live inside one terminal tab on one machine. Stepping away from your desk means losing sight of active runs, reading long Markdown output on a cramped screen, or failing to approve a step quickly.
2. **Fragmented tools and duplicate guardrails** — Every AI CLI ships its own UI, config format, and permission prompt. Wrapper tools often layer brittle regex firewalls on top of the host agent's own sandbox, creating false blocks without adding real security.
3. **Public reuse vs. private context** — Useful subagent roles and deterministic workflows are hard to share when they sit tangled inside private notes, local paths, and client material.

## First Principles: Your Host AIs, on Calm Paper

PobBot is a **local-first, paper-clean multi-agent workbench and mobile companion** built around three plain boundaries:

- **One protocol (`Pure ACP`)** — PobBot bridges your existing desktop agents (Antigravity, Claude Code, Codex CLI, DeepSeek Harness, OpenCode, Gemini CLI, Kimi CLI, Qwen Code, Goose, Kiro CLI, Augment, and any `*-acp` binary in `PATH`) over standard ACP stdio JSON-RPC. **Zero custom shell-command firewalls** — the upstream host AI remains the sole authority for its own sandbox and execution policy.
- **Calm reading surfaces (`Safari-Paper`)** — A desktop workbench bound strictly to `127.0.0.1` with strict CSP, paired with a pure 2-tab mobile app (**iOS & Android — `Chats · Paper`**) backed by your local or iCloud Obsidian Markdown Vault.
- **Open methodology, private data (`pobbot-subagents`)** — Public, reusable specialist roles and skills stay in [`ruskalong/pobbot-subagents`](https://github.com/ruskalong/pobbot-subagents) (MIT), while your private overlays and client context stay strictly on your own devices (`shareable: false`), kept in sync through a Git-style 3-way merge.

| Dimension | Typical AI Wrapper | PobBot |
| --- | --- | --- |
| **Agent protocol** | Bespoke adapters or vendor lock-in | Pure ACP stdio JSON-RPC + dynamic `*-acp` discovery |
| **Execution safety** | Duplicate regex denylists / nanny layers | Delegated strictly to upstream ACP host (`AllowAllGuarded` / `ReadOnlyAuto` / `AskEveryTime`) |
| **Knowledge & memory** | Opaque cloud database | Local / iCloud Obsidian Markdown Vault with SQLite FTS5 |
| **Remote mobile access** | Cloud-hosted session replay | Direct LAN discovery (`_pobbot._tcp`) + E2EE v2 WebSocket Relay (`wss://relay.pobbot.com`) |
| **Subagent reuse** | Copy-pasted prompts mixing private data | Two-layer public/private fleet with 3-way sync and fail-closed `--strict-oss` promotion |

---

## All-Platform Distribution Matrix

> Born cross-platform — macOS, Linux, Windows, CLI, and Web ship in Releases; iOS is coming soon; Android and Apple Watch are planned. This public repository (`ruskalong/pobbot`) is the **clean-room front-door, installer, and release distribution hub** with zero client source code.

| Platform | Artifacts | Install / Entry | Status |
| --- | --- | --- | --- |
| **macOS** | Apple Silicon / Universal DMG + Menu Bar & Dock app + `pob` CLI | [Releases](https://github.com/ruskalong/pobbot/releases/latest) or `install.sh` | Releases |
| **Linux** | `x86_64` / `aarch64` `pob` CLI + system tray + `.desktop` launcher + Web Workbench | `install.sh` + `pob tray` / `pob serve` | Releases |
| **Windows** | `x86_64` `pob.exe` CLI + system tray + Start Menu shortcut + Web Workbench | `install.ps1` + `pob tray` / `pob serve` | Releases |
| **CLI & Local Web** | Cross-platform `pob` binary (`--json` AI-native) + `127.0.0.1` Safari-Paper Workbench | `pob serve` (alias of `pob web`) | Releases |
| **iOS** | Pure 2-Tab (`Chats · Paper`), E2EE Relay + LAN direct, iCloud Obsidian Vault | App Store / TestFlight | Coming Soon |
| **Android** | Pure 2-Tab (`Chats · Paper`), E2EE Relay + LAN direct, local Markdown Vault | APK / Play Store | Planned / Coming Soon |
| **Apple Watch** | Wrist one-tap Approve / Deny / Continue companion | App Store / TestFlight | Planned / Coming Soon |

---

## 1-Minute Quickstart

Both installer scripts enforce HTTPS-only downloads, verify `SHA256SUMS.txt` fail-closed before reading archive contents, reject path traversal / symlinks, and install atomically.

### macOS & Linux

```bash
curl -fsSL https://raw.githubusercontent.com/ruskalong/pobbot/main/install.sh | sh
```

Optional flags when downloading and running locally: `--version <ver>`, `--install-dir <abs-path>`, `--no-desktop`, `--no-modify-path`.

### Windows (PowerShell)

```powershell
irm https://raw.githubusercontent.com/ruskalong/pobbot/main/install.ps1 | iex
```

Optional parameters when running locally: `-Version <ver>`, `-InstallDir <abs-path>`, `-NoDesktop`, `-NoModifyPath`.

### First Run & AI-Native Commands

```bash
# Verify installed binary
pob --version

# Inspect Vault, models, and auto-discovered ACP hosts in PATH
pob status --json

# List available ACP host presets and dynamic *-acp binaries
pob acp list --json

# Launch the local Safari-Paper Web Workbench (bound strictly to 127.0.0.1)
pob serve

# Run the desktop tray daemon (Linux D-Bus / Windows tray / macOS app)
pob tray
```

---

## How It Works

<p align="center">
  <img src="./assets/pobbot-architecture.png" alt="PobBot Architecture — Local ACP host agents connected via pure ACP to the PobBot Local Hub (CLI, tray, 127.0.0.1 Web Workbench, Obsidian Vault), paired with the 2-tab Mobile App (iOS &amp; Android) over LAN or E2EE v2 Relay, and synced to the two-layer pobbot-subagents ecosystem." width="100%" />
</p>

```mermaid
flowchart LR
    subgraph Hosts["Local ACP Hosts"]
        H1["Antigravity · Claude Code · Codex"]
        H2["DeepSeek Harness · OpenCode · Gemini"]
        H3["Kimi · Qwen · Goose · Kiro · Augment · *-acp"]
    end

    subgraph Hub["PobBot Local Hub (macOS / Linux / Windows)"]
        CLI["pob CLI (--json) & System Tray"]
        WEB["Local Web Workbench (127.0.0.1 · Strict CSP)"]
        VAULT["Obsidian Markdown Vault (Local / iCloud · FTS5)"]
    end

    subgraph Mobile["Mobile & Watch (iOS · Android · Apple Watch)"]
        MOB["Pure 2-Tab: Chats · Paper"]
        WATCH["Apple Watch (Planned): Approve · Deny · Continue"]
    end

    subgraph Fleet["Two-Layer Subagent Ecosystem"]
        PUB["Public MIT Core: ruskalong/pobbot-subagents"]
        FW["Privacy Firewall (--strict-oss · 28 KB Guard)"]
        PRIV["Private Local Vault (shareable: false)"]
    end

    Hosts <-->|"Pure ACP (stdio JSON-RPC)"| Hub
    Hub <-->|"LAN Direct (_pobbot._tcp) or E2EE v2 Relay"| Mobile
    Hub <-->|"pob atoms sync / pob-subagents sync (3-way)"| FW
    PUB -->|"Pull (SHA-256)"| FW
    FW <-->|"YAML Field Merge + diff3"| PRIV
```

### Pure ACP Host Bridge

PobBot ships 11 built-in ACP presets (`antigravity`, `claude-code`, `codex`, `dsh`, `opencode`, `gemini-cli`, `kimi-cli`, `qwen-code`, `goose`, `kiro-cli`, `augment`) and automatically discovers any `*-acp` executable in your login shell `PATH`.

PobBot follows ACP permission modes (`AllowAllGuarded`, `ReadOnlyAuto`, `AskEveryTime`) directly and does **not** implement custom shell-command regex firewalls or duplicate nanny layers. Host AI execution safety stays strictly inside the upstream ACP host.

### Two-Layer Subagent Ecosystem (`pobbot-subagents`)

PobBot pairs naturally with the open-source subagent and deterministic skills standard repository:

- **Public Community Core**: [`https://github.com/ruskalong/pobbot-subagents`](https://github.com/ruskalong/pobbot-subagents) (MIT, with automatic mirror at `pobbot.com`; legacy alias `pobbot-atoms` auto-redirects).
  - **57 public subagents**: **44 Standard Core** roles across 9 clear prefixes (`dev`, `qa`, `review`, `design`, `data`, `find`, `note`, `ops`, `team`) + **13 Pack roles** across 2 packs (`game-2d` with 9 roles, `industry-research` with 4 roles).
  - **15 deterministic skills**, including `slides-craft` (vendor-neutral 16:9 PPTX / slide deck builder, preflight, and read-only auditor bound to `note-slides` and `review-slides`).
- **Private Personal / Team Vault (`shareable: false`)**: Your custom project workflows, team rules, and client material stay local on your own devices and are blocked from upstream publication by default.
- **Git-Style 3-Way Bidirectional Sync (`pob atoms sync` / `pob-subagents sync`, legacy alias `pob-atoms`)**:
  - Subcommands: `status`, `diff`, `merge`, `resolve`, `promote`, `rollback`.
  - Field-level YAML frontmatter merge, pure `diff3` Markdown body merge, and SHA-256 binary asset tracking.
  - Pre-write **`28 KB` (`28,000 B`) host routing budget guard** (`E_HOST_BUDGET_EXCEEDED`) so specialist roles are never silently evicted by host agent limits.
  - **Fail-closed OSS promotion**: `promote` runs `--strict-oss` and local `deny-terms` checks before anything can leave your machine.

For external AI agents and community contributors who want to browse or contribute open-source subagents and skills without using the PobBot app, start directly at [`ruskalong/pobbot-subagents`](https://github.com/ruskalong/pobbot-subagents).

---

## Explicit Product Boundaries & Non-Goals

To keep PobBot small, fast, and predictable, the following boundaries are enforced:

- **No local ASR, dictation, or microphone capture** — PobBot does not ship speech recognition models, audio recording tabs, or quick-capture voice views. The mobile app (iOS & Android) is strictly **2 tabs: `Chats · Paper`**.
- **Minimal mobile OS permissions** — On iOS, only `NSLocalNetworkUsageDescription` (Bonjour host pairing), `NSCameraUsageDescription` (QR pairing and photo capture), and `NSFaceIDUsageDescription` (Secure Enclave unlock and approval signing). Zero `NSMicrophoneUsageDescription`, `NSSpeechRecognitionUsageDescription`, or `RECORD_AUDIO`.
- **No OpenSSL / AWS-LC TLS dependencies** — Networking uses `rustls` with the `ring` crypto provider across platforms.
- **No custom shell-command firewall** — Upstream ACP hosts enforce their own command sandboxes and execution policies.

---

## Repository Separation

| Repository | Visibility | Purpose |
| --- | --- | --- |
| [`ruskalong/pobbot`](https://github.com/ruskalong/pobbot) | Public | Front-door docs, installers (`install.sh` / `install.ps1`), release artifacts, issue tracker |
| [`ruskalong/pobbot-subagents`](https://github.com/ruskalong/pobbot-subagents) | Public (MIT) | 57 open-source subagents, 2 domain packs, 15 deterministic skills, `pob-subagents` CLI (legacy alias: `pobbot-atoms`) |
| `ruskalong/pobbot-src` | Private | Client application and Rust core source code |

---

## Reporting Issues & Security

- Bugs: open an issue using the [Bug Report template](./.github/ISSUE_TEMPLATE/bug_report.md).
- Feature requests: use the [Feature Request template](./.github/ISSUE_TEMPLATE/feature_request.md).
- Security vulnerabilities: please review [`SECURITY.md`](./SECURITY.md) before reporting privately.
