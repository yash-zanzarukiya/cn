<#
.SYNOPSIS
    Sets up or removes automated daily backup of configured files (PowerShell
    profiles, etc.) for this machine using a dedicated orphan git worktree
    branch and a Windows Scheduled Task.

.EXAMPLE
    .\Register-BackupTask.ps1 -DeviceName "home-pc" -Time "21:00" -RunNow

.EXAMPLE
    .\Register-BackupTask.ps1 -Uninstall -RemoveWorktree
#>
[CmdletBinding()]
param(
    [string]$DeviceName,
    [string]$Time,
    [string]$ConfigPath,
    [switch]$RunNow,
    [switch]$Uninstall,
    [switch]$RemoveWorktree
)

Set-StrictMode -Version Latest
$ErrorActionPreference = 'Stop'

if (-not $ConfigPath) {
    $ConfigPath = Join-Path $PSScriptRoot 'backup-config.json'
}

function Resolve-BackupPath {
    param([Parameter(Mandatory = $true)][string]$PathTemplate)

    $resolved = $PathTemplate `
        -replace '\{MyDocuments\}', [Environment]::GetFolderPath('MyDocuments') `
        -replace '\{UserProfile\}', [Environment]::GetFolderPath('UserProfile') `
        -replace '\{AppData\}', [Environment]::GetFolderPath('ApplicationData') `
        -replace '\{LocalAppData\}', [Environment]::GetFolderPath('LocalApplicationData')

    return [Environment]::ExpandEnvironmentVariables($resolved)
}

function Invoke-Git {
    param(
        [Parameter(Mandatory = $true)][string[]]$Arguments,
        [string]$WorkingDirectory
    )

    $gitArgs = @()
    if ($WorkingDirectory) {
        $gitArgs += @('-C', $WorkingDirectory)
    }
    $gitArgs += $Arguments

    $previousEAP = $ErrorActionPreference
    $ErrorActionPreference = 'Continue'
    try {
        $output = & git @gitArgs 2>&1
        $exitCode = $LASTEXITCODE
    }
    finally {
        $ErrorActionPreference = $previousEAP
    }

    return [PSCustomObject]@{
        ExitCode = $exitCode
        Output   = (($output | ForEach-Object { "$_" }) -join "`n").Trim()
    }
}

if (-not (Test-Path -LiteralPath $ConfigPath -PathType Leaf)) {
    throw "Config file not found: $ConfigPath"
}

$config = Get-Content -LiteralPath $ConfigPath -Raw -Encoding UTF8 | ConvertFrom-Json
$stateDir = Resolve-BackupPath -PathTemplate $config.stateDir
$worktreeDir = Resolve-BackupPath -PathTemplate $config.worktreeDir
$logFile = Resolve-BackupPath -PathTemplate $config.logFile
$deviceFile = Join-Path $stateDir 'device.json'
$remote = [string]$config.remote
$taskPrefix = [string]$config.taskNamePrefix
$syncScript = Join-Path $PSScriptRoot 'Sync-Backup.ps1'

if (-not (Get-Command git -ErrorAction SilentlyContinue)) {
    throw 'git is not installed or not on PATH.'
}

$repoRootResult = Invoke-Git -WorkingDirectory $PSScriptRoot -Arguments @('rev-parse', '--show-toplevel')
if ($repoRootResult.ExitCode -ne 0) {
    throw "Could not determine git repository root from '$PSScriptRoot': $($repoRootResult.Output)"
}
$repoRoot = $repoRootResult.Output -replace '/', '\'

# --- Uninstall ---
if ($Uninstall) {
    $existingTasks = @(Get-ScheduledTask -TaskName "${taskPrefix}*" -ErrorAction SilentlyContinue)
    if ($DeviceName) {
        $existingTasks = @($existingTasks | Where-Object { $_.TaskName -eq "${taskPrefix}${DeviceName}" })
    }

    if ($existingTasks.Count -eq 0) {
        Write-Host "No scheduled tasks found matching '${taskPrefix}*'."
    }
    else {
        foreach ($task in $existingTasks) {
            Unregister-ScheduledTask -TaskName $task.TaskName -Confirm:$false
            Write-Host "Removed scheduled task: $($task.TaskName)"
        }
    }

    if ($RemoveWorktree) {
        if (Test-Path -LiteralPath $worktreeDir) {
            $rmResult = Invoke-Git -WorkingDirectory $repoRoot -Arguments @('worktree', 'remove', '--force', $worktreeDir)
            if ($rmResult.ExitCode -ne 0) {
                Write-Warning "git worktree remove failed ($($rmResult.Output)); removing directory manually and pruning."
                Remove-Item -LiteralPath $worktreeDir -Recurse -Force
                Invoke-Git -WorkingDirectory $repoRoot -Arguments @('worktree', 'prune') | Out-Null
            }
            Write-Host "Removed worktree: $worktreeDir"
        }
        if (Test-Path -LiteralPath $deviceFile) {
            Remove-Item -LiteralPath $deviceFile -Force
            Write-Host "Removed device metadata: $deviceFile"
        }
    }

    exit 0
}

