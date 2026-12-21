<#
.SYNOPSIS
    Coverage for the registry-touching helpers in modules/Helpers.ps1 that
    every tweak's Apply/Revert/Test calls into. Runs against a disposable
    HKCU:\Software\WinMuteTests key so it needs no admin rights and touches
    nothing a real tweak would.
.EXAMPLE
    Invoke-Pester (Join-Path $PSScriptRoot 'Helpers.Tests.ps1')
#>

$root = Split-Path -Parent $PSScriptRoot
Get-ChildItem (Join-Path $root 'modules') -Filter '*.ps1' | ForEach-Object { . $_.FullName }

$testRoot = 'HKCU:\Software\WinMuteTests'
$logFile = Join-Path $env:TEMP 'winmute-tests-applied.json'

Describe 'Set-Reg / Remove-Reg / Test-RegValue' {
    BeforeEach {
        Remove-Item -Path $testRoot -Recurse -Force -ErrorAction SilentlyContinue
    }
    AfterAll {
        Remove-Item -Path $testRoot -Recurse -Force -ErrorAction SilentlyContinue
    }

    It 'Set-Reg creates the key path and value when neither exists' {
        Set-Reg "$testRoot\Sub" 'TestValue' 1
        (Get-ItemProperty -Path "$testRoot\Sub" -Name 'TestValue').TestValue | Should Be 1
    }

    It 'Set-Reg overwrites an existing value' {
        Set-Reg "$testRoot\Sub" 'TestValue' 1
        Set-Reg "$testRoot\Sub" 'TestValue' 2
        (Get-ItemProperty -Path "$testRoot\Sub" -Name 'TestValue').TestValue | Should Be 2
    }

    It 'Test-RegValue reflects what Set-Reg wrote' {
        Set-Reg "$testRoot\Sub" 'TestValue' 5
        Test-RegValue "$testRoot\Sub" 'TestValue' 5 | Should Be $true
        Test-RegValue "$testRoot\Sub" 'TestValue' 6 | Should Be $false
    }

    It 'Remove-Reg deletes the value but leaves the key' {
        Set-Reg "$testRoot\Sub" 'TestValue' 1
        Remove-Reg "$testRoot\Sub" 'TestValue'
        Test-RegValue "$testRoot\Sub" 'TestValue' 1 | Should Be $false
        Test-Path "$testRoot\Sub" | Should Be $true
    }

    It 'Remove-Reg on a path that does not exist does not throw' {
        { Remove-Reg "$testRoot\DoesNotExist" 'X' } | Should Not Throw
    }
}

Describe 'Applied log' {
    BeforeEach { Remove-Item $logFile -ErrorAction SilentlyContinue }
    AfterAll { Remove-Item $logFile -ErrorAction SilentlyContinue }

    function New-Entry($id) { [PSCustomObject]@{ Id = $id; Name = $id; AppliedAt = '2026-01-01T00:00:00' } }

    It 'reads back each entry, for one and for several' {
        Save-AppliedLog $logFile @(New-Entry 'a')
        (@(Get-AppliedLog $logFile).Id -join ',') | Should Be 'a'
        Save-AppliedLog $logFile @((New-Entry 'a'), (New-Entry 'b'), (New-Entry 'c'))
        (@(Get-AppliedLog $logFile).Id -join ',') | Should Be 'a,b,c'
    }

    It 'returns nothing when there is no log' {
        @(Get-AppliedLog $logFile).Count | Should Be 0
    }

    It 'reads logs that older versions wrote nested' {
        $nested = @(@((New-Entry 'a'), (New-Entry 'b')), (New-Entry 'c'))
        $nested | ConvertTo-Json -Depth 5 | Set-Content $logFile -Encoding UTF8
        (@(Get-AppliedLog $logFile).Id -join ',') | Should Be 'a,b,c'
        '[{"value":[{"Id":"a"},{"Id":"b"}],"Count":2},{"Id":"c"}]' | Set-Content $logFile -Encoding UTF8
        (@(Get-AppliedLog $logFile).Id -join ',') | Should Be 'a,b,c'
    }

    It 'saving an empty list removes the file' {
        Save-AppliedLog $logFile @(New-Entry 'a')
        Save-AppliedLog $logFile @()
        Test-Path $logFile | Should Be $false
    }

    It 'undo reverts every entry and keeps only failed and unknown ones' {
        $script:reverted = @()
        $tweaks = @(
            [PSCustomObject]@{ Id = 'a'; Revert = { $script:reverted += 'a'; 'noise' } }
            [PSCustomObject]@{ Id = 'b'; Revert = { throw 'nope' } }
            [PSCustomObject]@{ Id = 'c'; Revert = { $script:reverted += 'c' } }
        )
        $entries = 'a', 'b', 'c', 'gone' | ForEach-Object { New-Entry $_ }
        $left = @(Undo-AppliedTweak $entries $tweaks { } { })
        ($script:reverted -join ',') | Should Be 'a,c'
        ($left.Id -join ',') | Should Be 'b,gone'
    }
}
