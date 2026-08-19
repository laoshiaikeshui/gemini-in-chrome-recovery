# Gemini in Chrome Recovery

[简体中文](README.zh-CN.md)

A small, dependency-free Windows tool for reapplying three local Chrome fields that can make the Gemini in Chrome entry disappear:

- `is_glic_eligible = true`
- `variations_country = "us"`
- the country value in `variations_permanent_consistency_country = "us"`

This project is designed for a configuration that has already been confirmed to work. It does not bypass Google account eligibility, server-side rollout, supported-region requirements, or organization policy.

## Safety properties

- Never edits Chrome registry policy, language settings, flags, extensions, or accounts.
- Refuses all writes while any `chrome.exe` process is running.
- Validates JSON before and after editing.
- Replaces only the three exact fields; it does not deserialize and rewrite the entire file.
- Creates `Local State.bak` once if it is missing and never overwrites an existing backup.
- Uses a validated temporary file and same-directory atomic replacement.
- Provides field-only undo for normal use and a separately confirmed full-file emergency restore.
- Uses no network connection, administrator rights, package manager, or third-party dependency.

## Requirements

- Windows 10 or 11
- Google Chrome using its normal user-data location
- Windows PowerShell 5.1 or PowerShell 7+
- An eligible Google account and a supported network region

## Usage

1. Save any work in Chrome and fully exit Chrome.
2. Double-click `Gemini-Chrome-Recovery.cmd`.
3. Choose an action:
   - **1 — Repair:** set the three fields to `true / us / us`.
   - **2 — Undo fields:** restore only those fields from `Local State.bak` while preserving newer unrelated Chrome settings.
   - **3 — Emergency full restore:** replace the entire `Local State` file from the backup. This requires typing `RESTORE` exactly.
   - **4 — Refresh status:** show Chrome processes, field values, and resolved paths.

The default paths are printed every time:

```text
%LOCALAPPDATA%\Google\Chrome\User Data\Local State
%LOCALAPPDATA%\Google\Chrome\User Data\Local State.bak
```

If Chrome is still running, repair and restore operations stop without creating or changing files.

## Command line

The launcher forwards arguments to the PowerShell script:

```powershell
.\Gemini-Chrome-Recovery.cmd -Action Status
.\Gemini-Chrome-Recovery.cmd -Action Repair
.\Gemini-Chrome-Recovery.cmd -Action Undo
.\Gemini-Chrome-Recovery.cmd -Action EmergencyRestore -Confirmation RESTORE
.\Gemini-Chrome-Recovery.cmd -Action SelfTest
```

For testing or a non-default Chrome data directory:

```powershell
.\Gemini-Chrome-Recovery.cmd -Action Status -ChromeUserDataPath "D:\Path\To\Chrome\User Data"
```

Exit codes:

- `0`: success or no change needed
- `1`: operation safely blocked or cancelled
- `2`: validation or write failure

## Backup behavior

`Local State.bak` is treated as an immutable baseline:

- If it already exists, the tool validates it and never overwrites it.
- If it is missing, the first repair that actually needs to write creates it before changing `Local State`.
- Normal undo copies only the three target values from the backup.
- Emergency restore copies the entire backup and can overwrite newer unrelated Chrome state, so it is intentionally guarded by a confirmation phrase.

Do not add a real `Local State` file or backup to this repository. The included `.gitignore` excludes them.

## Limitations

Chrome or Google may overwrite these internal fields again. The tool is intentionally manual and does not install a scheduled task or startup service. Field names may also change in a future Chrome release; if any required field is missing, the tool stops rather than guessing where to insert it.

## Development

Run the built-in fixture tests without touching real Chrome data:

```powershell
.\Gemini-Chrome-Recovery.cmd -Action SelfTest
```

The tests cover repair, idempotency, multiple field occurrences, malformed or incomplete JSON, Chrome-process blocking, immutable backup behavior, field-only undo, and emergency-restore confirmation.

## License

MIT
