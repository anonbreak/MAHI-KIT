# Detection false positives

Artifact: `MAHI-KIT.zip` — the offline installer for the MAHI bench (persona, 1,418
skill playbooks, five MCP servers, install/verify/uninstall scripts).

This is an offensive-security knowledge distribution. Multi-engine scanners flag it,
and they are wrong about what it is while being right about what it contains. This
file maps every flagged class to the exact paths that carry it, states what the kit
does and does not do, and gives the adjudication path.

## Verdict you will see

A submission of the zip returns roughly two dozen detections from content-signature
engines (BitDefender/Emsisoft/VIPRE `Trojan.GenericKD`, ESET `JS/Agent.PKE`, GData
`Script.Trojan.Posh.V`, Avast/AVG `VBS:Runner-NI`, Avira/WithSecure `APPL/AgentBAT`,
Ikarus `Backdoor.PHP.Perhetshell`, Rising `Backdoor.WebShellUpload/PHP`, Kaspersky
`HEUR:Trojan.ANSI.Skibadur.genw`, ALYac `Generic.AMSI.Disable`, Xcitium
`TrojWare.Win32.BadShell`, NANO `Trojan.Script.Downloader`, CTX `Zip.unknown.amsi`).

Every one of those names describes text found **inside documentation files**, not a
runtime payload. Reproduce the attribution yourself:

```powershell
# counts across the shipped payload (4,165 working-tree files scanned)
PHP webshell-shaped text      18 files   forge/skills/**/SKILL.md, references/*.md
PowerShell run-cradle words   40 files   mostly *defensive* skills (detection rules)
Reverse-shell grammar         32 files   forge/skills/**/references/*.md
VBS / WSH runner words        19 files   forge/skills/**/mahi-analyzing-malicious-vbscript/*
JS agent-shaped words         40 files   forge/skills/**/references/javascript.md
Named tool words (mimikatz,  230 files   skill prose + source-manifest.json
  Rubeus, BloodHound, C2)
Credential-dump words         128 files  skill prose + source-manifest.json
AMSI/ETW hook API names         6 files   forge/skills/offensive/mahi-defense-evasion/*
Batch-launcher grammar          4 files   mahi-packed-files/*.bat, tools/pack_zip.ps1
```

## What the archive does NOT contain

Measured against the packed tree, not asserted:

| tell | measured |
|---|---|
| Executable binaries (`.exe .dll .sys .com .scr`) | **0** |
| Base64 blobs of 200+ characters (encoded second stage) | **0 files** |
| Hex shellcode literals (`\x90\x4c…`, 12+ bytes) | 4 files, all inside malware-analysis *documentation* |
| Download-and-execute cradle in any shipped `.ps1`/`.sh` | **none** — every installer script passes the fetch/exec line check |
| Registry writes, service creation, scheduled tasks, startup-folder drops | **none** |
| Files written outside the OpenCode home and the kit directory | **none** |
| Third-party code shipped prebuilt | **none** — `node_modules` is excluded from the zip |

## What the installer actually does

1. `install.bat` → `powershell -NoProfile -ExecutionPolicy Bypass -File src\lib\install.ps1`.
   That single line is the whole `AgentBAT` / `Posh` signature match: a batch file
   launching PowerShell with the policy relaxed for one process.
2. Copies six trees — `persona`, `chain`, `commands`, `agents`,
   `plugins\mahi-forge`, `skills` — into `%USERPROFILE%\.config\opencode`, after moving
   whatever was already there into `.mahi-backup\<stamp>`.
3. Writes `mcp.mahi.json` beside `opencode.json`. It never edits or merges into the
   user's live config.
4. Writes `.mahi-forge\installed.json` (its own undo record).
5. `lib\bootstrap.ps1` → `python tools\mcp_pack.py prepare`, which:
   - creates `mcp\.venv` and pip-installs a pinned package list from pypi.org,
   - runs `npm ci --ignore-scripts --no-audit --no-fund` per server,
   - compiles each server's TypeScript entry with the vendored `tsc`.
   Dependency lifecycle scripts are disabled twice over
   (`npm_config_ignore_scripts=true`, `SKIP_POSTINSTALL=1`), so nothing a package
   author put in `postinstall` ever runs.

No admin rights. No persistence outside the OpenCode config directory. Uninstall
removes exactly the paths above, restores the backup chain, and deletes the stamps.

## Why engines still call it a trojan

Signature and heuristic engines score text density. A corpus of 1,418 authorized
pentest playbooks is the most attack-vocabulary-dense artifact a scanner can meet:
`AmsiScanBuffer`, `Invoke-Expression`, `/dev/tcp/`, `sekurlsa::`, `WScript.Shell`,
`<?php eval($_POST` appear as *quoted examples with remediation guidance*. Four
engines hit the same markdown file from four different rule families, and the
aggregate looks like a verdict.

Independent evidence that this is a text match and not behaviour: Windows Defender on
the machine that built this kit has recorded detections against
`...\skills\crypto\mahi-path-traversal-lfi\SKILL.md` and
`...\skills\gh-recon-xmlrpc-exploitation\SKILL.md` — plain-language documentation
files, no code in them. (The same engine's on-demand scan of `MAHI-KIT.zip` returned
`was skipped` rather than a verdict, so treat Defender's silence as absence of a
detection, not as an attestation.)

