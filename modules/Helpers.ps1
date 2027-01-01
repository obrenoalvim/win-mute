function Set-Reg {
    param([Parameter(Mandatory)][string]$Path, [Parameter(Mandatory)][string]$Name, [Parameter(Mandatory)]$Value, [string]$Type = 'DWord')
    if (-not (Test-Path $Path)) { New-Item -Path $Path -Force | Out-Null }
    New-ItemProperty -Path $Path -Name $Name -Value $Value -PropertyType $Type -Force | Out-Null
}

function Remove-Reg {
    param([Parameter(Mandatory)][string]$Path, [Parameter(Mandatory)][string]$Name)
    if (Test-Path $Path) { Remove-ItemProperty -Path $Path -Name $Name -ErrorAction SilentlyContinue }
}

function Test-RegValue {
    param([Parameter(Mandatory)][string]$Path, [Parameter(Mandatory)][string]$Name, $ExpectedValue)
    if (-not (Test-Path $Path)) { return $false }
    $item = Get-ItemProperty -Path $Path -Name $Name -ErrorAction SilentlyContinue
    if (-not $item) { return $false }
    return ($item.$Name -eq $ExpectedValue)
}

$script:stepFailures = @()

function Invoke-TweakStep {
    param([Parameter(Mandatory)][scriptblock]$Block)
    $ErrorActionPreference = 'Stop'
    $script:stepFailures = @()
    & $Block
    if ($script:stepFailures.Count -gt 0) { throw ($script:stepFailures -join '; ') }
}

function Disable-Svc {
    param([Parameter(Mandatory)][string]$Name)
    $svc = Get-Service -Name $Name -ErrorAction SilentlyContinue
    if ($svc) {
        try { Stop-Service -Name $Name -Force -ErrorAction Stop } catch { }
        try { Set-Service -Name $Name -StartupType Disabled -ErrorAction Stop }
        catch { $script:stepFailures += "Could not disable service ${Name}: $_" }
    }
}

function Enable-Svc {
    param([Parameter(Mandatory)][string]$Name, [string]$StartupType = 'Manual')
    $svc = Get-Service -Name $Name -ErrorAction SilentlyContinue
    if ($svc) {
        try { Set-Service -Name $Name -StartupType $StartupType -ErrorAction Stop }
        catch { $script:stepFailures += "Could not set service $Name to ${StartupType}: $_" }
        if ($StartupType -eq 'Automatic') {
            try { Start-Service -Name $Name -ErrorAction Stop } catch { }
        }
    }
}

function Disable-Task {
    param([Parameter(Mandatory)][string]$TaskPath, [Parameter(Mandatory)][string]$TaskName)
    $task = Get-ScheduledTask -TaskPath $TaskPath -TaskName $TaskName -ErrorAction SilentlyContinue
    if ($task) {
        try { $task | Disable-ScheduledTask -ErrorAction Stop | Out-Null }
        catch { $script:stepFailures += "Could not disable task ${TaskName}: $_" }
    }
}

function Enable-Task {
    param([Parameter(Mandatory)][string]$TaskPath, [Parameter(Mandatory)][string]$TaskName)
    $task = Get-ScheduledTask -TaskPath $TaskPath -TaskName $TaskName -ErrorAction SilentlyContinue
    if ($task) {
        try { $task | Enable-ScheduledTask -ErrorAction Stop | Out-Null }
        catch { $script:stepFailures += "Could not enable task ${TaskName}: $_" }
    }
}

function Remove-Bloat {
    param([Parameter(Mandatory)][string]$Name)
    try { Get-AppxPackage -Name $Name -AllUsers -ErrorAction SilentlyContinue | Remove-AppxPackage -AllUsers -ErrorAction Stop }
    catch { $script:stepFailures += "Could not remove app ${Name}: $_" }
    try {
        foreach ($package in Get-AppxProvisionedPackage -Online -ErrorAction SilentlyContinue | Where-Object DisplayName -eq $Name) {
            $package | Remove-AppxProvisionedPackage -Online -ErrorAction Stop | Out-Null
        }
    }
    catch { $script:stepFailures += "Could not remove provisioned app ${Name}: $_" }
}

