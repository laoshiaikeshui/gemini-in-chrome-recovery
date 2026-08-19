# Gemini in Chrome Recovery

Did Gemini disappear from Chrome again? This small Windows tool puts the three related values in Chrome's local state back to `true / us / us`.

[中文](README.md) · [English](README_EN.md)

![Gemini in Chrome Recovery overview](docs/assets/gemini-chrome-recovery-overview.png)

It only changes:

- `is_glic_eligible`
- `variations_country`
- `variations_permanent_consistency_country`

## Use it

1. Save your work and fully quit Chrome.
2. Double-click `Gemini-Chrome-Recovery.cmd`.
3. Choose **1** to repair the values.

Run it again whenever Chrome overwrites them.

## Undo

- Choose **2** to restore only those three values from the backup.
- Choose **3** for a full emergency restore from `Local State.bak`. You must type `RESTORE` to confirm.

## Safety

- Refuses to write while Chrome is running.
- Checks the JSON and all three fields before and after editing.
- Creates `Local State.bak` once and never overwrites it.
- Uses a temporary file, atomic replacement, and automatic rollback.
- Needs no admin rights, network access, or third-party packages.

This does not bypass Google account eligibility, server-side rollout, regional availability, or organization policy. Chrome or Google may change these internal fields again in a future update.

Built-in fixture tests are available with:

```powershell
.\Gemini-Chrome-Recovery.cmd -Action SelfTest
```

## License

[MIT](LICENSE)