# --- Install / Update ---
$existingDevice = $null
if (Test-Path -LiteralPath $deviceFile -PathType Leaf) {
    $existingDevice = Get-Content -LiteralPath $deviceFile -Raw -Encoding UTF8 | ConvertFrom-Json
}

if (-not $DeviceName) {
    $defaultHint = if ($existingDevice -and $existingDevice.deviceName) {
        [string]$existingDevice.deviceName
    }
    else {
        $env:COMPUTERNAME.ToLower()
    }
    $entered = Read-Host "Enter custom device name for this machine (default: $defaultHint)"
    $DeviceName = if ([string]::IsNullOrWhiteSpace($entered)) { $defaultHint } else { $entered.Trim() }
}

$DeviceName = $DeviceName.Trim().ToLower()
if ($DeviceName -notmatch '^[a-z0-9][a-z0-9._-]*$') {
    throw "Invalid device name '$DeviceName'. Use lowercase letters, numbers, '.', '_', or '-'."
}

if (-not $Time) {
    $Time = if ($config.defaultScheduleTime) { [string]$config.defaultScheduleTime } else { '00:01' }
}

try {
    $timeSpan = [TimeSpan]::ParseExact($Time, 'hh\:mm', [System.Globalization.CultureInfo]::InvariantCulture)
}
catch {
    throw "Invalid time '$Time'. Use 24-hour HH:mm format (e.g. 21:00)."
}
$triggerAt = [DateTime]::Today.Add($timeSpan)

$branch = "$($config.branchPrefix)$DeviceName"
$taskName = "${taskPrefix}${DeviceName}"

# Verify git user identity is configured so scheduled commits succeed
$userName = (Invoke-Git -WorkingDirectory $repoRoot -Arguments @('config', 'user.name')).Output
$userEmail = (Invoke-Git -WorkingDirectory $repoRoot -Arguments @('config', 'user.email')).Output
if (-not $userName -or -not $userEmail) {
    throw "Git user.name and user.email must be configured before registering automated commits."
}

# Verify remote exists
$remoteCheck = Invoke-Git -WorkingDirectory $repoRoot -Arguments @('remote', 'get-url', $remote)
if ($remoteCheck.ExitCode -ne 0) {
    throw "Git remote '$remote' is not configured in '$repoRoot'."
}

if (-not (Test-Path -LiteralPath $stateDir)) {
    New-Item -ItemType Directory -Path $stateDir -Force | Out-Null
}

# Prepare dedicated worktree on orphan branch (or existing branch for this device)
$recreateWorktree = $false
if (Test-Path -LiteralPath $worktreeDir) {
    $currentBranchRes = Invoke-Git -WorkingDirectory $worktreeDir -Arguments @('branch', '--show-current')
    if ($currentBranchRes.ExitCode -eq 0 -and $currentBranchRes.Output -eq $branch) {
        Write-Host "Using existing worktree '$worktreeDir' on branch '$branch'."
    }
    elseif ($currentBranchRes.ExitCode -eq 0) {
        Write-Host "Existing worktree is on '$($currentBranchRes.Output)'; switching worktree to '$branch'."
        $recreateWorktree = $true
    }
    else {
        Write-Warning "Existing path '$worktreeDir' is not a valid git worktree; recreating."
        $recreateWorktree = $true
    }
}

if ($recreateWorktree) {
    $rmRes = Invoke-Git -WorkingDirectory $repoRoot -Arguments @('worktree', 'remove', '--force', $worktreeDir)
    if ($rmRes.ExitCode -ne 0) {
        Remove-Item -LiteralPath $worktreeDir -Recurse -Force
        Invoke-Git -WorkingDirectory $repoRoot -Arguments @('worktree', 'prune') | Out-Null
    }
}

