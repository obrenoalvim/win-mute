<#
.SYNOPSIS
    Coverage for the helpers in modules/Helpers.ps1 that every tweak's
    Apply/Revert/Test calls into. Registry tests run against a disposable
    HKCU:\Software\WinMuteTests key and the service, task and app cmdlets are
    mocked, so it needs no admin rights and touches nothing a real tweak would.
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

function Disable-ScheduledTask { param([Parameter(ValueFromPipeline)]$InputObject) process { } }
function Enable-ScheduledTask { param([Parameter(ValueFromPipeline)]$InputObject) process { } }
function Remove-AppxPackage { param([Parameter(ValueFromPipeline)]$InputObject, [switch]$AllUsers) process { } }
function Remove-AppxProvisionedPackage { param([Parameter(ValueFromPipeline)]$InputObject, [switch]$Online) process { } }

Describe 'Invoke-TweakStep' {
    It 'turns an error that does not stop the script into a failure' {
        $ErrorActionPreference = 'Continue'
        { Invoke-TweakStep { Write-Error 'registry denied' } } | Should Throw 'registry denied'
    }
}

Describe 'Service failures' {
    Context 'service that does not exist' {
        Mock Get-Service { }
        Mock Stop-Service { }
        Mock Set-Service { }
        Mock Start-Service { }

        It 'is not an error and changes nothing' {
            { Invoke-TweakStep { Disable-Svc 'WinMuteFakeSvc'; Enable-Svc 'WinMuteFakeSvc' 'Automatic' } } | Should Not Throw
            Assert-MockCalled Set-Service -Times 0 -Exactly
        }
    }

    Context 'Set-Service fails' {
        Mock Get-Service { [PSCustomObject]@{ Name = 'WinMuteFakeSvc' } }
        Mock Stop-Service { }
        Mock Set-Service { throw 'denied' }
        Mock Start-Service { }

        It 'is an error naming the service when disabling' {
            { Invoke-TweakStep { Disable-Svc 'WinMuteFakeSvc' } } | Should Throw 'WinMuteFakeSvc'
        }

        It 'is an error naming the service when enabling' {
            { Invoke-TweakStep { Enable-Svc 'WinMuteFakeSvc' 'Manual' } } | Should Throw 'WinMuteFakeSvc'
        }

        It 'runs the next step and reports only the failed one' {
            $script:secondRan = $false
            $message = ''
            try { Invoke-TweakStep { Disable-Svc 'WinMuteFakeSvc'; $script:secondRan = $true } }
            catch { $message = "$_" }
            $script:secondRan | Should Be $true
            $message | Should Be 'Could not disable service WinMuteFakeSvc: denied'
        }

        It 'starts the next call clean' {
            { Invoke-TweakStep { Disable-Svc 'WinMuteFakeSvc' } } | Should Throw
            { Invoke-TweakStep { } } | Should Not Throw
        }

        It 'keeps the tweak that failed to revert in the log' {
            $tweaks = @([PSCustomObject]@{ Id = 'a'; Revert = { Enable-Svc 'WinMuteFakeSvc' 'Manual' } })
            $left = @(Undo-AppliedTweak @([PSCustomObject]@{ Id = 'a' }) $tweaks { } { })
            ($left.Id -join ',') | Should Be 'a'
        }
    }

    Context 'only stopping or starting fails' {
        Mock Get-Service { [PSCustomObject]@{ Name = 'WinMuteFakeSvc' } }
        Mock Stop-Service { throw 'busy' }
        Mock Set-Service { }
        Mock Start-Service { throw 'busy' }

        It 'is not an error' {
            { Invoke-TweakStep { Disable-Svc 'WinMuteFakeSvc'; Enable-Svc 'WinMuteFakeSvc' 'Automatic' } } | Should Not Throw
            Assert-MockCalled Set-Service -Times 2 -Exactly
        }
    }
}

