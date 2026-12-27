# AGENTS.md

Personal Windows container/dotfiles repo (`origin`: `https://github.com/yash-zanzarukiya/cn.git`).

## Branch & Worktree Model

- **`main`** holds the shared container baseline (`Fonts/`, `General/`, `Notes/`, `NightTab/`, `Raycast/`, `Automation/`, `AGENTS.md`) and initial config snapshots.
- **`backup/<device>`** holds a full per-machine backup on an **orphan branch** (live `Powershell/` and `Herdr/` configs plus container assets synced from `{RepoRoot}`). This machine is `zanzarukiya` (`backup/zanzarukiya`).
- Automated sync runs exclusively inside the dedicated git worktree `%LOCALAPPDATA%\cn-backup\worktree`. Keep `D:\yashpz\Container` on `main` and push device-specific live updates to `backup/<device>`.

## Context Pointers

- **Setup, scheduling, uninstall, or adding backup targets:** read [Automation/README.md](Automation/README.md).
- **Backup manifest & path tokens:** edit [Automation/backup-config.json](Automation/backup-config.json) (single source of truth; tokens `{RepoRoot}`, `{MyDocuments}`, `{UserProfile}`, `{AppData}`, `{LocalAppData}` + `%ENV_VAR%`).
- **Sync runner / task installer:** read [Automation/Sync-Backup.ps1](Automation/Sync-Backup.ps1) and [Automation/Register-BackupTask.ps1](Automation/Register-BackupTask.ps1).

## Repo Gotchas

- **OneDrive-redirected Documents:** PowerShell profiles live under `[Environment]::GetFolderPath('MyDocuments')` (not hardcoded `%USERPROFILE%\Documents`). Always use `{MyDocuments}` in `backup-config.json`.
- **PowerShell 5.1 & `PSModulePath` shadowing:** The scheduled task executes `powershell.exe` (5.1) via `conhost.exe --headless` for universal reliability and zero window flash. When `powershell.exe` runs from a `pwsh` 7 shell, inherited `PSModulePath` loads PS 7 modules first and breaks functions like `Get-FileHash`. Keep automation scripts compatible with both PS 5.1 and 7: compute `$PSScriptRoot` defaults inside the script body (never inside `param()`), run git via `Invoke-Git` checking `$LASTEXITCODE`, and use .NET APIs (like `SHA256::Create()`) over shadowed module cmdlets.
- **Daily "anytime" schedule:** Default trigger is `00:01` with `StartWhenAvailable`, battery execution allowed, and no window. Windows catches up once per calendar day whenever the machine first wakes.
- **Herdr mods scope:** `%USERPROFILE%\.config\herdr-app\mods\` mixes built-in app mods with custom mods. List custom mod files explicitly in `backup-config.json` rather than mirroring the whole directory.
- **Raycast backups:** `Raycast/Backup/*.rayconfig` files are password-encrypted (`RAYCFG3` header) manual timestamped exports — safe to commit. The `Raycast/` folder is mirrored via `{RepoRoot}` in `backup-config.json`.
- **Unattended commits:** No secret-scanning guard is enabled (owner preference). Keep secrets out of tracked files.
- **Git empty dirs:** Empty folders (such as `Bookmarks/`, `Raycast/ScriptCommands/`) are not tracked by Git.

## Verification

Run the checks matching what you changed; leave both `main` and `%LOCALAPPDATA%\cn-backup\worktree` clean when done.

- **`Automation/*.ps1`:** Parse with `[System.Management.Automation.Language.Parser]::ParseFile` (0 errors), then run:
  `powershell.exe -NoProfile -ExecutionPolicy Bypass -File .\Automation\Sync-Backup.ps1 -DryRun`
- **`Automation/backup-config.json` or JSON configs:** Parse with `ConvertFrom-Json` and confirm configured source paths exist.
- **`Herdr/mods/*/main.js`:** Run `node --check <file>`.
- **Scheduled task / sync behavior:** Trigger `Start-ScheduledTask -TaskName "ContainerBackup-<device>"`, confirm `LastTaskResult` is `0`, inspect `%LOCALAPPDATA%\cn-backup\sync.log`, and verify a follow-up `-DryRun` reports `0` pending changes.
