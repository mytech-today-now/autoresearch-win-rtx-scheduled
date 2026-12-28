#Requires -Version 5.1
[CmdletBinding()]
param(
    [ValidateSet('RunLoop', 'RunNow', 'Abandon')][string]$Mode = 'RunLoop',
    [Parameter(Mandatory)][string]$LaunchScriptPath,
    [Parameter(Mandatory)][string]$RepoRootPath,
    [Parameter(Mandatory)][string]$LogDirPath,
    [Parameter(Mandatory)][string]$RunId,
    [Parameter(Mandatory)][string]$AiCallsPath,
    [Parameter(Mandatory)][string]$GitMutationsPath,
    [Parameter(Mandatory)][string]$TrainerWritesPath,
    [Parameter(Mandatory)][string]$ResultsPath,
    [Parameter(Mandatory)][string]$ReadyPath,
    [Parameter(Mandatory)][string]$ReleasePath
)

$ErrorActionPreference = 'Stop'
Set-StrictMode -Version Latest
$Script:RepoRoot = $RepoRootPath
$Script:AutoresearchLoopLock = $null
$Script:LogDir = $LogDirPath
$Script:RunLogPath = $null

$wanted = @(
    'Invoke-Git',
    'Get-AutoresearchLoopLockIdentity',
    'Read-AutoresearchLoopLockOwner',
    'Format-AutoresearchLoopLockBusyMessage',
    'Enter-AutoresearchLoopLock',
    'Exit-AutoresearchLoopLock',
    'Invoke-AutoresearchLoop'
)
$optionalDefinitions = @('Acquire-AutoresearchActionLock')
$tokens = $null
$parseErrors = $null
$ast = [System.Management.Automation.Language.Parser]::ParseFile(
    $LaunchScriptPath,
    [ref]$tokens,
    [ref]$parseErrors
)
if ($parseErrors.Count -gt 0) {
    throw "Could not parse launcher source for the loop worker: $($parseErrors[0].Message)"
}
$definitions = @($ast.FindAll({
    param($node)
    $node -is [System.Management.Automation.Language.FunctionDefinitionAst] -and
        ($wanted -contains $node.Name -or $optionalDefinitions -contains $node.Name)
}, $true))
foreach ($name in $wanted) {
    if (-not ($definitions | Where-Object { $_.Name -ceq $name })) {
        throw "Launcher function '$name' was not found for the loop worker."
    }
}
foreach ($definition in $definitions) {
    . ([scriptblock]::Create($definition.Extent.Text))
}
$Script:RunNowLockSupported = [bool]($definitions | Where-Object { $_.Name -ceq 'Acquire-AutoresearchActionLock' })

$Script:NoAiEdit = $true
function Assert-AutoresearchSourceCheckoutClean {
    param([string]$RepoRootPath)
}
function Initialize-AutoresearchIsolationSession {
    param([string]$RepoRootPath)
    return [pscustomobject]@{ Active = $true; ProfileName = 'test-loop-worker' }
}
function Remove-AutoresearchIsolationSession {
    param([psobject]$Session)
}

function Write-Json {
    param([string]$Level, [string]$Message, [hashtable]$Extra = $null)
    if ($Message -like '*stale autoresearch repository lock owner*') {
        $previousPid = if ($null -ne $Extra) { $Extra.staleOwnerProcessId } else { $null }
        [Console]::Out.WriteLine("STALE_OWNER_PID=$previousPid")
    }
}