Describe 'Task and app failures' {
    Context 'task or app that does not exist' {
        Mock Get-ScheduledTask { }
        Mock Disable-ScheduledTask { }
        Mock Enable-ScheduledTask { }
        Mock Get-AppxPackage { }
        Mock Get-AppxProvisionedPackage { }
        Mock Remove-AppxPackage { }
        Mock Remove-AppxProvisionedPackage { }

        It 'is not an error and changes nothing' {
            { Invoke-TweakStep {
                Disable-Task '\WinMuteFake\' 'WinMuteFakeTask'
                Enable-Task '\WinMuteFake\' 'WinMuteFakeTask'
                Remove-Bloat 'WinMuteFakeApp'
            } } | Should Not Throw
            Assert-MockCalled Disable-ScheduledTask -Times 0 -Exactly
            Assert-MockCalled Enable-ScheduledTask -Times 0 -Exactly
            Assert-MockCalled Remove-AppxPackage -Times 0 -Exactly
            Assert-MockCalled Remove-AppxProvisionedPackage -Times 0 -Exactly
        }
    }

    Context 'Windows refuses the change' {
        Mock Get-ScheduledTask { [PSCustomObject]@{ TaskName = 'WinMuteFakeTask' } }
        Mock Disable-ScheduledTask { throw 'denied' }
        Mock Enable-ScheduledTask { throw 'denied' }
        Mock Get-AppxPackage { [PSCustomObject]@{ Name = 'WinMuteFakeApp' } }
        Mock Get-AppxProvisionedPackage { [PSCustomObject]@{ DisplayName = 'WinMuteFakeApp' } }
        Mock Remove-AppxPackage { throw 'installed denied' }
        Mock Remove-AppxProvisionedPackage { throw 'provisioned denied' }

        It 'is an error naming the task' {
            { Invoke-TweakStep { Disable-Task '\WinMuteFake\' 'WinMuteFakeTask' } } | Should Throw 'WinMuteFakeTask'
            { Invoke-TweakStep { Enable-Task '\WinMuteFake\' 'WinMuteFakeTask' } } | Should Throw 'WinMuteFakeTask'
        }

        It 'reports the installed and the provisioned app separately' {
            $message = ''
            try { Invoke-TweakStep { Remove-Bloat 'WinMuteFakeApp' } }
            catch { $message = "$_" }
            $message | Should Be 'Could not remove app WinMuteFakeApp: installed denied; Could not remove provisioned app WinMuteFakeApp: provisioned denied'
        }
    }
}

Describe 'Test-TweakMatch' {
    It 'matches everything when the query is empty or only spaces' {
        Test-TweakMatch '' @('Copilot') | Should Be $true
        Test-TweakMatch '   ' @('Copilot') | Should Be $true
    }

    It 'finds a word in any field' {
        Test-TweakMatch 'diagnostics' @('TEL01', 'Diagnostic data level', 'Telemetry', 'Shows diagnostics') | Should Be $true
    }

    It 'needs every word, each in some field' {
        Test-TweakMatch 'recall snapshots' @('AI02', 'Recall', 'Blocks screen snapshots') | Should Be $true
        Test-TweakMatch 'recall cortana' @('AI02', 'Recall', 'Blocks screen snapshots') | Should Be $false
    }

    It 'ignores case and accents' {
        Test-TweakMatch 'servicos' @("Servi$([char]0x00E7)os") | Should Be $true
        Test-TweakMatch ('SERVI' + [char]0x00C7 + 'OS') @('Servicos') | Should Be $true
    }

    It 'treats [, * and . literally' {
        Test-TweakMatch '[' @('AI01', 'Copilot') | Should Be $false
        Test-TweakMatch '*' @('AI01', 'Copilot') | Should Be $false
        Test-TweakMatch '.' @('AI01', 'Copilot') | Should Be $false
        Test-TweakMatch 'a[' @('a[b') | Should Be $true
    }

    It 'does not break on a null field' {
        Test-TweakMatch 'copilot' @($null, 'Copilot') | Should Be $true
        Test-TweakMatch 'copilot' @($null, $null) | Should Be $false
    }
}

function New-FakeTweak($id, [scriptblock]$test = { $false }) {
    [PSCustomObject]@{ Id = $id; Name = "Fake $id"; Risk = 'Safe'; Test = $test; Apply = { throw 'Apply called' }; Revert = { throw 'Revert called' } }
}

Describe 'Get-ApplyPreview' {
    It 'lists each tweak, marks the applied one and calls no Apply or Revert' {
        $lines = @(Get-ApplyPreview @((New-FakeTweak 'AI01' { $true }), (New-FakeTweak 'AI02')))
        ($lines -join '|') | Should Be 'Would apply AI01 - Fake AI01 [Safe] (already applied)|Would apply AI02 - Fake AI02 [Safe]|Preview only: 2 tweak(s), 1 already applied. Nothing was changed.'
    }

    It 'counts a Test that errors as not applied' {
        $ErrorActionPreference = 'Continue'
        $lines = @(Get-ApplyPreview @((New-FakeTweak 'a' { throw 'denied' }), (New-FakeTweak 'b' { Write-Error 'denied'; $true })))
        ($lines -join '|') | Should Be 'Would apply a - Fake a [Safe]|Would apply b - Fake b [Safe]|Preview only: 2 tweak(s), 0 already applied. Nothing was changed.'
    }
}

Describe 'Get-UndoPreview' {
    It 'lists each log entry and marks the unknown one' {
        $log = @([PSCustomObject]@{ Id = 'a'; Name = 'Old a' }, [PSCustomObject]@{ Id = 'gone'; Name = 'Old gone' })
        $lines = @(Get-UndoPreview $log @(New-FakeTweak 'a'))
        ($lines -join '|') | Should Be 'Would revert a - Fake a|Would revert gone - Old gone (unknown tweak, would stay in the log)'
    }
}

Describe 'Resolve-TweakId' {
    $tweaks = @((New-FakeTweak 'AI01'), (New-FakeTweak 'TEL02'))

    It 'splits one comma separated text' {
        $result = Resolve-TweakId @('AI01,TEL02') $tweaks
        ($result.Ids -join ',') | Should Be 'AI01,TEL02'
        @($result.Unknown).Count | Should Be 0
    }

    It 'keeps a list as it is' {
        ((Resolve-TweakId @('AI01', 'TEL02') $tweaks).Ids -join '|') | Should Be 'AI01|TEL02'
    }

    It 'drops spaces and empty parts' {
        ((Resolve-TweakId @(' AI01 , ,TEL02,', '') $tweaks).Ids -join '|') | Should Be 'AI01|TEL02'
    }

    It 'names the unknown ids and ignores case' {
        $result = Resolve-TweakId @('ai01,XX99', 'YY00') $tweaks
        ($result.Unknown -join ',') | Should Be 'XX99,YY00'
    }
}

Describe 'Invoke-WinMute.ps1 -WhatIf' {
    $ast = [System.Management.Automation.Language.Parser]::ParseFile((Join-Path $root 'Invoke-WinMute.ps1'), [ref]$null, [ref]$null)
    $blocks = @($ast.FindAll({ param($n) $n -is [System.Management.Automation.Language.IfStatementAst] -and $n.Clauses[0].Item1.Extent.Text -eq '$WhatIf' }, $true))

    function Get-CommandOffset($name) {
        $ast.FindAll({ param($n) $n -is [System.Management.Automation.Language.CommandAst] -and $n.GetCommandName() -eq $name }, $true) |
            ForEach-Object { $_.Extent.StartOffset }
    }

    It 'has one block for undo and one for apply, both ending with return' {
        $blocks.Count | Should Be 2
        foreach ($block in $blocks) {
            $last = $block.Clauses[0].Item2.Statements | Select-Object -Last 1
            $last -is [System.Management.Automation.Language.ReturnStatementAst] | Should Be $true
        }
    }

    It 'leaves the undo path before reverting or saving the log' {
        $blocks.Count | Should Be 2
        foreach ($name in 'Undo-AppliedTweak', 'Save-AppliedLog') {
            $blocks[0].Extent.EndOffset | Should BeLessThan (@(Get-CommandOffset $name)[0])
        }
    }

    It 'leaves the apply path before the restore point, the log and the apply loop' {
        $blocks.Count | Should Be 2
        foreach ($name in 'Enable-ComputerRestore', 'Checkpoint-Computer', 'Invoke-TweakStep', 'Save-AppliedLog') {
            $blocks[1].Extent.EndOffset | Should BeLessThan (@(Get-CommandOffset $name)[-1])
        }
    }
}