function Get-WindowsBuildNumber {
    try { return [int](Get-CimInstance Win32_OperatingSystem -ErrorAction Stop).BuildNumber }
    catch { return [System.Environment]::OSVersion.Version.Build }
}

function Get-WindowsMajor {
    if ((Get-WindowsBuildNumber) -ge 22000) { 'Win11' } else { 'Win10' }
}

function Get-CompatibleTweaks {
    param([Parameter(Mandatory)][array]$Tweaks, [Parameter(Mandatory)][string]$CurrentOS)
    $Tweaks | ForEach-Object {
        if (-not $_.PSObject.Properties.Match('OS').Count) { $_ | Add-Member -NotePropertyName OS -NotePropertyValue 'Both' -Force }
        $_
    } | Where-Object { $_.OS -eq 'Both' -or $_.OS -eq $CurrentOS }
}

function Expand-LogEntry {
    param($Node)
    foreach ($item in @($Node)) {
        if ($item -is [array]) { Expand-LogEntry $item }
        elseif ($item.Id) { $item }
        elseif ($item.value) { Expand-LogEntry $item.value }
    }
}

function Get-AppliedLog {
    param([Parameter(Mandatory)][string]$Path)
    if (-not (Test-Path $Path)) { return }
    $parsed = Get-Content $Path -Raw | ConvertFrom-Json
    Expand-LogEntry $parsed
}

function Save-AppliedLog {
    param([Parameter(Mandatory)][string]$Path, [object[]]$Entries)
    if (-not $Entries) { Remove-Item $Path -ErrorAction SilentlyContinue; return }
    ConvertTo-Json -InputObject $Entries -Depth 3 | Set-Content -Path $Path -Encoding UTF8
}

function Undo-AppliedTweak {
    param([object[]]$Entries, [object[]]$Tweaks, [scriptblock]$OnStart, [scriptblock]$OnFail)
    foreach ($entry in $Entries) {
        $tweak = $Tweaks | Where-Object { $_.Id -eq $entry.Id } | Select-Object -First 1
        if (-not $tweak) { $entry; continue }
        & $OnStart $tweak | Out-Null
        try { Invoke-TweakStep $tweak.Revert | Out-Null }
        catch { & $OnFail $tweak $_ | Out-Null; $entry }
    }
}

function Get-ApplyPreview {
    param([object[]]$Tweaks)
    $ErrorActionPreference = 'Stop'
    $applied = 0
    foreach ($tweak in $Tweaks) {
        $line = "Would apply $($tweak.Id) - $($tweak.Name) [$($tweak.Risk)]"
        $isApplied = try { [bool](& $tweak.Test) } catch { $false }
        if ($isApplied) { $applied++; $line += ' (already applied)' }
        $line
    }
    "Preview only: $($Tweaks.Count) tweak(s), $applied already applied. Nothing was changed."
}

function Get-UndoPreview {
    param([object[]]$Entries, [object[]]$Tweaks)
    foreach ($entry in $Entries) {
        $tweak = $Tweaks | Where-Object { $_.Id -eq $entry.Id } | Select-Object -First 1
        if ($tweak) { "Would revert $($tweak.Id) - $($tweak.Name)" }
        else { "Would revert $($entry.Id) - $($entry.Name) (unknown tweak, would stay in the log)" }
    }
}

function Resolve-TweakId {
    param([string[]]$Ids, [object[]]$Tweaks)
    $list = @($Ids -split ',' | ForEach-Object { $_.Trim() } | Where-Object { $_ })
    $known = @($Tweaks | ForEach-Object { $_.Id })
    [PSCustomObject]@{ Ids = $list; Unknown = @($list | Where-Object { $_ -notin $known }) }
}

function ConvertTo-SearchKey {
    param([string]$Text)
    ("$Text".Normalize([Text.NormalizationForm]::FormD) -replace '\p{Mn}', '').ToLowerInvariant()
}

function Test-TweakMatch {
    param([string]$Query, [string[]]$Fields)
    $words = @((ConvertTo-SearchKey $Query) -split '\s+' | Where-Object { $_ })
    if ($words.Count -eq 0) { return $true }
    $haystack = @($Fields | ForEach-Object { ConvertTo-SearchKey $_ })
    foreach ($word in $words) {
        if (-not ($haystack | Where-Object { $_.Contains($word) })) { return $false }
    }
    return $true
}