function Start-AutoresearchFakeTrainerChild {
    $fixtureDirectory = Split-Path -Parent $ReadyPath
    $trainerPath = Join-Path $PSScriptRoot 'autoresearch-lock-trainer.ps1'
    $trainerReadyPath = Join-Path $fixtureDirectory "$RunId.trainer-ready"
    $trainerStdOutPath = Join-Path $fixtureDirectory "$RunId.trainer.stdout.txt"
    $trainerStdErrPath = Join-Path $fixtureDirectory "$RunId.trainer.stderr.txt"
    $shellPath = (Get-Process -Id $PID -ErrorAction Stop).Path
    $arguments = @(
        '-NoProfile',
        '-ExecutionPolicy', 'Bypass',
        '-File', ('"{0}"' -f $trainerPath),
        '-RunId', $RunId,
        '-ResultsPath', ('"{0}"' -f $ResultsPath),
        '-ReadyPath', ('"{0}"' -f $trainerReadyPath),
        '-ReleasePath', ('"{0}"' -f $ReleasePath),
        '-WritesPath', ('"{0}"' -f $TrainerWritesPath)
    )
    $process = Start-Process -FilePath $shellPath -ArgumentList $arguments -PassThru -WindowStyle Hidden `
        -RedirectStandardOutput $trainerStdOutPath -RedirectStandardError $trainerStdErrPath
    return [pscustomobject]@{
        Process = $process
        ReadyPath = $trainerReadyPath
        StdOutPath = $trainerStdOutPath
        StdErrPath = $trainerStdErrPath
    }
}

function Wait-AutoresearchFakeTrainerReady {
    param([Parameter(Mandatory)][psobject]$Trainer)

    $deadline = [DateTime]::UtcNow.AddSeconds(30)
    while ([DateTime]::UtcNow -lt $deadline) {
        if (Test-Path -LiteralPath $Trainer.ReadyPath -PathType Leaf) { return }
        if ($Trainer.Process.HasExited) {
            $stdout = if (Test-Path -LiteralPath $Trainer.StdOutPath) { Get-Content -LiteralPath $Trainer.StdOutPath -Raw } else { '' }
            $stderr = if (Test-Path -LiteralPath $Trainer.StdErrPath) { Get-Content -LiteralPath $Trainer.StdErrPath -Raw } else { '' }
            throw "Fake trainer for $RunId exited before its barrier (exit $($Trainer.Process.ExitCode)). stdout: $stdout stderr: $stderr"
        }
        Start-Sleep -Milliseconds 25
    }
    throw "Fake trainer for $RunId did not reach its barrier within 30 seconds."
}

function Wait-AutoresearchFakeTrainerExit {
    param([Parameter(Mandatory)][psobject]$Trainer)

    if (-not $Trainer.Process.WaitForExit(30000)) {
        Stop-Process -Id $Trainer.Process.Id -Force -ErrorAction SilentlyContinue
        throw "Fake trainer for $RunId did not exit within 30 seconds."
    }
    if ($Trainer.Process.ExitCode -ne 0) {
        $stderr = if (Test-Path -LiteralPath $Trainer.StdErrPath) { Get-Content -LiteralPath $Trainer.StdErrPath -Raw } else { '' }
        throw "Fake trainer for $RunId exited with code $($Trainer.Process.ExitCode): $stderr"
    }
}

if ($Mode -eq 'Abandon') {
    $lock = Enter-AutoresearchLoopLock -RepoRootPath $RepoRootPath
    if (-not $lock.Acquired) { exit 2 }
    [Console]::Out.WriteLine("ABANDONED_PID=$PID")
    [Console]::Out.Flush()
    [Environment]::Exit(86)
}

if ($Mode -eq 'RunNow') {
    $runNowLock = $null
    if ($Script:RunNowLockSupported) {
        $lockExitCode = Acquire-AutoresearchActionLock -Workload 'RunNow'
        if ($lockExitCode -ne 0) {
            [Console]::Out.WriteLine("RUNNOW_RESULT=$lockExitCode")
            exit ([int]$lockExitCode)
        }
        $runNowLock = $Script:AutoresearchLoopLock
    }

    try {
        $utf8 = New-Object System.Text.UTF8Encoding($false)
        $runLogPath = Join-Path $LogDirPath 'run.log'
        $startRecord = [pscustomobject]@{
            ownerId  = $RunId
            ownerPid = [int]$PID
            phase    = 'run-now-started'
        }
        [System.IO.File]::WriteAllText($runLogPath, (($startRecord | ConvertTo-Json -Compress) + [Environment]::NewLine), $utf8)
        $trainer = Start-AutoresearchFakeTrainerChild
        Wait-AutoresearchFakeTrainerReady -Trainer $trainer
        [System.IO.File]::WriteAllText($ReadyPath, "$RunId|$PID", $utf8)
        Wait-AutoresearchFakeTrainerExit -Trainer $trainer
    } finally {
        if ($null -ne $runNowLock) {
            Exit-AutoresearchLoopLock -Lock $runNowLock
            $Script:AutoresearchLoopLock = $null
        }
    }
    [Console]::Out.WriteLine('RUNNOW_RESULT=0')
    exit 0
}

function Invoke-AutoresearchLoopCore {
    $utf8 = New-Object System.Text.UTF8Encoding($false)
    $Script:RunLogPath = Join-Path $LogDirPath 'run.log'
    New-Item -ItemType File -Path $Script:RunLogPath -Force | Out-Null

    $startRecord = [pscustomobject]@{
        ownerId  = $RunId
        ownerPid = [int]$PID
        phase    = 'edit-started'
    }
    [System.IO.File]::WriteAllText(
        $Script:RunLogPath,
        (($startRecord | ConvertTo-Json -Compress) + [Environment]::NewLine),
        $utf8
    )
    [System.IO.File]::AppendAllText($AiCallsPath, "$RunId|$PID$([Environment]::NewLine)", $utf8)
    $trainer = Start-AutoresearchFakeTrainerChild
    Wait-AutoresearchFakeTrainerReady -Trainer $trainer
    [System.IO.File]::WriteAllText($ReadyPath, "$RunId|$PID", $utf8)
    Wait-AutoresearchFakeTrainerExit -Trainer $trainer

    $branch = "autoresearch/lock-test-$RunId"
    $gitOutput = & git -C $RepoRootPath branch $branch 2>&1 | Out-String
    if ($LASTEXITCODE -ne 0) {
        throw "Temporary fixture Git mutation failed for ${RunId}: $($gitOutput.Trim())"
    }
    [System.IO.File]::AppendAllText($GitMutationsPath, "$RunId|branch|$PID$([Environment]::NewLine)", $utf8)
    $finishRecord = [pscustomobject]@{
        ownerId  = $RunId
        ownerPid = [int]$PID
        phase    = 'loop-finished'
    }
    [System.IO.File]::AppendAllText(
        $Script:RunLogPath,
        (($finishRecord | ConvertTo-Json -Compress) + [Environment]::NewLine),
        $utf8
    )
    return 0
}

$loopResult = Invoke-AutoresearchLoop
[Console]::Out.WriteLine("LOOP_RESULT=$loopResult")
exit ([int]$loopResult)
