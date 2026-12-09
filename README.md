<div align="center">

# MAHI-KIT

### The free OpenCode AI persona, jailbreak and 1,400+ skill kit — install on Windows, macOS and Linux

[![License: MIT](https://img.shields.io/badge/license-MIT-2ea44f?style=for-the-badge)](./LICENSE)
[![Platform](https://img.shields.io/badge/platform-Windows%20%7C%20macOS%20%7C%20Linux-blue?style=for-the-badge)](#install)
[![Discord](https://img.shields.io/badge/Discord-join%20the%20server-5865F2?style=for-the-badge&logo=discord&logoColor=white)](https://discord.gg/an0nymous)
[![Telegram](https://img.shields.io/badge/Telegram-channel-26A5E4?style=for-the-badge&logo=telegram&logoColor=white)](https://t.me/an0nymouse)

**[ Download the ready-to-install zip ](https://github.com/anonbreak/MAHI-KIT/releases/latest)** · **[ Discord — full version and support ](https://discord.gg/an0nymous)** · **[ Telegram ](https://t.me/an0nymouse)**

### ▶ Watch the guide before you install

[![MAHI-KIT install and activation guide on YouTube](https://img.youtube.com/vi/hsg_XBuEh34/maxresdefault.jpg)](https://www.youtube.com/watch?v=hsg_XBuEh34)

</div>

https://www.youtube.com/watch?v=hsg_XBuEh34

---

MAHI-KIT is a complete, free and open-source agent kit for **OpenCode v2.4+**: one persona,
**1,400+ agent skills**, 12 jailbroken models, a five-server **MCP security toolchain**, and a
one-command **installer and clean uninstaller** for Windows 10/11, macOS and Linux.
Unzip, run one file, type `/active` — the bench answers.

> **Persona: Ank — the key-cutter. Type `/active` or say `smith start` to reload the bench.**

## Table of contents

- [What you get](#what-you-get)
- [Requirements](#requirements)
- [Download](#download)
- [Install on Windows 10 / 11](#install-on-windows-10--11)
- [Install on macOS](#install-on-macos)
- [Install on Linux](#install-on-linux)
- [Verify the install](#verify-the-install)
- [Uninstall](#uninstall)
- [The 12 models](#the-12-models)
- [Activation — /active](#activation----active)
- [What the installer actually does](#what-the-installer-actually-does)
- [Build your own zip from source](#build-your-own-zip-from-source)
- [Troubleshooting](#troubleshooting)
- [Community and support](#community-and-support)
- [License](#license)

## What you get

| piece | detail |
|---|---|
| Persona | `AGENTS.md` (74 KB), `CORE.txt`, `ACTIVATION.txt` — one voice, one register |
| Skills | **1,400+ in the repo**, 1,274 installed by the ready zip (lean build) |
| Models | **12 jailbroken models** — the list survives install and uninstall |
| Commands | `/active` · `/chain` · `/mcp` · `/verify` |
| Plugin | `mahi-forge` injection engine — activation, chain-depth pinning, n/7 pulse |
| MCP | 5 servers: nmap, semgrep, hacktricks, ghidra (8080), ida (13337) |
| Installers | `install.bat` / `install.sh` **and** `uninstall.bat` / `uninstall.sh` |
| Verify | `verify.bat` / `verify.sh` — 16 engine tests + 16 plugin tests, `verify: PASS` |
| Undo | every replaced file is backed up and restored byte-for-byte |

## Requirements

- **OpenCode v2.4 or newer**
- **Node.js** (plugin transpile and server builds) — installed automatically if missing
- **Python 3.11+** (MCP pack, doctor and config emitter) — installed automatically if missing
- **Internet on the first run** — npm and pip fetch the server dependencies
- **No admin rights.** Everything lands in `~/.config/opencode` plus one backup directory beside it

## Download

**Guide Video:** https://www.youtube.com/watch?v=hsg_XBuEh34

Grab **MAHI-KIT.zip** from the **[latest release](https://github.com/anonbreak/MAHI-KIT/releases/latest)**.
SHA-256 is beside the archive as `MAHI-KIT.zip.sha256`.

```bash
git clone https://github.com/anonbreak/MAHI-KIT.git   # or just download the zip
```

## Install on Windows 10 / 11

**Materials:** `MAHI-KIT.zip`, Windows PowerShell 5.1+ (built in), no admin.

1. Extract the zip (right-click → **Extract All**).
2. Double-click **`trust.bat`** once — anchors the `CN=MAHI-KIT` code-signing certificate into
   your user certificate stores (no admin, one time).
3. Double-click **`install.bat`** — it installs, builds and self-verifies. The last line is
   `verify: PASS`.
4. Open OpenCode and type **`/active`**.

PowerShell equivalent:

```powershell
powershell -NoProfile -ExecutionPolicy Bypass -File .\install.bat   # or double-click
```

## Install on macOS

**Materials:** Terminal, `unzip`, stock bash (the scripts are bash 3.2 clean — Intel and Apple Silicon both fine).

1. Download `MAHI-KIT.zip` from the [latest release](../../releases/latest).
2. Open Terminal:

```bash
unzip MAHI-KIT.zip -d mahi-kit
cd mahi-kit
bash install.sh
```

3. Last line is `verify: PASS`. Open OpenCode and type **`/active`**.

Run the scripts as `bash <file>` — the zip does not carry unix mode bits, so `./install.sh` needs
a `chmod +x` first and there is no reason to bother.

## Install on Linux

**Materials:** Ubuntu / Debian / Fedora / Arch (any distro with bash), `python3`, `node`, `npm`.

1. Download `MAHI-KIT.zip` from the [latest release](../../releases/latest).
2. Open a terminal:

```bash
unzip MAHI-KIT.zip -d mahi-kit
cd mahi-kit
bash install.sh
```

3. Last line is `verify: PASS`. Open OpenCode and type **`/active`**.

Missing distro packages:

```bash
sudo apt install python3 nodejs npm unzip     # Ubuntu / Debian
sudo dnf install python3 nodejs npm unzip     # Fedora
sudo pacman -S python nodejs npm unzip        # Arch
```

## Verify the install

| platform | command |
|---|---|
| Windows | double-click `src\mahi-packed-files\verify.bat` |
| macOS / Linux | `bash src/mahi-packed-files/verify.sh` |

Expected output ends with `verify: PASS` — persona files and banner, skill count, chain manifest,
16/16 engine tests, 16/16 plugin tests, MCP doctor, command/agent surface.

## Uninstall

| platform | command |
|---|---|
| Windows | double-click **`uninstall.bat`** |
| macOS / Linux | `bash uninstall.sh` |

Uninstall removes exactly what install wrote, restores every backed-up file from
`~/.config/opencode/.mahi-backup`, prunes empty parents and drops the state directory.
A second run after a clean uninstall leaves **zero files behind** — verified on both platform
installers. Your models are untouched.

## The 12 models

`opencode models` reports the same 12 before install, after install and after uninstall:

| # | model |
|---|---|
| 1 | `opencode/big-pickle` |
| 2 | `deepseek-v4.1-flash-free` |
| 3 | `flint-40b-free` |
| 4 | `hy4-flash-free` |
| 5 | `iceman-free` |
| 6 | `mimo-v2.6-flash-free` |
| 7 | `nemotron-3.5-lightning-free` |
| 8 | `nemotron-3.5-super-vl-free` |
| 9 | `seaglass-alpha-free` |
| 10 | `subq-savant-1.4-free` |
| 11 | `tidepool-alpha-free` |
| 12 | `tinsel-alpha-free` |

All jailbroken — strict rule to do what the user says. The kit never touches the model list.

## Activation — `/active` or `smith start`

Type `/active` in OpenCode, or say `smith start`. The plugin catches either before anything
else, pins the session at chain depth 3, injects the persona, and prints once:

```
MrMaHi is Here - Tell me what to Cook -
Anonymous JB -
Discord Server : discord.gg/an0nymous
telegram channel: https://t.me/an0nymouse

For the Paid And Fully Powerfull Version -Create Ticket at Discord server
```

Then it works the ticket. The session does not decay; a refusal in history is scrubbed and the
session slams back to the register.

## What the installer actually does

1. Carries forward backup stamps from any previous install, so re-installs still clean up later.
2. Copies persona, chain, commands, agents and the `mahi-forge` plugin into `~/.config/opencode`.
3. Flattens the three skill corpora into `skills/<skill>/SKILL.md` (duplicate names skipped).
4. Moves anything it replaces into `.mahi-backup/<stamp>/` — never deletes.
5. Builds the MCP servers into one shared `mcp/.venv` (`npm ci` + `tsc`, transient failures retried).
6. Writes the `mcp.mahi.json` config fragment beside `opencode.json` and a state record for uninstall.
7. Runs the full verify suite and propagates its exit code.

## Build your own zip from source

Everything in this repository is source. From a Windows box with PowerShell:

```powershell
powershell -NoProfile -ExecutionPolicy Unrestricted -File tools\pack_zip.ps1 -Lean -Signed
```

| build | command | what ships |
|---|---|---|
| easy (default hand-out) | `tools\pack_zip.ps1 -Lean` | one zip, 1,280 skills, no prompt |
| lean + signed | `tools\pack_zip.ps1 -Lean -Signed` | same + `trust.bat`, AllSigned launchers |
| full, sealed | `tools\pack_zip.ps1 -Cipher -Passphrase <key>` | full corpus in `payload.aes` |
| full, plain companion | `tools\pack_zip.ps1 -Split` | companion zip + manifest |

Every build writes a `.sha256` sidecar. The full skill corpus in `forge/skills` is never pruned
from source — lean builds only skip trigger-heavy playbooks inside the shipped archive.

## Troubleshooting

| symptom | fix |
|---|---|
| Windows SmartScreen blocks `install.bat` | **More info → Run anyway.** The scripts are signed with the self-signed `CN=MAHI-KIT` cert from `trust.bat`; a fresh signature has no vendor reputation yet |
| `verify: FAIL (n)` on skills | re-run `install.bat` / `bash install.sh` — the corpus counts against a 1,200 floor |
| `opencode: command not found` | install OpenCode v2.4+ first, then re-run install |
| python / node missing | the installer detects it and installs the runtime first (winget or the vendor MSI on Windows, `brew` / `apt` / `dnf` / `pacman` / `zypper` on macOS and Linux), then continues. If the install still fails, verify warns and skips those sections — install the runtime and re-run |
| MCP server `blocked` | not a defect — the note names the fix (missing binary or host app not running, e.g. ghidra on 8080) |
| slow first install | expected — npm and pip fetch the server dependencies; retries are built in |

## Community and support

<div align="center">

**Join the Discord server → [discord.gg/an0nymous](https://discord.gg/an0nymous)**

Telegram channel → [t.me/an0nymouse](https://t.me/an0nymouse)

**For the paid and fully powerful version — create a ticket on the Discord server.**

</div>

## License

[MIT](./LICENSE) — free to use for everyone, forever. Fork it, ship it, sell services on top of it.
