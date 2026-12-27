<#
.SYNOPSIS
    Copies configured files (such as PowerShell profiles) into this machine's
    dedicated git worktree branch, commits if changed, and pushes to origin.

.DESCRIPTION
    Designed to run unattended via Windows Scheduled Task, or manually.
    Compatible with both Windows PowerShell 5.1 and PowerShell 7+.
#>
[CmdletBinding()]
param(
    [string]$ConfigPath,
    [string]$DeviceName,
    [switch]$DryRun
)

Set-StrictMode -Version Latest
$ErrorActionPreference = 'Stop'

if (-not $ConfigPath) {
    $ConfigPath = Join-Path $PSScriptRoot 'backup-config.json'
}

function Resolve-BackupPath {
    param([Parameter(Mandatory = $true)][string]$PathTemplate)

    $resolved = $PathTemplate
    $resolved = $resolved.Replace('{MyDocuments}', [Environment]::GetFolderPath('MyDocuments'))
    $resolved = $resolved.Replace('{UserProfile}', [Environment]::GetFolderPath('UserProfile'))
    $resolved = $resolved.Replace('{AppData}', [Environment]::GetFolderPath('ApplicationData'))
    $resolved = $resolved.Replace('{LocalAppData}', [Environment]::GetFolderPath('LocalApplicationData'))

    if ($script:RepoRoot) {
        $resolved = $resolved.Replace('{RepoRoot}', $script:RepoRoot)
    }

    return [Environment]::ExpandEnvironmentVariables($resolved)
}

function Write-BackupLog {
    param(
        [Parameter(Mandatory = $true)][string]$Message,
        [ValidateSet('INFO', 'WARN', 'ERROR')][string]$Level = 'INFO'
    )

    $line = '[{0}] [{1}] {2}' -f (Get-Date -Format 'yyyy-MM-dd HH:mm:ss'), $Level, $Message
    Write-Host $line

    if (-not $script:DryRun -and $script:LogFile) {
        try {
            $logDir = Split-Path -Parent $script:LogFile
            if ($logDir -and -not (Test-Path -LiteralPath $logDir)) {
                New-Item -ItemType Directory -Path $logDir -Force | Out-Null
            }
            Add-Content -LiteralPath $script:LogFile -Value $line -Encoding UTF8
        }
        catch {
            Write-Host "Failed to write log file '$($script:LogFile)': $($_.Exception.Message)"
        }
    }
}

