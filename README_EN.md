# Gemini in Chrome Recovery

Did Gemini disappear from Chrome again? This small Windows tool puts the three related values in Chrome's local state back to `true / us / us`.

[中文](README.md) · [English](README_EN.md) · [Download v1.0.0](https://github.com/laoshiaikeshui/gemini-in-chrome-recovery/releases/tag/v1.0.0)

![Gemini in Chrome Recovery overview](docs/assets/gemini-chrome-recovery-overview.png)

> **Before you start:** Make sure your current network can access Google services. This tool is mainly intended for people who could already use Gemini in Chrome but lost the entry after a Chrome update. It has not been verified as a way to enable the feature for the first time on an account or device, so that use is not guaranteed. Account eligibility, regional availability, server-side rollout, and organization policy are still controlled by Google.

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

Chrome or Google may change these internal fields again. If their structure changes, the tool stops instead of guessing what to edit.

Built-in fixture tests are available with:

```powershell
.\Gemini-Chrome-Recovery.cmd -Action SelfTest
```

## License

[MIT](LICENSE)
