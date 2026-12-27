# Automated Backup Setup

Backs up configured live system configs (PowerShell profiles, Herdr config/mods) and container assets (`AGENTS.md`, `Automation/`, `Fonts/`, `General/`, `NightTab/`, `Notes/`, `Raycast/`) once a day to a per-machine orphan git branch (`backup/<device-name>`).

## How it works
- Each machine uses a dedicated git worktree in `%LOCALAPPDATA%\cn-backup\worktree` so the scheduled task never touches `main` or uncommitted files in this repo.
- Each machine pushes only to its own orphan branch `backup/<device-name>` (a full copy of that device's configs and container assets, zero merge conflicts).
- If nothing changed since the last run, no commit or push happens.
- If a run commits offline, the next run automatically retries pushing unpushed commits.
- Logs are written to `%LOCALAPPDATA%\cn-backup\sync.log`.

## Set up on a new machine
```powershell
git clone https://github.com/yash-zanzarukiya/cn.git
cd cn
.\Automation\Register-BackupTask.ps1 -DeviceName "my-laptop" -RunNow
```

- `-DeviceName`: custom name for this machine (lowercase letters, numbers, `.`, `_`, `-`).
- `-Time`: daily run time in 24-hour `HH:mm` format (default: `00:01` with `StartWhenAvailable` enabled, so it runs once a day whenever the PC is first on/awake).
- `-RunNow`: run the first sync immediately after registering.

## Common commands
```powershell
# Preview what would change without modifying git
.\Automation\Sync-Backup.ps1 -DryRun

# Trigger the scheduled task right now
Start-ScheduledTask -TaskName "ContainerBackup-<device-name>"

# View log
Get-Content "$env:LOCALAPPDATA\cn-backup\sync.log" -Tail 30

# Remove the scheduled task (and optionally the local worktree)
.\Automation\Register-BackupTask.ps1 -Uninstall -RemoveWorktree
```

## Add more files or folders later
Edit `Automation/backup-config.json` and add an entry to `items`. Supported path tokens:
- `{RepoRoot}` (the local clone root containing `Automation/`)
- `{MyDocuments}` (handles OneDrive-redirected Documents automatically)
- `{UserProfile}`
- `{AppData}`
- `{LocalAppData}`
- Standard `%ENV_VAR%` variables

Example:
```json
{
  "name": "Windows Terminal Settings",
  "source": "{LocalAppData}\\Packages\\Microsoft.WindowsTerminal_8wekyb3d8bbwe\\LocalState\\settings.json",
  "destination": "WindowsTerminal\\settings.json",
  "optional": true
}
```