function Rotate-BackupLog {
    param(
        [Parameter(Mandatory = $true)][string]$Path,
        [int]$MaxKB = 512
    )

    if (-not (Test-Path -LiteralPath $Path)) { return }
    $sizeKB = (Get-Item -LiteralPath $Path).Length / 1KB
    if ($sizeKB -ge $MaxKB) {
        $oldPath = "$Path.old"
        Move-Item -LiteralPath $Path -Destination $oldPath -Force
    }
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

function Get-FileSha256 {
    param([Parameter(Mandatory = $true)][string]$Path)

    $sha256 = [System.Security.Cryptography.SHA256]::Create()
    $stream = [System.IO.File]::OpenRead($Path)
    try {
        $hashBytes = $sha256.ComputeHash($stream)
        return [BitConverter]::ToString($hashBytes).Replace('-', '')
    }
    finally {
        $stream.Dispose()
        $sha256.Dispose()
    }
}

function Test-FilesEqual {
    param(
        [Parameter(Mandatory = $true)][string]$PathA,
        [Parameter(Mandatory = $true)][string]$PathB
    )

    if (-not (Test-Path -LiteralPath $PathA -PathType Leaf) -or -not (Test-Path -LiteralPath $PathB -PathType Leaf)) {
        return $false
    }

    return ((Get-FileSha256 -Path $PathA) -eq (Get-FileSha256 -Path $PathB))
}

function Test-DirectoryEqual {
    param(
        [Parameter(Mandatory = $true)][string]$SourceDir,
        [Parameter(Mandatory = $true)][string]$DestDir
    )

    if (-not (Test-Path -LiteralPath $DestDir -PathType Container)) {
        return $false
    }

    $srcBase = (Resolve-Path -LiteralPath $SourceDir).Path.TrimEnd('\') + '\'
    $dstBase = (Resolve-Path -LiteralPath $DestDir).Path.TrimEnd('\') + '\'

    $srcFiles = @(Get-ChildItem -LiteralPath $SourceDir -Recurse -File -Force | ForEach-Object { $_.FullName.Substring($srcBase.Length) } | Sort-Object)
    $dstFiles = @(Get-ChildItem -LiteralPath $DestDir -Recurse -File -Force | ForEach-Object { $_.FullName.Substring($dstBase.Length) } | Sort-Object)

    if ($srcFiles.Count -ne $dstFiles.Count) { return $false }

    for ($i = 0; $i -lt $srcFiles.Count; $i++) {
        if ($srcFiles[$i] -ne $dstFiles[$i]) { return $false }
        if (-not (Test-FilesEqual -PathA (Join-Path $srcBase $srcFiles[$i]) -PathB (Join-Path $dstBase $dstFiles[$i]))) {
            return $false
        }
    }

    return $true
}

# --- Main ---
$script:DryRun = [bool]$DryRun
$script:LogFile = $null
$script:RepoRoot = Split-Path -Parent $PSScriptRoot

try {
    if (-not (Test-Path -LiteralPath $ConfigPath -PathType Leaf)) {
        throw "Config file not found: $ConfigPath"
    }

    $config = Get-Content -LiteralPath $ConfigPath -Raw -Encoding UTF8 | ConvertFrom-Json
    $stateDir = Resolve-BackupPath -PathTemplate $config.stateDir
    $script:LogFile = Resolve-BackupPath -PathTemplate $config.logFile
    $remote = [string]$config.remote
    $maxLogKB = if ($config.maxLogKB) { [int]$config.maxLogKB } else { 512 }

    if (-not $DryRun) {
        Rotate-BackupLog -Path $script:LogFile -MaxKB $maxLogKB
    }

    $deviceFile = Join-Path $stateDir 'device.json'
    $deviceInfo = $null
    if (Test-Path -LiteralPath $deviceFile -PathType Leaf) {
        $deviceInfo = Get-Content -LiteralPath $deviceFile -Raw -Encoding UTF8 | ConvertFrom-Json
    }

    if ($deviceInfo -and $deviceInfo.repoRoot) {
        $script:RepoRoot = [string]$deviceInfo.repoRoot
    }

    if (-not $DeviceName) {
        if ($deviceInfo -and $deviceInfo.deviceName) {
            $DeviceName = [string]$deviceInfo.deviceName
        }
        elseif ($DryRun) {
            $DeviceName = $env:COMPUTERNAME.ToLower()
        }
        else {
            throw "Device is not registered yet. Run Register-BackupTask.ps1 first (or pass -DeviceName)."
        }
    }

    $branch = if ($deviceInfo -and $deviceInfo.branch -and ($deviceInfo.deviceName -eq $DeviceName)) {
        [string]$deviceInfo.branch
    }
    else {
        "$($config.branchPrefix)$DeviceName"
    }

    $worktreeDir = if ($deviceInfo -and $deviceInfo.worktreeDir) {
        [string]$deviceInfo.worktreeDir
    }
    else {
        Resolve-BackupPath -PathTemplate $config.worktreeDir
    }

    Write-BackupLog "Starting backup sync for device '$DeviceName' (branch: $branch, dryRun: $DryRun)"

    if (-not $DryRun) {
        if (-not (Test-Path -LiteralPath $worktreeDir -PathType Container)) {
            throw "Backup worktree not found at '$worktreeDir'. Run Register-BackupTask.ps1 first."
        }

        $branchCheck = Invoke-Git -WorkingDirectory $worktreeDir -Arguments @('branch', '--show-current')
        if ($branchCheck.ExitCode -ne 0) {
            throw "Failed to inspect git worktree '$worktreeDir': $($branchCheck.Output)"
        }
        if ($branchCheck.Output -ne $branch) {
            throw "Worktree '$worktreeDir' is on branch '$($branchCheck.Output)', expected '$branch'."
        }
    }

    $missingRequired = 0
    $plannedChanges = 0

    foreach ($item in $config.items) {
        $itemName = [string]$item.name
        $srcPath = Resolve-BackupPath -PathTemplate ([string]$item.source)
        $destRel = ([string]$item.destination).TrimStart('\', '/')
        $destPath = Join-Path $worktreeDir $destRel
        $isOptional = [bool]($item.PSObject.Properties['optional'] -and $item.optional)

        if (-not (Test-Path -LiteralPath $srcPath)) {
            if ($isOptional) {
                Write-BackupLog "Skipped missing optional item '$itemName': $srcPath"
                continue
            }
            Write-BackupLog "Missing required item '$itemName': $srcPath" -Level 'ERROR'
            $missingRequired++
            continue
        }

        $isDir = Test-Path -LiteralPath $srcPath -PathType Container

        if ($DryRun) {
            $isSame = if ($isDir) {
                Test-DirectoryEqual -SourceDir $srcPath -DestDir $destPath
            }
            else {
                Test-FilesEqual -PathA $srcPath -PathB $destPath
            }

            if ($isSame) {
                Write-BackupLog "[DryRun] Unchanged '$itemName': $srcPath -> $destPath"
            }
            else {
                $plannedChanges++
                $action = if (Test-Path -LiteralPath $destPath) { 'Would update' } else { 'Would copy' }
                Write-BackupLog "[DryRun] $action '$itemName': $srcPath -> $destPath"
            }
            continue
        }

        if ($isDir) {
            if (Test-Path -LiteralPath $destPath) {
                $srcFull = (Resolve-Path -LiteralPath $srcPath).Path.TrimEnd('\')
                $dstFull = (Resolve-Path -LiteralPath $destPath).Path.TrimEnd('\')
                if ([string]::Equals($srcFull, $dstFull, [System.StringComparison]::OrdinalIgnoreCase)) {
                    throw "Refusing to mirror directory '$itemName' onto itself: $srcFull"
                }
                Remove-Item -LiteralPath $destPath -Recurse -Force
            }
            $destParent = Split-Path -Parent $destPath
            if ($destParent -and -not (Test-Path -LiteralPath $destParent)) {
                New-Item -ItemType Directory -Path $destParent -Force | Out-Null
            }
            Copy-Item -LiteralPath $srcPath -Destination $destPath -Recurse -Force
            Write-BackupLog "Synced directory '$itemName': $srcPath -> $destRel"
        }
        else {
            $destParent = Split-Path -Parent $destPath
            if ($destParent -and -not (Test-Path -LiteralPath $destParent)) {
                New-Item -ItemType Directory -Path $destParent -Force | Out-Null
            }
            Copy-Item -LiteralPath $srcPath -Destination $destPath -Force
            Write-BackupLog "Synced file '$itemName': $srcPath -> $destRel"
        }
    }

    if ($DryRun) {
        Write-BackupLog "[DryRun] Complete. Items with pending changes: $plannedChanges; missing required: $missingRequired"
        if ($missingRequired -gt 0) { exit 1 }
        exit 0
    }

    $statusResult = Invoke-Git -WorkingDirectory $worktreeDir -Arguments @('status', '--porcelain')
    if ($statusResult.ExitCode -ne 0) {
        throw "git status failed: $($statusResult.Output)"
    }

    $hasChanges = -not [string]::IsNullOrWhiteSpace($statusResult.Output)
    if ($hasChanges) {
        $addResult = Invoke-Git -WorkingDirectory $worktreeDir -Arguments @('add', '-A')
        if ($addResult.ExitCode -ne 0) {
            throw "git add failed: $($addResult.Output)"
        }

        $commitMsg = "backup({0}): {1}" -f $DeviceName, (Get-Date -Format 'yyyy-MM-dd HH:mm')
        $commitResult = Invoke-Git -WorkingDirectory $worktreeDir -Arguments @('commit', '-m', $commitMsg)
        if ($commitResult.ExitCode -ne 0) {
            throw "git commit failed: $($commitResult.Output)"
        }
        Write-BackupLog "Committed changes: $commitMsg"
    }

    # Check if local branch has any commits (handles first-time empty orphan branch safely)
    $headCheck = Invoke-Git -WorkingDirectory $worktreeDir -Arguments @('rev-parse', '--verify', 'HEAD')
    if ($headCheck.ExitCode -ne 0) {
        Write-BackupLog 'No commits exist on backup branch yet (nothing to push).'
        if ($missingRequired -gt 0) { exit 1 }
        exit 0
    }

    # Detect whether upstream is missing or local branch is ahead (retries offline commits)
    $needsPush = $hasChanges
    if (-not $needsPush) {
        $upstreamCheck = Invoke-Git -WorkingDirectory $worktreeDir -Arguments @('rev-parse', '--abbrev-ref', '--symbolic-full-name', '@{u}')
        if ($upstreamCheck.ExitCode -ne 0) {
            $needsPush = $true
        }
        else {
            $aheadCheck = Invoke-Git -WorkingDirectory $worktreeDir -Arguments @('rev-list', '--count', '@{u}..HEAD')
            if ($aheadCheck.ExitCode -eq 0 -and ([int]$aheadCheck.Output) -gt 0) {
                $needsPush = $true
                Write-BackupLog "Detected $($aheadCheck.Output) unpushed commit(s); retrying push."
            }
        }
    }

    if ($needsPush) {
        $pushResult = Invoke-Git -WorkingDirectory $worktreeDir -Arguments @('push', '-u', $remote, $branch)
        if ($pushResult.ExitCode -ne 0) {
            throw "git push failed: $($pushResult.Output)"
        }
        Write-BackupLog "Pushed '$branch' to '$remote'."
    }
    else {
        Write-BackupLog 'No changes detected.'
    }

    if ($missingRequired -gt 0) {
        exit 1
    }
    exit 0
}
catch {
    Write-BackupLog $_.Exception.Message -Level 'ERROR'
    exit 1
}