if (-not (Test-Path -LiteralPath $worktreeDir)) {
    # Best-effort fetch in case this device branch already exists on remote
    Invoke-Git -WorkingDirectory $repoRoot -Arguments @('fetch', $remote, $branch) | Out-Null

    $localRef = Invoke-Git -WorkingDirectory $repoRoot -Arguments @('show-ref', '--verify', '--quiet', "refs/heads/$branch")
    $remoteRef = Invoke-Git -WorkingDirectory $repoRoot -Arguments @('show-ref', '--verify', '--quiet', "refs/remotes/$remote/$branch")

    if ($localRef.ExitCode -eq 0) {
        Write-Host "Attaching worktree to existing local branch '$branch'..."
        $wtRes = Invoke-Git -WorkingDirectory $repoRoot -Arguments @('worktree', 'add', $worktreeDir, $branch)
    }
    elseif ($remoteRef.ExitCode -eq 0) {
        Write-Host "Attaching worktree to existing remote branch '$remote/$branch'..."
        $wtRes = Invoke-Git -WorkingDirectory $repoRoot -Arguments @('worktree', 'add', '-b', $branch, $worktreeDir, "$remote/$branch")
    }
    else {
        Write-Host "Creating new orphan backup branch '$branch'..."
        $wtRes = Invoke-Git -WorkingDirectory $repoRoot -Arguments @('worktree', 'add', '--orphan', '-b', $branch, $worktreeDir)
    }

    if ($wtRes.ExitCode -ne 0) {
        throw "Failed to create git worktree at '$worktreeDir': $($wtRes.Output)"
    }
}

# Persist local device registration state
$metadata = [ordered]@{
    deviceName   = $DeviceName
    branch       = $branch
    repoRoot     = $repoRoot
    worktreeDir  = $worktreeDir
    scheduleTime = $Time
    registeredAt = (Get-Date -Format 'o')
}
$metadata | ConvertTo-Json -Depth 4 | Set-Content -LiteralPath $deviceFile -Encoding UTF8

# If device was renamed, clean up old tasks with this prefix so we don't double-run
$oldTasks = @(Get-ScheduledTask -TaskName "${taskPrefix}*" -ErrorAction SilentlyContinue | Where-Object { $_.TaskName -ne $taskName })
foreach ($oldTask in $oldTasks) {
    Unregister-ScheduledTask -TaskName $oldTask.TaskName -Confirm:$false
    Write-Host "Removed previous scheduled task: $($oldTask.TaskName)"
}

# Build hidden scheduled task action (use Windows PowerShell 5.1 for universal reliability)
$psExe = Join-Path $env:SystemRoot 'System32\WindowsPowerShell\v1.0\powershell.exe'
$conhostExe = Join-Path $env:SystemRoot 'System32\conhost.exe'
$psArgs = "-NoProfile -NonInteractive -ExecutionPolicy Bypass -File `"$syncScript`""

if (([Environment]::OSVersion.Version.Build -ge 22000) -and (Test-Path -LiteralPath $conhostExe)) {
    $action = New-ScheduledTaskAction -Execute $conhostExe -Argument "--headless `"$psExe`" $psArgs"
}
else {
    $action = New-ScheduledTaskAction -Execute $psExe -Argument "-WindowStyle Hidden $psArgs"
}

$trigger = New-ScheduledTaskTrigger -Daily -At $triggerAt
$settings = New-ScheduledTaskSettingsSet `
    -StartWhenAvailable `
    -AllowStartIfOnBatteries `
    -DontStopIfGoingOnBatteries `
    -ExecutionTimeLimit (New-TimeSpan -Minutes 10) `
    -MultipleInstances IgnoreNew

$userId = if ($env:USERDOMAIN) { "$env:USERDOMAIN\$env:USERNAME" } else { $env:USERNAME }
$principal = New-ScheduledTaskPrincipal -UserId $userId -LogonType Interactive -RunLevel Limited

Register-ScheduledTask `
    -TaskName $taskName `
    -Action $action `
    -Trigger $trigger `
    -Settings $settings `
    -Principal $principal `
    -Description "Daily backup of configured container files to git branch '$branch'." `
    -Force | Out-Null

Write-Host ''
Write-Host 'Backup automation registered:' -ForegroundColor Green
Write-Host "  Device Name : $DeviceName"
Write-Host "  Git Branch  : $branch (orphan worktree)"
Write-Host "  Worktree    : $worktreeDir"
Write-Host "  Schedule    : Daily at $Time (catches up if missed, runs on battery)"
Write-Host "  Task Name   : $taskName"
Write-Host "  Log File    : $logFile"
Write-Host ''
Write-Host "Test anytime : .\Automation\Sync-Backup.ps1 -DryRun"
Write-Host "Run manually : Start-ScheduledTask -TaskName '$taskName'"
Write-Host "Uninstall    : .\Automation\Register-BackupTask.ps1 -Uninstall -RemoveWorktree"

if ($RunNow) {
    Write-Host ''
    Write-Host 'Running initial backup sync now...'
    & $syncScript
}
