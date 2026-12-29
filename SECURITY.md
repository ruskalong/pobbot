# Security Policy

## Reporting a Vulnerability

If you discover a security vulnerability in PobBot release artifacts, installer scripts (`install.sh` / `install.ps1`), the E2EE relay protocol, or the `pobbot-subagents` ecosystem, please **do not** disclose it in a public GitHub issue.

Instead, report it privately via **GitHub Security Advisories** (`Security` tab -> `Report a vulnerability` on this repository).

Please include:
- Affected release version and platform (macOS / Linux / Windows / iOS / Android)
- Minimal reproduction steps or proof of concept
- Expected vs. actual security impact

## Security Model Summary

PobBot is built around minimal, auditable boundaries:

- **Pure ACP Execution Boundary** — PobBot does not implement duplicate shell-command regex firewalls or custom command denylists. Command execution sandboxing and approval enforcement remain the responsibility of the upstream ACP host (Antigravity, Claude Code, Codex CLI, DeepSeek Harness, OpenCode, etc.), following ACP permission modes (`AllowAllGuarded` / `ReadOnlyAuto` / `AskEveryTime`).
- **Local-First Web Workbench** — `pob serve` (`pob web`) binds strictly to loopback (`127.0.0.1`) with a strict Content Security Policy (`default-src 'self'; script-src 'self'; style-src 'self'; object-src 'none'; frame-ancestors 'none'; base-uri 'none'`).
- **Transport & Relay Privacy** — LAN pairing uses Bonjour (`_pobbot._tcp`). Remote traffic uses End-to-End Encrypted (E2EE v2) WebSocket relay (`wss://relay.pobbot.com`). Rust networking uses `rustls` with the `ring` crypto provider across platforms (no OpenSSL / AWS-LC native TLS build dependencies).
- **Installer Supply-Chain Integrity** — Both `install.sh` and `install.ps1` enforce HTTPS-only transport (including redirects), verify `SHA256SUMS.txt` fail-closed before reading archives, validate archive entries to block path traversal (`..`), absolute paths, and symlinks/reparse points, and extract only the single expected `pob` / `pob.exe` binary atomically.
- **Minimal Mobile Permissions** — On iOS, only `NSLocalNetworkUsageDescription`, `NSCameraUsageDescription`, and `NSFaceIDUsageDescription` are allowed. Across mobile platforms, no microphone, speech recognition, or audio recording permissions (`NSMicrophoneUsageDescription`, `NSSpeechRecognitionUsageDescription`, `RECORD_AUDIO`) are used.
- **Fail-Closed OSS Promotion** — Promoting a private subagent into [`ruskalong/pobbot-subagents`](https://github.com/ruskalong/pobbot-subagents) enforces `--strict-oss` scanning, local `deny-terms` checks, and explicit human approval.

## Repository Scope

This public repository (`ruskalong/pobbot`) holds public documentation, installers, and release distribution metadata only. Application source code is maintained privately in `ruskalong/pobbot-src`, and open-source subagents/skills live in [`ruskalong/pobbot-subagents`](https://github.com/ruskalong/pobbot-subagents).
