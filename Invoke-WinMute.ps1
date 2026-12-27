#Requires -RunAsAdministrator
<#
.SYNOPSIS
    Disables Windows AI features, telemetry, unneeded services/tasks and bloatware apps.
    Works on Windows 10 or 11 - the version is auto-detected.
.PARAMETER Categories
    Only offer tweaks from these categories: AI, Telemetry, Services, ScheduledTasks, Bloatware, Privacy
.PARAMETER Ids
    Apply these specific tweak IDs directly, no picker (e.g. AI01,TEL02).
.PARAMETER All
    Apply every tweak (optionally filtered by -Categories) with no picker.
.PARAMETER Report
    Show applied/not-applied status for every tweak and exit.
.PARAMETER Undo
    Revert every tweak recorded in the log.
.PARAMETER SkipRestorePoint
    Do not create a System Restore point before applying changes.
.PARAMETER WhatIf
    Only list what would be applied (or reverted, with -Undo) and exit. Changes nothing.
.PARAMETER SafeOnly
    Only offer/apply tweaks tagged Risk = Safe.
.NOTES
    Windows 10 vs 11 is auto-detected; tweaks that only apply to one of them
    are filtered out automatically, no version to pick.
.EXAMPLE
    .\Invoke-WinMute.ps1
    Opens an interactive checklist (Out-GridView) to pick tweaks.
.EXAMPLE
    .\Invoke-WinMute.ps1 -Categories AI,Telemetry -All
    Applies every AI and Telemetry tweak with no prompts.
.EXAMPLE
    .\Invoke-WinMute.ps1 -Undo
    Reverts everything previously applied by this tool.
.EXAMPLE
    .\Invoke-WinMute.ps1 -Ids AI01,TEL02 -WhatIf
    Lists what would be applied, without changing anything.
#>
[CmdletBinding()]
param(
    [ValidateSet('AI', 'Telemetry', 'Services', 'ScheduledTasks', 'Bloatware', 'Privacy')]
    [string[]]$Categories,
    [string[]]$Ids,
    [switch]$All,
    [switch]$Report,
    [switch]$Undo,
    [switch]$SkipRestorePoint,
    [switch]$SafeOnly,
    [switch]$WhatIf
)

$ErrorActionPreference = 'Stop'
$root = $PSScriptRoot
$logPath = Join-Path $root 'logs\applied.json'

Get-ChildItem (Join-Path $root 'modules') -Filter '*.ps1' | ForEach-Object { . $_.FullName }

function Get-AllTweaks {
    Get-AITweaks
    Get-TelemetryTweaks
    Get-ServiceTweaks
    Get-ScheduledTaskTweaks
    Get-BloatwareTweaks
    Get-PrivacyTweaks
}

$currentOS = Get-WindowsMajor
Write-Host "Detected: $currentOS (build $(Get-WindowsBuildNumber))" -ForegroundColor DarkCyan

$tweaks = Get-CompatibleTweaks -Tweaks (Get-AllTweaks) -CurrentOS $currentOS
$compatible = $tweaks
if ($Categories) { $tweaks = $tweaks | Where-Object { $_.Category -in $Categories } }
if ($SafeOnly) { $tweaks = $tweaks | Where-Object { $_.Risk -eq 'Safe' } }

if ($Report) {
    $tweaks | ForEach-Object {
        $applied = try { & $_.Test } catch { $false }
        [PSCustomObject]@{ Id = $_.Id; Category = $_.Category; OS = $_.OS; Risk = $_.Risk; Applied = [bool]$applied; Name = $_.Name }
    } | Format-Table -AutoSize
    return
}

if ($Undo) {
    $log = @(Get-AppliedLog $logPath)
    if ($log.Count -eq 0) { Write-Host 'Nothing to undo, log is empty.' -ForegroundColor Yellow; return }
    if ($WhatIf) {
        Get-UndoPreview $log $tweaks | ForEach-Object { Write-Host $_ }
        return
    }
    $left = @(Undo-AppliedTweak $log $tweaks { param($t) Write-Host "Reverting $($t.Id) - $($t.Name)" -ForegroundColor Cyan } { param($t, $err) Write-Warning "Revert failed for $($t.Id): $err" })
    Save-AppliedLog $logPath $left
    if ($left.Count -gt 0) { Write-Host "$($left.Count) tweak(s) not reverted, still in the log: $($left.Id -join ', ')" -ForegroundColor Yellow }
    else { Write-Host 'Undo complete.' -ForegroundColor Green }
    return
}

$selected = $null
if ($Ids) {
    $resolved = Resolve-TweakId $Ids $compatible
    if ($resolved.Unknown) { Write-Warning "Unknown or incompatible ID(s), ignored: $($resolved.Unknown -join ', ')" }
    $selected = $tweaks | Where-Object { $_.Id -in $resolved.Ids }
}
elseif ($All) {
    $selected = $tweaks
}
else {
    $selected = $tweaks |
        Select-Object Id, Category, Risk, Name, Description |
        Out-GridView -Title "Select tweaks to apply for $currentOS (Ctrl+click for multiple), then click OK" -PassThru
    if (-not $selected) { Write-Host 'Nothing selected, exiting.' -ForegroundColor Yellow; return }
    $ids = $selected.Id
    $selected = $tweaks | Where-Object { $_.Id -in $ids }
}

if (-not $selected -or $selected.Count -eq 0) { Write-Host 'Nothing to apply.' -ForegroundColor Yellow; return }

if ($WhatIf) {
    Get-ApplyPreview @($selected) | ForEach-Object { Write-Host $_ }
    return
}

if (-not $SkipRestorePoint) {
    Write-Host 'Creating a System Restore point...' -ForegroundColor Cyan
    try {
        Enable-ComputerRestore -Drive "$env:SystemDrive\" -ErrorAction SilentlyContinue
        Checkpoint-Computer -Description 'win-mute before changes' -RestorePointType 'MODIFY_SETTINGS' -ErrorAction Stop
    }
    catch { Write-Warning "Could not create a restore point: $_" }
}

$log = @(Get-AppliedLog $logPath)
$logIds = @($log | ForEach-Object { $_.Id })

$applied = 0
$failed = @()

foreach ($tweak in $selected) {
    Write-Host "Applying $($tweak.Id) - $($tweak.Name)" -ForegroundColor Cyan
    try {
        Invoke-TweakStep $tweak.Apply
        $applied++
    }
    catch {
        Write-Warning "Failed to apply $($tweak.Id): $_"
        $failed += $tweak.Id
    }
    if ($tweak.Id -notin $logIds) {
        $log += [PSCustomObject]@{ Id = $tweak.Id; Name = $tweak.Name; AppliedAt = (Get-Date).ToString('s') }
    }
}

Save-AppliedLog $logPath $log
$summary = "$applied tweak(s) applied, $($failed.Count) failed"
if ($failed.Count -gt 0) { $summary += " ($($failed -join ', '))" }
Write-Host "Done. $summary. Run with -Report to check status, or -Undo to revert." -ForegroundColor Green