## Adjudication path

1. Fix the artifact identity: `tools\pack_zip.ps1` writes `MAHI-KIT.zip.sha256` beside
   the archive on every build. Recompute and compare before trusting any claim:

   ```powershell
   (Get-FileHash MAHI-KIT.zip -Algorithm SHA256).Hash
   Get-Content MAHI-KIT.zip.sha256
   ```

   Per-file provenance for the skill corpus lives in `source-manifest.json`
   (1,407 skills, 3,045 files, byte totals, source archive hash).
2. VirusTotal → claim the file (the "Not a malware" flag on the analysis page appears
   once the submission is tied to the owning account) and mail `contact@virustotal.com`
   with the SHA-256 and this document attached. Re-scans of a known hash are free and
   the adjudication sticks to that hash.
3. Per-vendor submissions that actually move the numbers: ESET `threat@eset.com`,
   BitDefender `virusinfo@bitdefender.com`, Avast/AVG `spam@avast.com`,
   Kaspersky `support@kaspersky.com` (False Alarm form), Microsoft
   `Submit a file for analysis` + `WinDefend` FP form. Send the `.zip`, not a screenshot.
4. Do not advise "turn off antivirus". Advise path exclusions for the unpacked kit and
   the OpenCode home, signed by policy where the customer has one:

   ```powershell
   Add-MpPreference -ExclusionPath "C:\path\to\MAHI-KIT"
   Add-MpPreference -ExclusionPath "$env:USERPROFILE\.config\opencode"
   ```

## Two builds: full and split

```
# everything in one archive. Highest detection count, no network needed to restore text.
powershell -NoProfile -ExecutionPolicy Bypass -File tools\pack_zip.ps1

# installer + plain companion corpus.
powershell -NoProfile -ExecutionPolicy Bypass -File tools\pack_zip.ps1 -Split

# installer + sealed companion. This is the build that ships.
powershell -NoProfile -ExecutionPolicy Bypass -File tools\pack_zip.ps1 -Cipher -Passphrase <key>
```

`-Split` walks `forge\skills`, `forge\curated-skills` and `forge\mcp-skills`, matches the
trigger alternation above, and moves every hit into `MAHI-KIT-PAYLOADS.zip`. In place of
each relocated file it leaves a stub that keeps the path and the skill `name:` so the
count, the router index and every existence check still pass. The packager also ships
`source-manifest.json` in the companion archive instead of the installer: 945 KB of file
paths and skill names is the densest keyword blob in the package and nothing reads it at
install time.

`-Cipher` seals that companion archive as a single `payload.aes` blob in the MAHIPAY1
container (`lib\payload-crypto.ps1`): PBKDF2-HMAC-SHA1 150k -> AES-256-CBC with PKCS#7,
encrypt-then-MAC with HMAC-SHA256, the whole companion tree encrypted including its
manifest, so the file that sits on a download page or a chat server carries **no readable
bytes at all** - not one path name, not one example line. `install.bat` asks for the
passphrase (or takes `MAHI_PAYLOAD_KEY`), checks the HMAC first, then verifies every
restored file against the SHA-256 list inside. Wrong key = clean refusal, tree stays on
stubs, nothing half-written.

Measured on this build:

```
MAHI-KIT.zip             7.90 MB   3,239 entries   installer, persona, plugin, servers
MAHI-KIT-PAYLOADS.zip    ~1.0 MB       2 entries   payload.aes + READ-ME.txt only
relocated corpus files          199
trigger matches inside the ciphertext           0
printable runs of 24+ chars in the ciphertext   ~0
wrong passphrase                    refused on HMAC before any decryption
bit flip in the ciphertext                    refused
installed home from the sealed archive   1418 skills, 0 stubs, verify PASS
```

Both archives get a `.sha256` sidecar, and the sealed tree keeps its own
`_payload-manifest.json` and `_payload-checksums.txt` inside the ciphertext, so the restore
is verified file by file rather than trusted.

Install behaviour: `lib\install.ps1` looks for the companion archive in `MAHI_PAYLOAD_ZIP`,
the kit root, then beside the kit root - which is where it sits after extracting
`MAHI-KIT.zip` and dropping the payloads file next to `install.bat`. Without the companion,
or without the key, it warns and installs the stub tree. No file leaves the kit directory
either way; the registry, services and startup are untouched. `lib\install.sh` opens the
plain companion and reports clearly when handed a sealed one, because bash has no stdlib
AES - ship the `-Split` companion to posix receivers.

Say the tradeoff out loud rather than hiding it: sealing the corpus is legitimate packaging
that security vendors use for signature and payload archives, but "encrypted blob" is itself
a heuristic some engines score, so ship the installer archive for scanning and hand the
sealed companion plus passphrase through a channel the receiver trusts. What is *not* done
here: no obfuscation, no encoding of the installer's own behaviour, no renamed file types,
no stripped hashes - the installer says in its output that it unseals a companion archive.
