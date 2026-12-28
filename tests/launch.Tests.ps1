#Requires -Version 5.1

function script:Get-LaunchFixtureState {
    $state = [ordered]@{}
    foreach ($name in @(
        'LogDir',
        'AggregateLog',
        'AggregateLogMaxBytes',
        'AggregateLogArchiveRetentionCount',
        'AggregateLogMutexWaitMilliseconds',
        'DebugEnabled',
        'RunLogPath',
        'AutoresearchLoopLock',
        'AutoresearchIsolationSession',
        'AutoresearchIsolationPoisoned',
        'LogRetentionCount',
        'LogRetentionDays',
        'TaskLaunchStatePath',
        'LauncherAclStatus',
        'LauncherAclFailure',
        'DefaultsPath',
        'LegacyDefaultsPath',
        'RepoRoot',
        'CanonicalScript',
        'Provider',
        'Model',
        'OllamaHost',
        'ApiKey',
        'ProviderApiKeyForAi',
        'AzureEndpoint',
        'AzureDeployment',
        'SchedulerPolicy',
        'MaxLoopMinutes',
        'MaxConsecutiveIterationFailures',
        'PerRunTimeoutMinutes',
        'NoAiEdit',
        'TaskName',
        'TaskPath',
        'ScheduledTaskAuthor',
        'ScheduledCredentialTargetPrefix',
        'ApiKeyPipeEnvironmentVariable',
        'TaskFixtureRoot',
        'ScheduleFrequency',
        'ScheduleTime',
        'captured',
        'historyCount',
        'installCalls',
        'rollbackCalls',
        'smokeCalls',
        'pathRefreshCount',
        'registerCount',
        'registeredTaskProbes',
        'startProcessArgs',
        'steps',
        'unregisterCount'
    )) {
        $variable = Get-Variable -Scope Script -Name $name -ErrorAction SilentlyContinue
        $state[$name] = if ($null -ne $variable) { $variable.Value } else { $null }
    }

    return [pscustomobject]$state
}

function script:Set-LaunchFixtureState {
    param([Parameter(Mandatory)][psobject]$State)

    foreach ($property in $State.PSObject.Properties) {
        Set-Variable -Scope Script -Name $property.Name -Value $property.Value -Force
    }
}

function script:Initialize-LaunchFixtureState {
    param([Parameter(Mandatory)][string]$LaunchScriptPath)

    $logDir = Join-Path (Join-Path $env:HOMEDRIVE 'myTech.Today') 'logs'
    $script:LogDir = $logDir
    $script:AggregateLog = Join-Path $logDir 'autoresearch.jsonl'
    $script:AggregateLogMaxBytes = 10MB
    $script:AggregateLogArchiveRetentionCount = 3
    $script:AggregateLogMutexWaitMilliseconds = 30000
    $script:DebugEnabled = $false
    $script:RunLogPath = $null
    $script:AutoresearchIsolationSession = $null
    $script:AutoresearchIsolationPoisoned = $false
    $script:LogRetentionCount = 25
    $script:LogRetentionDays = 14
    $script:TaskLaunchStatePath = Join-Path $logDir 'autoresearch-task-launch.json'
    $script:LauncherAclStatus = @{}
    $script:LauncherAclFailure = $null
    $defaultsRoot = Join-Path $env:TEMP ('autoresearch-launch-config-' + [guid]::NewGuid().ToString('N'))
    $script:DefaultsPath = Join-Path $defaultsRoot 'myTech.Today\autoresearch-win-rtx-scheduled\launch.json'
    $script:LegacyDefaultsPath = Join-Path (Join-Path $defaultsRoot 'canonical\scripts') 'launch.json'
    $script:RepoRoot = Split-Path -Parent $PSScriptRoot
    $script:CanonicalScript = (Resolve-Path -LiteralPath $LaunchScriptPath).Path
    $script:Provider = 'ollama'
    $script:Model = 'qwen2.5-coder:latest'
    $script:OllamaHost = 'http://127.0.0.1:11434'
    $script:ApiKey = $null
    $script:ProviderApiKeyForAi = $null
    $script:AzureEndpoint = $null
    $script:AzureDeployment = $null
    $script:SchedulerPolicy = 'IdleOnly'
    $script:TaskName = 'Autoresearch-Train'
    $script:TaskPath = '\myTech.Today\'
    $script:ScheduledTaskAuthor = 'myTech.Today (sales@mytech.today)'
    $script:TaskFixtureRoot = $null
    $script:ScheduleFrequency = 'Daily'
    $script:ScheduleTime = $null
    $script:MaxLoopMinutes = 0
    $script:MaxConsecutiveIterationFailures = 5
    $script:PerRunTimeoutMinutes = 10
    $script:NoAiEdit = $false
    $script:captured = @()
    $script:historyCount = 0
    $script:installCalls = @()
    $script:rollbackCalls = @()
    $script:smokeCalls = @()
    $script:pathRefreshCount = 0
    $script:registerCount = 0
    $script:registeredTaskProbes = 0
    $script:startProcessArgs = $null
    $script:steps = @()
    $script:unregisterCount = 0
    $script:previousLaunchScope = Get-LaunchFixtureState
}

BeforeAll {
    $scriptPath = Join-Path $PSScriptRoot '..\scripts\launch.ps1'
    if (-not (Test-Path -LiteralPath $scriptPath)) {
        throw "launch.ps1 not found at $scriptPath"
    }

    # Extract only the helper function definitions from launch.ps1 so the
    # script's top-level main flow (preflight, GUI, task registration) does
    # not execute when the test file loads.
    $wanted = @(
        'ConvertTo-ForwardArgs',
        'ConvertTo-SingleQuotedLiteral',
        'New-ProtectedApiKeyPipe',
        'Receive-ProtectedApiKey',
        'Format-WindowsProcessArguments',
        'Start-ProtectedApiKeyProcess',
        'Start-ProtectedApiKeyChild',
        'Format-CommandLine',
        'Format-CommandLineArgumentList',
        'ConvertTo-WeekdayMask',
        'Get-ComputerIdleState',
        'Get-IdlePolicyEligibility',
        'Get-CurrentProcessCommandLine',
        'Get-RedactedTaskLaunchCommandLine',
        'Get-RedactedTaskLaunchState',
        'Get-PwshExePath',
        'Get-ScheduleTriggerSpec',
        'Get-ScheduleTimeOptions',
        'Get-ScheduleTimeDefault',
        'Get-SchedulerPolicyInfo',
        'Get-ScheduledTaskDescription',
        'Get-TaskLauncherPlan',
        'Get-TaskXml',
        'Assert-LauncherTaskXml',
        'Get-LauncherErrorExitCode',
        'Invoke-TaskLaunchSupervisor',
        'Test-ScheduleTime',
        'Get-TaskTrigger',
        'Invoke-IdlePolicyGate',
        'Wait-AutoresearchProcess',
        'Get-ProviderApiKeyEnvironmentName',
        'Clear-ProviderApiKeyEnvironment',
        'Set-WorkloadEnvironment',
        'Get-RunModelIdentityMetadata',
        'Get-RunLogOllamaEndpoint',
        'Write-RunStartMetadata',
        'Invoke-Workload',
        'Get-CurrentWindowsUserSid',
        'Get-ScheduledCredentialTarget',
        'Read-WindowsGenericCredential',
        'Get-ScheduledCredentialSetupGuidance',
        'Get-ScheduledProviderCredential',
        'Assert-ScheduledProviderCredentialAvailable',
        'Invoke-CheckpointRetention',
        'Get-VersionToken',
        'ConvertTo-VersionObject',
        'Get-ToolVersion',
        'Get-CompatibleVersionFromList',
        'Get-UvReleaseVersions',
        'Get-UvCompatibleTargetVersion',
        'Get-WingetPackageVersions',
        'Get-OllamaCompatibleTargetVersion',
        'Get-NpmGlobalPackageVersion',
        'Get-PinnedAiPoweredVersion',
        'Read-LaunchDefaults',
        'Save-LaunchDefaults',
        'Initialize-LaunchConfig',
        'Update-SessionPath',
        'Start-OllamaServer',
        'Sync-OllamaModel',
        'Add-RunLogReason',
        'Get-RunLogMetadata',
        'Get-RunLogRetentionPlan',
        'Limit-RunLogs',
        'Add-ResultsTsvRow',
        'ConvertFrom-InvariantMetric',
        'Assert-AutoresearchSourceCheckoutClean',
        'Get-CurrentBestValBpb',
        'Initialize-ResultsTsv',
        'New-AiPoweredEditPromptData',
        'Get-AiPromptProviderScope',
        'New-AiPromptDisclosure',
        'Show-AiPromptDisclosureWindow',
        'Show-AiPromptDisclosureConsole',
        'Show-AiPromptDisclosure',
        'Confirm-AiPromptDisclosure',
        'Invoke-AiPoweredEdit',
        'Invoke-AutoresearchGit',
        'Get-AutoresearchProcessTreeIds',
        'Stop-AutoresearchProcessTree',
        'Initialize-AutoresearchAppContainerNative',
        'Assert-AutoresearchSandboxPath',
        'Invoke-AutoresearchAppContainerAcl',
        'Initialize-AutoresearchIsolationSession',
        'Remove-AutoresearchIsolationSession',
        'Get-AutoresearchTrainingEnvironment',
        'Start-AutoresearchAppContainerProcess',
        'Start-AutoresearchTrainingChild',
        'Complete-AutoresearchTrainingChild',
        'Move-AutoresearchIterationCheckpoints',
        'Invoke-AutoresearchIteration',
        'Assert-AutoresearchGeneratedCodeReviewAvailable',
        'Confirm-AutoresearchGeneratedCode',
        'Get-AutoresearchLoopLockIdentity',
        'Read-AutoresearchLoopLockOwner',
        'Format-AutoresearchLoopLockBusyMessage',
        'Enter-AutoresearchLoopLock',
        'Exit-AutoresearchLoopLock',
        'Get-AutoresearchLoopTime',
        'Get-AutoresearchLoopBackoffDelayMilliseconds',
        'Start-AutoresearchLoopSleep',
        'Wait-AutoresearchLoopBackoff',
        'Write-AutoresearchLoopTerminalSummary',
        'Invoke-AutoresearchLoopCore',
        'Invoke-AutoresearchLoop',
        'Invoke-Git',
        'New-AutoresearchExperimentBranch',
        'Read-RunLogMetrics',
        'Invoke-UvSelfUpdate',
        'Test-UvSmoke',
        'Invoke-OllamaUpgrade',
        'Test-OllamaSmoke',
        'Invoke-AiPoweredInstall',
        'Test-AiPoweredSmoke',
        'Invoke-CompatibilityCheckedUpdateStep',
        'Invoke-UvUpdate',
        'Invoke-OllamaUpdate',
        'Invoke-AiPoweredUpdate',
        'Invoke-Update',
        'Write-Json',
        'Write-TaskLaunchState',
        'New-Dir',
        'Test-WindowsHost',
        'Get-LauncherAclPrincipals',
        'ConvertTo-LauncherSidValue',
        'Test-LauncherDirectoryAcl',
        'Set-LauncherDirectoryAcl',
        'Ensure-LauncherDirectoryAcl',
        'Initialize-LauncherStorage',
        'Get-AggregateLogArchivePaths',
        'Get-AggregateLogMutexName',
        'Move-AggregateLogFile',
        'Replace-AggregateLogFile',
        'Write-AggregateLogLineToFile',
        'Get-AggregateLogRetentionPlan',
        'Complete-AggregateLogRetention',
        'New-AggregateLogArchivePath',
        'New-AggregateContinuationLine',
        'New-AggregateRetentionOutcomeLine',
        'Get-AggregateLogBoundedLine',
        'Compact-AggregateLogIfNeeded',
        'Restore-AggregateLogHandoff',
        'Invoke-AggregateLogRotation',
        'Add-AggregateLogEntry',
        'Get-TaskLaunchStatePath',
        'Get-TaskLaunchExitDisposition',
        'Register-LauncherTask',
        'Unregister-LauncherTask',
        'Get-RegisteredLauncherTask',
        'Enable-TaskHistoryLog'
    )
    $ast = [System.Management.Automation.Language.Parser]::ParseFile(
        $scriptPath, [ref]$null, [ref]$null)
    $funcs = $ast.FindAll({
        param($n) $n -is [System.Management.Automation.Language.FunctionDefinitionAst]
    }, $true) | Where-Object { $wanted -contains $_.Name }
    foreach ($f in $funcs) {
        . ([scriptblock]::Create($f.Extent.Text))
    }

    $script:RepoRoot = Split-Path -Parent $PSScriptRoot
    $script:CanonicalScript = (Resolve-Path $scriptPath).Path
    $script:TaskName = 'Autoresearch-Train'
    $script:TaskPath = '\myTech.Today\'
    $script:ScheduledTaskAuthor = 'myTech.Today (sales@mytech.today)'
    $script:ScheduledCredentialTargetPrefix = 'myTech.Today/autoresearch-win-rtx-scheduled'
    $script:ApiKeyPipeEnvironmentVariable = 'AUTORESEARCH_API_KEY_PIPE'

    # Provide a stub when running on hosts without the Windows ScheduledTasks
    # module so Mock has a target to replace.
    if (-not (Get-Command New-ScheduledTaskTrigger -ErrorAction SilentlyContinue)) {
        function global:New-ScheduledTaskTrigger {
            [CmdletBinding()]
            param(
                [switch]$Once, [switch]$Daily, [switch]$Weekly,
                [datetime]$At, [timespan]$RepetitionInterval,
                $DaysOfWeek
            )
        }
    }

    Initialize-LaunchFixtureState -LaunchScriptPath $scriptPath
}

function script:New-TestRoot {
    param([string]$Name)
    $path = Join-Path $env:TEMP ("autoresearch-$Name-" + [guid]::NewGuid().ToString("N"))
    New-Item -ItemType Directory -Path $path -Force | Out-Null
    return $path
}

function script:Remove-TestRoot {
    param([Parameter(Mandatory)][string]$Path)

    $tempRoot = [System.IO.Path]::GetFullPath($env:TEMP).TrimEnd([System.IO.Path]::DirectorySeparatorChar, [System.IO.Path]::AltDirectorySeparatorChar)
    $fullPath = [System.IO.Path]::GetFullPath($Path)
    $tempPrefix = $tempRoot + [System.IO.Path]::DirectorySeparatorChar
    if (-not $fullPath.StartsWith($tempPrefix, [System.StringComparison]::OrdinalIgnoreCase)) {
        throw 'Refusing to remove a bootstrap fixture outside the temporary directory.'
    }
    if (Test-Path -LiteralPath $fullPath -PathType Container) {
        Remove-Item -LiteralPath $fullPath -Recurse -Force -ErrorAction Stop
    }
}

function script:Write-RunLogFixture {
    param(
        [Parameter(Mandatory)][string]$Directory,
        [Parameter(Mandatory)][string]$Name,
        [Parameter(Mandatory)][int]$ExitCode,
        [datetime]$LastWriteTimeUtc = (Get-Date).ToUniversalTime(),
        [switch]$IncludeErrorLine
    )

    $path = Join-Path $Directory $Name
    $lines = @(
        ([ordered]@{
            ts    = '2026-01-01T00:00:00.0000000Z'
            level = 'info'
            msg   = 'Starting workload'
        } | ConvertTo-Json -Compress)
    )
    if ($IncludeErrorLine) {
        $lines += ([ordered]@{
            ts    = '2026-01-01T00:00:01.0000000Z'
            level = 'error'
            msg   = 'simulated failure'
        } | ConvertTo-Json -Compress)
    }
    $lines += ([ordered]@{
        ts       = '2026-01-01T00:00:02.0000000Z'
        level    = 'info'
        msg      = 'Workload finished'
        exitCode = $ExitCode
    } | ConvertTo-Json -Compress)

    Set-Content -LiteralPath $path -Value $lines -Encoding UTF8
    [System.IO.File]::SetLastWriteTimeUtc($path, $LastWriteTimeUtc)
    return $path
}

function script:ConvertTo-SingleQuotedLiteral {
    param([Parameter(Mandatory)][AllowEmptyString()][string]$Value)
    return "'" + ($Value -replace "'", "''") + "'"
}

function script:New-FakeGitCommand {
    param(
        [Parameter(Mandatory)][string]$Root,
        [Parameter(Mandatory)][string]$LogPath
    )
    $bin = Join-Path $Root 'bin'
    New-Item -ItemType Directory -Path $bin -Force | Out-Null
    $gitExecutable = (Get-Command -Name 'git.exe' -CommandType Application -ErrorAction Stop | Select-Object -First 1).Source
    $content = @"
@echo off
setlocal
echo %*>>"$LogPath"
if /i "%1"=="clone" exit /b 81
if /i "%1"=="-C" if /i "%3"=="pull" (
    if /i "%4"=="--ff-only" if /i "%5"=="origin" if /i "%6"=="main" exit /b 0
    exit /b 83
)
if /i "%1"=="-C" if /i "%3"=="status" (
    "$gitExecutable" %*
    exit /b %errorlevel%
)
if /i "%1"=="-C" if /i "%3"=="rev-parse" (
    "$gitExecutable" %*
    exit /b %errorlevel%
)
if /i "%1"=="-C" if /i "%3"=="remote" (
    "$gitExecutable" %*
    exit /b %errorlevel%
)
exit /b 0
"@
    Set-Content -LiteralPath (Join-Path $bin 'git.cmd') -Value $content -Encoding ASCII
    return $bin
}

function script:New-TemporaryGitRepository {
    param(
        [Parameter(Mandatory)][string]$Root,
        [Parameter(Mandatory)][string]$OriginUrl,
        [switch]$Dirty
    )

    New-Item -ItemType Directory -Path (Join-Path $Root 'scripts') -Force | Out-Null
    Set-Content -LiteralPath (Join-Path $Root '.gitignore') -Value 'ignored.sentinel' -Encoding ASCII
    Set-Content -LiteralPath (Join-Path $Root 'tracked.txt') -Value 'tracked baseline' -Encoding ASCII
    Set-Content -LiteralPath (Join-Path $Root 'scripts\launch.ps1') -Value '# canonical launcher fixture' -Encoding ASCII

    & git.exe -C $Root init --quiet
    if ($LASTEXITCODE -ne 0) { throw 'Could not initialize the temporary Git repository.' }
    & git.exe -C $Root add -- .gitignore tracked.txt scripts/launch.ps1
    if ($LASTEXITCODE -ne 0) { throw 'Could not stage the temporary Git repository fixture.' }
    & git.exe -C $Root -c user.name=BootstrapTest -c user.email=bootstrap@example.invalid commit --quiet -m initial
    if ($LASTEXITCODE -ne 0) { throw 'Could not commit the temporary Git repository fixture.' }
    & git.exe -C $Root branch -M main
    if ($LASTEXITCODE -ne 0) { throw 'Could not set the temporary Git repository release branch.' }
    & git.exe -C $Root remote add origin $OriginUrl
    if ($LASTEXITCODE -ne 0) { throw 'Could not configure the temporary Git repository origin.' }

    $trackedPath = Join-Path $Root 'tracked.txt'
    $untrackedPath = Join-Path $Root 'untracked.sentinel'
    $ignoredPath = Join-Path $Root 'ignored.sentinel'
    if ($Dirty) {
        Set-Content -LiteralPath $trackedPath -Value 'tracked user edit' -Encoding ASCII
        Set-Content -LiteralPath $untrackedPath -Value 'untracked user data' -Encoding ASCII
    }
    Set-Content -LiteralPath $ignoredPath -Value 'ignored user data' -Encoding ASCII

    return [pscustomobject]@{
        TrackedPath   = $trackedPath
        UntrackedPath = $untrackedPath
        IgnoredPath   = $ignoredPath
        LauncherPath  = Join-Path $Root 'scripts\launch.ps1'
    }
}

function script:New-LocalBootstrapGitFixture {
    param([Parameter(Mandatory)][string]$Root)

    $remote = Join-Path $Root 'origin.git'
    $seed = Join-Path $Root 'seed'
    $canonical = Join-Path $Root 'canonical'
    & git.exe init --bare --quiet $remote
    if ($LASTEXITCODE -ne 0) { throw 'Could not initialize the disposable bare Git remote.' }

    $seedFiles = New-TemporaryGitRepository -Root $seed -OriginUrl $remote
    & git.exe -C $seed push --quiet origin main
    if ($LASTEXITCODE -ne 0) { throw 'Could not publish the initial local fixture commit.' }
    & git.exe -C $remote symbolic-ref HEAD refs/heads/main
    if ($LASTEXITCODE -ne 0) { throw 'Could not set the local bare remote default branch.' }

    & git.exe clone --quiet --branch main $remote $canonical
    if ($LASTEXITCODE -ne 0) { throw 'Could not create the disposable canonical Git clone.' }
    $priorRevision = (& git.exe -C $canonical rev-parse --verify 'HEAD^{commit}').Trim()

    Set-Content -LiteralPath $seedFiles.TrackedPath -Value 'target revision content' -Encoding ASCII
    & git.exe -C $seed add -- tracked.txt
    if ($LASTEXITCODE -ne 0) { throw 'Could not stage the moved-main fixture commit.' }
    & git.exe -C $seed -c user.name=BootstrapTest -c user.email=bootstrap@example.invalid commit --quiet -m moved-main
    if ($LASTEXITCODE -ne 0) { throw 'Could not create the moved-main fixture commit.' }
    & git.exe -C $seed push --quiet origin main
    if ($LASTEXITCODE -ne 0) { throw 'Could not move the disposable remote main branch.' }
    $targetRevision = (& git.exe -C $seed rev-parse --verify 'HEAD^{commit}').Trim()

    return [pscustomobject]@{
        Remote         = $remote
        Seed           = $seed
        Canonical      = $canonical
        PriorRevision  = $priorRevision
        TargetRevision = $targetRevision
        TrackedPath    = Join-Path $canonical 'tracked.txt'
    }
}

function script:Invoke-BootstrapTestFixture {
    param(
        [Parameter(Mandatory)][string]$ScriptPath,
        [Parameter(Mandatory)][string]$CanonicalRepo,
        [Parameter(Mandatory)][string]$GitBin,
        [Parameter(Mandatory)][string]$Root,
        [Parameter(Mandatory)][string]$RepoUrl,
        [int]$FetchExitCode = 0,
        [int]$ChildExitCode = 0,
        [string[]]$ForwardArgs = @(),
        [AllowEmptyString()][string]$BootstrapRevision = '',
        [switch]$UseLocalGit,
        [switch]$AllowClone,
        [switch]$FailMergeAfterApply
    )

    $gitExecutable = (Get-Command -Name 'git.exe' -CommandType Application -ErrorAction Stop | Select-Object -First 1).Source
    $useLocalGitLiteral = if ($UseLocalGit) { '$true' } else { '$false' }
    $allowCloneLiteral = if ($AllowClone) { '$true' } else { '$false' }
    $failMergeAfterApplyLiteral = if ($FailMergeAfterApply) { '$true' } else { '$false' }
    $targetRevisionLiteral = "'" + ($BootstrapRevision -replace "'", "''") + "'"
    $fetchExitCodeLiteral = [string]$FetchExitCode
    $startProcessLog = Join-Path $Root 'start-process.log'
    $removeItemLog = Join-Path $Root 'remove-item.log'
    $command = @"
`$ErrorActionPreference = 'Continue'
`$env:AUTORESEARCH_DOT_SOURCE_ONLY = '1'
function Start-Process {
    [CmdletBinding()]
    param(
        [string]`$FilePath,
        [object[]]`$ArgumentList,
        [switch]`$NoNewWindow,
        [switch]`$PassThru,
        [switch]`$Wait
    )
    [System.IO.File]::AppendAllText($(ConvertTo-SingleQuotedLiteral $startProcessLog), (`$FilePath + '|' + (`$ArgumentList -join '|') + [Environment]::NewLine))
    return [pscustomobject]@{ ExitCode = $(ConvertTo-SingleQuotedLiteral ([string]$ChildExitCode)) }
}
function Remove-Item {
    [CmdletBinding()]
    param(
        [string]`$LiteralPath,
        [switch]`$Recurse,
        [switch]`$Force
    )
    [System.IO.File]::AppendAllText($(ConvertTo-SingleQuotedLiteral $removeItemLog), (`$LiteralPath + [Environment]::NewLine))
}
`$env:PATH = $(ConvertTo-SingleQuotedLiteral $GitBin) + ';' + `$env:PATH
`$useLocalGit = $useLocalGitLiteral
`$allowClone = $allowCloneLiteral
`$failMergeAfterApply = $failMergeAfterApplyLiteral
`$targetRevision = $targetRevisionLiteral
`$fetchExitCode = $fetchExitCodeLiteral
function git {
    `$gitArguments = @(`$args)
    [System.IO.File]::AppendAllText($(ConvertTo-SingleQuotedLiteral (Join-Path $Root 'git-invocations.log')), (`$gitArguments -join ' ') + [Environment]::NewLine)
    if (`$gitArguments.Count -gt 0 -and `$gitArguments[0] -ieq 'clone') {
        if (`$allowClone) {
            & $(ConvertTo-SingleQuotedLiteral $gitExecutable) @gitArguments 2>`$null
            `$global:LASTEXITCODE = `$LASTEXITCODE
            return
        }
        `$global:LASTEXITCODE = 81
        return
    }
    if (-not `$useLocalGit -and `$gitArguments.Count -ge 3 -and `$gitArguments[0] -ieq '-C' -and `$gitArguments[2] -ieq 'fetch') {
        `$global:LASTEXITCODE = `$fetchExitCode
        return
    }
    if (-not `$useLocalGit -and `$gitArguments.Count -ge 5 -and `$gitArguments[0] -ieq '-C' -and
        `$gitArguments[2] -ieq 'rev-parse' -and `$gitArguments[3] -ieq '--verify' -and
        `$gitArguments[4] -ceq 'FETCH_HEAD^{commit}') {
        Write-Output `$targetRevision
        `$global:LASTEXITCODE = 0
        return
    }
    if (`$failMergeAfterApply -and `$gitArguments.Count -ge 4 -and `$gitArguments[0] -ieq '-C' -and `$gitArguments[2] -ieq 'merge') {
        & $(ConvertTo-SingleQuotedLiteral $gitExecutable) @gitArguments 2>`$null
        `$mergeExitCode = `$LASTEXITCODE
        `$global:LASTEXITCODE = if (`$mergeExitCode -eq 0) { 86 } else { `$mergeExitCode }
        return
    }
    & $(ConvertTo-SingleQuotedLiteral $gitExecutable) @gitArguments 2>`$null
    `$global:LASTEXITCODE = `$LASTEXITCODE
}
. $(ConvertTo-SingleQuotedLiteral $ScriptPath)
Set-Variable -Scope Script -Name CanonicalRepo -Value $(ConvertTo-SingleQuotedLiteral $CanonicalRepo) -Force
Set-Variable -Scope Script -Name InstallRoot -Value $(ConvertTo-SingleQuotedLiteral (Split-Path -Parent $CanonicalRepo)) -Force
Set-Variable -Scope Script -Name CanonicalScript -Value $(ConvertTo-SingleQuotedLiteral (Join-Path $CanonicalRepo 'scripts\launch.ps1')) -Force
Set-Variable -Scope Script -Name RepoUrl -Value $(ConvertTo-SingleQuotedLiteral $RepoUrl) -Force
Invoke-Bootstrap -ForwardArgs @($(($ForwardArgs | ForEach-Object { ConvertTo-SingleQuotedLiteral $_ }) -join ',')) -BootstrapRevision $targetRevisionLiteral
"@

    return Invoke-PowershellCommandForTest -Command $command -Environment @{ PATH = "$GitBin;$env:PATH" }
}

function script:Write-FakePesterModule {
    param(
        [Parameter(Mandatory)][string]$Root,
        [Parameter(Mandatory)][string]$Version
    )

    $moduleRoot = Join-Path $Root (Join-Path 'Pester' $Version)
    New-Item -ItemType Directory -Path $moduleRoot -Force | Out-Null
    Set-Content -LiteralPath (Join-Path $moduleRoot 'Pester.psd1') -Value @"
@{
  RootModule = 'Pester.psm1'
  ModuleVersion = '$Version'
  GUID = '9b4b87df-5f8d-4a3e-83f7-9e2b0a2a7fd4'
  Author = 'autoresearch tests'
  CompanyName = 'autoresearch'
  PowerShellVersion = '5.1'
}
"@ -Encoding ASCII
    Set-Content -LiteralPath (Join-Path $moduleRoot 'Pester.psm1') -Value @'
# Fake Pester module used by bootstrap regression tests.
'@ -Encoding ASCII
    return $moduleRoot
}

function script:Write-ProviderVerificationFixture {
    param([Parameter(Mandatory)][string]$Root)
    New-Item -ItemType Directory -Path (Join-Path $Root 'scripts') -Force | Out-Null
    New-Item -ItemType Directory -Path (Join-Path $Root 'src') -Force | Out-Null
    Set-Content -LiteralPath (Join-Path $Root 'package.json') -Value @'
{
  "dependencies": {
    "ai-powered": "^0.3.2"
  }
}
'@ -Encoding ASCII
    Set-Content -LiteralPath (Join-Path $Root 'package-lock.json') -Value @'
{
  "name": "fixture",
  "lockfileVersion": 3,
  "packages": {
    "": {
      "dependencies": {
        "ai-powered": "^0.3.2"
      }
    }
  }
}
'@ -Encoding ASCII

    & git.exe -C $Root init --quiet
    if ($LASTEXITCODE -ne 0) { throw 'Could not initialize the provider verification fixture repository.' }
    & git.exe -C $Root add -- package.json package-lock.json
    if ($LASTEXITCODE -ne 0) { throw 'Could not stage the provider verification fixture manifests.' }
}

function script:Invoke-PowershellCommandForTest {
    param(
        [Parameter(Mandatory)][string]$Command,
        [hashtable]$Environment = @{}
    )
    $previous = @{}
    $previousErrorActionPreference = $ErrorActionPreference
    foreach ($key in $Environment.Keys) {
        $previous[$key] = [Environment]::GetEnvironmentVariable($key, "Process")
        [Environment]::SetEnvironmentVariable($key, [string]$Environment[$key], "Process")
    }
    try {
        $ErrorActionPreference = "Continue"
        $output = & powershell -NoProfile -ExecutionPolicy Bypass -Command $Command 2>&1
        return [pscustomobject]@{ ExitCode = $LASTEXITCODE; Output = @($output) }
    }
    finally {
        foreach ($key in $Environment.Keys) {
            [Environment]::SetEnvironmentVariable($key, $previous[$key], "Process")
        }
        $ErrorActionPreference = $previousErrorActionPreference
    }
}

function script:Invoke-ProviderVerificationForTest {
    param([Parameter(Mandatory)][string]$Root)
    Push-Location $Root
    $previousErrorActionPreference = $ErrorActionPreference
    try {
        $ErrorActionPreference = "Continue"
        $harnessRoot = Split-Path -Parent $PSScriptRoot
        $output = & node (Join-Path $harnessRoot 'scripts/verify-ai-provider.mjs') 2>&1
        return [pscustomobject]@{ ExitCode = $LASTEXITCODE; Output = @($output) }
    }
    finally {
        $ErrorActionPreference = $previousErrorActionPreference
        Pop-Location
    }
}

function script:Invoke-LauncherBootstrapRelaunchForTest {
    param(
        [Parameter(Mandatory)][string]$ScriptPath,
        [Parameter(Mandatory)][string]$HomeDrive,
        [Parameter(Mandatory)][string]$GitBin,
        [Parameter(Mandatory)][string]$StartProcessLogPath,
        [string[]]$Arguments = @()
    )
    $quotedArgs = @()
    foreach ($arg in $Arguments) {
        $quotedArgs += (ConvertTo-SingleQuotedLiteral $arg)
    }
    $argText = if ($quotedArgs.Count -gt 0) { ' ' + ($quotedArgs -join ' ') } else { '' }
    $command = @"
`$ErrorActionPreference = 'Stop'
function Start-Process {
    param(
        [string]`$FilePath,
        [string[]]`$ArgumentList,
        [switch]`$NoNewWindow,
        [switch]`$PassThru,
        [switch]`$Wait
    )
    Add-Content -LiteralPath $(ConvertTo-SingleQuotedLiteral $StartProcessLogPath) -Value ('FilePath=' + `$FilePath)
    Add-Content -LiteralPath $(ConvertTo-SingleQuotedLiteral $StartProcessLogPath) -Value ('Args=' + (`$ArgumentList -join '|'))
    return [pscustomobject]@{ ExitCode = 0 }
}
& $(ConvertTo-SingleQuotedLiteral $ScriptPath)$argText
"@
    return Invoke-PowershellCommandForTest -Command $command -Environment @{
        HOMEDRIVE = $HomeDrive
        PATH      = "$GitBin;$env:PATH"
    }
}

function script:Get-LaunchGuiXaml {
    $launch = Get-Content -Path $scriptPath -Raw
    $match = [regex]::Match($launch, '(?s)\[xml\]\$xaml = @"\s*(<Window.*?</Window>)\s*"@')
    if (-not $match.Success) { throw "Unable to locate the launcher XAML block." }
    return $match.Groups[1].Value
}

function script:Initialize-TaskFixture {
    param([Parameter(Mandatory)][string]$Policy)
    $root = New-TestRoot "task-$Policy"
    New-Item -ItemType Directory -Path (Join-Path $root 'scripts') -Force | Out-Null
    $script:TaskFixtureRoot = $root
    $script:TaskName = 'Autoresearch-Train'
    $script:TaskPath = '\myTech.Today\'
    $script:ScheduledTaskAuthor = 'myTech.Today (sales@mytech.today)'
    $script:RepoRoot = $root
    $script:CanonicalScript = Join-Path $root 'scripts\launch.ps1'
    $script:Provider = 'ollama'
    $script:Model = 'qwen2.5-coder:latest'
    $script:OllamaHost = 'http://127.0.0.1:11434'
    $script:MaxLoopMinutes = 0
    $script:PerRunTimeoutMinutes = 10
    $script:NoAiEdit = $false
    $script:SchedulerPolicy = $Policy
    $script:ScheduleFrequency = 'Daily'
    $script:ScheduleTime = '18:00'
    return $root
}

function script:Get-AutoresearchFixtureGit {
    param(
        [Parameter(Mandatory)][string]$Root,
        [Parameter(Mandatory)][string[]]$GitArgs
    )
    $output = & git -C $Root @GitArgs 2>&1 | Out-String
    if ($LASTEXITCODE -ne 0) {
        throw "Fixture Git command failed: git $($GitArgs -join ' '): $($output.Trim())"
    }
    return $output.TrimEnd([char[]]@("`r","`n"))
}

function script:Get-AutoresearchFixtureHash {
    param([Parameter(Mandatory)][string]$Path)
    return (Get-FileHash -LiteralPath $Path -Algorithm SHA256).Hash
}

function script:Get-AutoresearchIterationTrainBytes {
    param(
        [Parameter(Mandatory)][psobject]$Fixture,
        [Parameter(Mandatory)][string]$Content
    )

    $expectedPath = Join-Path $Fixture.Container 'expected-train.py'
    try {
        Set-Content -LiteralPath $expectedPath -Value $Content -Encoding UTF8 -NoNewline
        return ,([System.IO.File]::ReadAllBytes($expectedPath))
    } finally {
        if (Test-Path -LiteralPath $expectedPath -PathType Leaf) {
            Remove-Item -LiteralPath $expectedPath -Force
        }
    }
}

function script:New-AutoresearchGitFixture {
    param(
        [Parameter(Mandatory)][string]$Name,
        [switch]$Dirty
    )

    $container = New-TestRoot "iteration-$Name"
    $root = Join-Path $container 'source checkout with spaces'
    New-Item -ItemType Directory -Path $root -Force | Out-Null
    Set-Content -LiteralPath (Join-Path $root '.gitignore') -Value "worktrees/`nignored.sentinel`n" -Encoding ASCII
    Set-Content -LiteralPath (Join-Path $root 'train.py') -Value "print('baseline')" -Encoding ASCII
    Set-Content -LiteralPath (Join-Path $root 'program.md') -Value 'fixture program' -Encoding ASCII
    Set-Content -LiteralPath (Join-Path $root 'staged.sentinel') -Value 'staged baseline' -Encoding ASCII
    Set-Content -LiteralPath (Join-Path $root 'unstaged.sentinel') -Value 'unstaged baseline' -Encoding ASCII
    Set-Content -LiteralPath (Join-Path $root 'committed.sentinel') -Value 'committed baseline' -Encoding ASCII

    & git -C $root init --quiet
    if ($LASTEXITCODE -ne 0) { throw 'Could not initialize the autoresearch iteration fixture.' }
    & git -C $root config core.longpaths true
    if ($LASTEXITCODE -ne 0) { throw 'Could not enable long paths in the autoresearch iteration fixture.' }
    & git -C $root add -- .gitignore train.py program.md staged.sentinel unstaged.sentinel committed.sentinel
    if ($LASTEXITCODE -ne 0) { throw 'Could not stage the autoresearch iteration fixture.' }
    & git -C $root -c user.name=IterationTest -c user.email=iteration@example.invalid commit --quiet -m initial
    if ($LASTEXITCODE -ne 0) { throw 'Could not commit the autoresearch iteration fixture.' }

    $sentinelPaths = @(
        'train.py', 'program.md', 'staged.sentinel', 'unstaged.sentinel', 'committed.sentinel'
    )
    if ($Dirty) {
        Set-Content -LiteralPath (Join-Path $root 'staged.sentinel') -Value 'staged user work' -Encoding ASCII
        & git -C $root add -- staged.sentinel
        if ($LASTEXITCODE -ne 0) { throw 'Could not stage the user sentinel change.' }
        Set-Content -LiteralPath (Join-Path $root 'unstaged.sentinel') -Value 'unstaged user work' -Encoding ASCII
        Set-Content -LiteralPath (Join-Path $root 'untracked.sentinel') -Value 'untracked user work' -Encoding ASCII
        Set-Content -LiteralPath (Join-Path $root 'ignored.sentinel') -Value 'ignored user work' -Encoding ASCII
        New-Item -ItemType Directory -Path (Join-Path $root 'worktrees') -Force | Out-Null
        Set-Content -LiteralPath (Join-Path $root 'worktrees\ignored-user.sentinel') -Value 'ignored worktree parent data' -Encoding ASCII
        $sentinelPaths += @('untracked.sentinel','ignored.sentinel','worktrees\ignored-user.sentinel')
    }

    $status = Get-AutoresearchFixtureGit -Root $root -GitArgs @('status','--porcelain=1','--untracked-files=all')
    $indexRelativePath = Get-AutoresearchFixtureGit -Root $root -GitArgs @('rev-parse','--git-path','index')
    $indexPath = if ([System.IO.Path]::IsPathRooted($indexRelativePath)) {
        $indexRelativePath
    } else {
        Join-Path $root $indexRelativePath
    }
    $hashes = [ordered]@{}
    foreach ($relativePath in $sentinelPaths) {
        $hashes[$relativePath] = Get-AutoresearchFixtureHash -Path (Join-Path $root $relativePath)
    }

    return [pscustomobject]@{
        Container        = $container
        Root             = $root
        ResultsPath      = Join-Path $container 'results.tsv'
        OriginalBranch   = Get-AutoresearchFixtureGit -Root $root -GitArgs @('branch','--show-current')
        OriginalHead     = Get-AutoresearchFixtureGit -Root $root -GitArgs @('rev-parse','HEAD')
        OriginalStatus   = $status
        IndexPath        = [System.IO.Path]::GetFullPath($indexPath)
        OriginalIndexHash = Get-AutoresearchFixtureHash -Path $indexPath
        SentinelHashes   = $hashes
    }
}

function script:Assert-AutoresearchGitFixtureUnchanged {
    param([Parameter(Mandatory)][psobject]$Fixture)

    (Get-AutoresearchFixtureGit -Root $Fixture.Root -GitArgs @('rev-parse','HEAD')) | Should -BeExactly $Fixture.OriginalHead
    (Get-AutoresearchFixtureGit -Root $Fixture.Root -GitArgs @('branch','--show-current')) | Should -BeExactly $Fixture.OriginalBranch
    (Get-AutoresearchFixtureGit -Root $Fixture.Root -GitArgs @('status','--porcelain=1','--untracked-files=all')) | Should -BeExactly $Fixture.OriginalStatus
    (Get-AutoresearchFixtureHash -Path $Fixture.IndexPath) | Should -BeExactly $Fixture.OriginalIndexHash
    foreach ($relativePath in $Fixture.SentinelHashes.Keys) {
        (Get-AutoresearchFixtureHash -Path (Join-Path $Fixture.Root $relativePath)) |
            Should -BeExactly $Fixture.SentinelHashes[$relativePath]
    }
}

function script:New-AutoresearchLoopProcessFixture {
    param([Parameter(Mandatory)][string]$Name)

    $gitFixture = New-AutoresearchGitFixture -Name $Name
    $logDir = Join-Path $gitFixture.Container 'loop logs'
    New-Item -ItemType Directory -Path $logDir -Force | Out-Null
    $resultsPath = Join-Path $gitFixture.Root 'results.tsv'
    $results = "commit`tval_bpb`tmemory_gb`tstatus`tdescription`r`nbase`t0.200000`t1.0`tkeep`tbaseline`r`n"
    [System.IO.File]::WriteAllText($resultsPath, $results, (New-Object System.Text.UTF8Encoding($false)))

    return [pscustomobject]@{
        GitFixture       = $gitFixture
        Root             = $gitFixture.Root
        Container        = $gitFixture.Container
        LogDir           = $logDir
        RunLogPath       = Join-Path $logDir 'run.log'
        ResultsPath      = $resultsPath
        AiCallsPath      = Join-Path $gitFixture.Container 'ai-calls.txt'
        GitMutationsPath = Join-Path $gitFixture.Container 'git-mutations.txt'
        TrainerWritesPath = Join-Path $gitFixture.Container 'trainer-writes.txt'
    }
}

function script:Get-AutoresearchLoopWorkerPaths {
    param(
        [Parameter(Mandatory)][psobject]$Fixture,
        [Parameter(Mandatory)][string]$RunId
    )

    return [pscustomobject]@{
        LaunchScriptPath = Join-Path (Split-Path -Parent $PSScriptRoot) 'scripts\launch.ps1'
        RepoRootPath     = $Fixture.Root
        LogDirPath       = $Fixture.LogDir
        RunId            = $RunId
        AiCallsPath      = $Fixture.AiCallsPath
        GitMutationsPath = $Fixture.GitMutationsPath
        TrainerWritesPath = $Fixture.TrainerWritesPath
        ResultsPath      = $Fixture.ResultsPath
        ReadyPath        = Join-Path $Fixture.Container "$RunId.ready"
        ReleasePath      = Join-Path $Fixture.Container "$RunId.release"
        TrainerReadyPath = Join-Path $Fixture.Container "$RunId.trainer-ready"
        StdOutPath       = Join-Path $Fixture.Container "$RunId.stdout.txt"
        StdErrPath       = Join-Path $Fixture.Container "$RunId.stderr.txt"
        OutputCaptured   = $false
    }
}

function script:Start-AutoresearchLoopWorker {
    param(
        [Parameter(Mandatory)][psobject]$Paths,
        [ValidateSet('RunLoop', 'RunNow', 'Abandon')][string]$Mode = 'RunLoop'
    )

    $workerPath = Join-Path $PSScriptRoot 'fixtures\autoresearch-loop-worker.ps1'
    $arguments = @(
        '-NoProfile',
        '-ExecutionPolicy', 'Bypass',
        '-File', ('"{0}"' -f $workerPath),
        '-Mode', $Mode,
        '-LaunchScriptPath', ('"{0}"' -f $Paths.LaunchScriptPath),
        '-RepoRootPath', ('"{0}"' -f $Paths.RepoRootPath),
        '-LogDirPath', ('"{0}"' -f $Paths.LogDirPath),
        '-RunId', $Paths.RunId,
        '-AiCallsPath', ('"{0}"' -f $Paths.AiCallsPath),
        '-GitMutationsPath', ('"{0}"' -f $Paths.GitMutationsPath),
        '-TrainerWritesPath', ('"{0}"' -f $Paths.TrainerWritesPath),
        '-ResultsPath', ('"{0}"' -f $Paths.ResultsPath),
        '-ReadyPath', ('"{0}"' -f $Paths.ReadyPath),
        '-ReleasePath', ('"{0}"' -f $Paths.ReleasePath)
    )

    $startInfo = New-Object System.Diagnostics.ProcessStartInfo
    $startInfo.FileName = Get-PwshExePath
    $startInfo.Arguments = $arguments -join ' '
    $startInfo.UseShellExecute = $false
    $startInfo.CreateNoWindow = $true
    $startInfo.WindowStyle = [System.Diagnostics.ProcessWindowStyle]::Hidden
    $startInfo.RedirectStandardOutput = $true
    $startInfo.RedirectStandardError = $true

    $process = New-Object System.Diagnostics.Process
    $process.StartInfo = $startInfo
    if (-not $process.Start()) {
        throw "Could not start loop worker '$($Paths.RunId)'."
    }
    return $process
}

function script:Save-AutoresearchLoopWorkerOutput {
    param(
        [Parameter(Mandatory)][System.Diagnostics.Process]$Process,
        [Parameter(Mandatory)][psobject]$Paths
    )

    if ($Paths.OutputCaptured -or -not $Process.HasExited) { return }
    $Process.WaitForExit()
    [System.IO.File]::WriteAllText($Paths.StdOutPath, $Process.StandardOutput.ReadToEnd())
    [System.IO.File]::WriteAllText($Paths.StdErrPath, $Process.StandardError.ReadToEnd())
    $Paths.OutputCaptured = $true
}

function script:Assert-AutoresearchWorkloadContention {
    param(
        [Parameter(Mandatory)][ValidateSet('RunLoop', 'RunNow')][string]$OwnerMode,
        [Parameter(Mandatory)][ValidateSet('RunLoop', 'RunNow')][string]$ContenderMode,
        [Parameter(Mandatory)][string]$Name
    )

    $fixture = New-AutoresearchLoopProcessFixture -Name $Name
    $script:LoopLockFixtures += $fixture.GitFixture
    $ownerPaths = Get-AutoresearchLoopWorkerPaths -Fixture $fixture -RunId 'owner'
    $owner = Start-AutoresearchLoopWorker -Paths $ownerPaths -Mode $OwnerMode
    $script:LoopLockWorkers += $owner
    $script:LoopLockWorkerRecords += [pscustomobject]@{ Paths = $ownerPaths }
    Wait-AutoresearchLoopWorkerReady -Process $owner -Paths $ownerPaths

    $ownerPid = [int]((Get-Content -LiteralPath $ownerPaths.ReadyPath -Raw) -split '\|')[1]
    $identity = Get-AutoresearchLoopLockIdentity -RepoRootPath $fixture.Root
    $logHashBeforeContender = Get-AutoresearchFixtureHash -Path $fixture.RunLogPath
    $resultsHashBeforeContender = Get-AutoresearchFixtureHash -Path $fixture.ResultsPath
    $contenderPaths = Get-AutoresearchLoopWorkerPaths -Fixture $fixture -RunId 'contender'
    $contender = Start-AutoresearchLoopWorker -Paths $contenderPaths -Mode $ContenderMode
    $script:LoopLockWorkers += $contender
    $script:LoopLockWorkerRecords += [pscustomobject]@{ Paths = $contenderPaths }

    $contentionDeadline = [DateTime]::UtcNow.AddSeconds(15)
    while ([DateTime]::UtcNow -lt $contentionDeadline) {
        if ($contender.WaitForExit(50)) { break }
        if ((Test-Path -LiteralPath $contenderPaths.TrainerReadyPath -PathType Leaf) -or
            (Test-Path -LiteralPath $contenderPaths.ReadyPath -PathType Leaf)) {
            throw "Contender $ContenderMode started its fake trainer while $OwnerMode owned the repository lock."
        }
    }
    if (-not $contender.WaitForExit(50)) {
        $trainerStarted = Test-Path -LiteralPath $contenderPaths.TrainerReadyPath -PathType Leaf
        $stdout = if (Test-Path -LiteralPath $contenderPaths.StdOutPath) { Get-Content -LiteralPath $contenderPaths.StdOutPath -Raw } else { '' }
        $stderr = if (Test-Path -LiteralPath $contenderPaths.StdErrPath) { Get-Content -LiteralPath $contenderPaths.StdErrPath -Raw } else { '' }
        throw "Contender $ContenderMode did not report busy before the deadline; fakeTrainerStarted=$trainerStarted stdout=$stdout stderr=$stderr"
    }
    $contender.Refresh()
    $contender.HasExited | Should -BeTrue
    $contender.ExitCode | Should -Be 2
    Save-AutoresearchLoopWorkerOutput -Process $contender -Paths $contenderPaths
    $contenderOutput = Get-Content -LiteralPath $contenderPaths.StdOutPath -Raw
    $contenderLabel = if ($ContenderMode -eq 'RunLoop') { 'loop' } else { 'RunNow' }
    $contenderOutput | Should -Match "Autoresearch $contenderLabel busy"
    $contenderOutput | Should -Match $OwnerMode
    $contenderOutput | Should -Match "PID $ownerPid"

    $ownerRecord = Read-AutoresearchLoopLockOwner -Path $identity.OwnerPath
    $ownerRecord.ProcessId | Should -Be $ownerPid
    $ownerRecord.Workload | Should -BeExactly $OwnerMode
    $ownerRecord.RepositoryRoot | Should -BeExactly $fixture.Root
    [long]$ownerRecord.ProcessStartTimeUtcTicks | Should -BeGreaterThan 0
    (Get-AutoresearchFixtureHash -Path $fixture.RunLogPath) | Should -BeExactly $logHashBeforeContender
    (Get-AutoresearchFixtureHash -Path $fixture.ResultsPath) | Should -BeExactly $resultsHashBeforeContender
    @([System.IO.File]::ReadAllLines($fixture.TrainerWritesPath)).Count | Should -Be 1
    $owner.HasExited | Should -BeFalse

    [System.IO.File]::WriteAllText($ownerPaths.ReleasePath, 'release')
    (Wait-AutoresearchLoopWorkerExit -Process $owner -Paths $ownerPaths) | Should -Be 0
    $ownerOutput = Get-Content -LiteralPath $ownerPaths.StdOutPath -Raw
    $ownerStatusMarker = if ($OwnerMode -eq 'RunLoop') { 'LOOP_RESULT=0' } else { 'RUNNOW_RESULT=0' }
    $ownerOutput | Should -Match $ownerStatusMarker

    $trainerWrites = @([System.IO.File]::ReadAllLines($fixture.TrainerWritesPath))
    $trainerWrites.Count | Should -Be 1
    $trainerWrites[0] | Should -Match '^owner\|'
    $resultRows = [System.IO.File]::ReadAllLines($fixture.ResultsPath)
    $resultRows.Count | Should -Be 3
    ($resultRows[2] -split "`t")[0] | Should -BeExactly 'owner'
    $runLogRecords = @([System.IO.File]::ReadAllLines($fixture.RunLogPath) | ForEach-Object { $_ | ConvertFrom-Json -ErrorAction Stop })
    @($runLogRecords | Select-Object -ExpandProperty ownerId -Unique) | Should -Be @('owner')
    $gitMutations = @(
        if (Test-Path -LiteralPath $fixture.GitMutationsPath -PathType Leaf) {
            [System.IO.File]::ReadAllLines($fixture.GitMutationsPath)
        }
    )
    if ($OwnerMode -eq 'RunLoop') {
        $gitMutations.Count | Should -Be 1
    } else {
        $gitMutations.Count | Should -Be 0
    }
}

function script:Wait-AutoresearchLoopWorkerReady {
    param(
        [Parameter(Mandatory)][System.Diagnostics.Process]$Process,
        [Parameter(Mandatory)][psobject]$Paths,
        [int]$TimeoutSeconds = 30
    )

    $deadline = [DateTime]::UtcNow.AddSeconds($TimeoutSeconds)
    while ([DateTime]::UtcNow -lt $deadline) {
        if (Test-Path -LiteralPath $Paths.ReadyPath -PathType Leaf) { return }
        if ($Process.HasExited) {
            Save-AutoresearchLoopWorkerOutput -Process $Process -Paths $Paths
            $stdout = if (Test-Path -LiteralPath $Paths.StdOutPath) { Get-Content -LiteralPath $Paths.StdOutPath -Raw } else { '' }
            $stderr = if (Test-Path -LiteralPath $Paths.StdErrPath) { Get-Content -LiteralPath $Paths.StdErrPath -Raw } else { '' }
            throw "Loop worker $($Paths.RunId) exited before reaching its barrier (exit $($Process.ExitCode)). stdout: $stdout stderr: $stderr"
        }
        Start-Sleep -Milliseconds 50
    }
    throw "Loop worker $($Paths.RunId) did not reach its barrier within $TimeoutSeconds seconds."
}

function script:Wait-AutoresearchLoopWorkerExit {
    param(
        [Parameter(Mandatory)][System.Diagnostics.Process]$Process,
        [Parameter(Mandatory)][psobject]$Paths,
        [int]$TimeoutMilliseconds = 30000
    )

    if (-not $Process.WaitForExit($TimeoutMilliseconds)) {
        throw "Loop worker $($Paths.RunId) did not exit within $TimeoutMilliseconds milliseconds."
    }
    Save-AutoresearchLoopWorkerOutput -Process $Process -Paths $Paths
    $Process.Refresh()
    return $Process.ExitCode
}

function script:New-AiPoweredEditMockFixture {
    param([Parameter(Mandatory)][string]$Name)

    $root = New-TestRoot $Name
    $repoRoot = Join-Path $root 'repo'
    $bin = Join-Path $root 'mock cli bin'
    $tempRoot = Join-Path $root 'prompt temp'
    foreach ($path in @($repoRoot, $bin, $tempRoot)) {
        New-Item -ItemType Directory -Path $path -Force | Out-Null
    }

    $utf8 = New-Object System.Text.UTF8Encoding($false)
    $mockCliPath = Join-Path $bin 'mock-ai-powered.js'
    $mockCli = @'
const fs = require("fs");
const chunks = [];

function quoteWindowsArgument(value) {
  let result = '"';
  let backslashes = 0;
  for (const character of value) {
    if (character === "\\") {
      backslashes += 1;
    } else if (character === '"') {
      result += "\\".repeat(backslashes * 2 + 1) + '"';
      backslashes = 0;
    } else {
      result += "\\".repeat(backslashes) + character;
      backslashes = 0;
    }
  }
  return result + "\\".repeat(backslashes * 2) + '"';
}

process.stdin.on("data", chunk => chunks.push(chunk));
process.stdin.on("end", () => {
  const rawPrompt = Buffer.concat(chunks).toString("utf8");
  const args = process.argv.slice(2);
  const commandLine = process.argv.map(quoteWindowsArgument).join(" ");
  const argvLength = args.reduce((total, value) => total + value.length, 0) +
    Math.max(0, args.length - 1);
  const mode = process.env.AUTORESEARCH_AI_EDIT_MOCK_MODE || "success";
  const providerKeys = {
    OPENAI_API_KEY: process.env.OPENAI_API_KEY || null,
    ANTHROPIC_API_KEY: process.env.ANTHROPIC_API_KEY || null,
    AZURE_OPENAI_API_KEY: process.env.AZURE_OPENAI_API_KEY || null
  };
  const capture = {
    prompt: rawPrompt.trim(),
    rawPromptLength: rawPrompt.length,
    args,
    argvLength,
    commandLineLength: commandLine.length,
    mode,
    providerKeys,
    provider: process.env.AI_PROVIDER || null,
    model: process.env.AI_POWERED_MODEL || process.env.AI_MODEL || null,
    ollamaHost: process.env.OLLAMA_HOST || null,
    azureEndpoint: process.env.AZURE_OPENAI_ENDPOINT || null,
    azureDeployment: process.env.AZURE_OPENAI_DEPLOYMENT || null
  };
  fs.writeFileSync(process.env.AUTORESEARCH_AI_EDIT_MOCK_CAPTURE, JSON.stringify(capture));

  if (mode === "failure") {
    process.stderr.write("mock CLI failure\n");
    process.exitCode = 23;
    return;
  }
  if (mode === "empty") return;

  const fence = String.fromCharCode(96).repeat(3);
  const responsePath = process.env.AUTORESEARCH_AI_EDIT_MOCK_RESPONSE_FILE;
  const trainSource = responsePath ? fs.readFileSync(responsePath, "utf8") : "print('mock edit')";
  process.stdout.write(
    "DESCRIPTION: mock experiment\n" +
    fence + "python\n" + trainSource + "\n" +
    fence + "\n"
  );
});
'@
    [System.IO.File]::WriteAllText($mockCliPath, $mockCli, $utf8)

    $shimPath = Join-Path $bin 'ai-powered.ps1'
    $shim = @'
if ($MyInvocation.ExpectingInput) {
    $input | & node.exe $env:AUTORESEARCH_AI_EDIT_MOCK_SCRIPT @args
} else {
    & node.exe $env:AUTORESEARCH_AI_EDIT_MOCK_SCRIPT @args
}
'@
    [System.IO.File]::WriteAllText($shimPath, $shim, $utf8)

    return [pscustomobject]@{
        Root        = $root
        RepoRoot    = $repoRoot
        Bin         = $bin
        TempRoot    = $tempRoot
        MockCliPath = $mockCliPath
        CapturePath = Join-Path $root 'mock-capture.json'
        ResponsePath = Join-Path $root 'mock-response.py'
    }
}

function script:Get-AiPoweredEditExpectedPrompt {
    param([Parameter(Mandatory)][psobject]$Fixture)

    $program = [System.IO.File]::ReadAllText((Join-Path $Fixture.RepoRoot 'program.md'), [System.Text.Encoding]::UTF8)
    $train = [System.IO.File]::ReadAllText((Join-Path $Fixture.RepoRoot 'train.py'), [System.Text.Encoding]::UTF8)
    $resultsPath = Join-Path $Fixture.RepoRoot 'results.tsv'
    $results = if (Test-Path -LiteralPath $resultsPath) {
        ((Get-Content -LiteralPath $resultsPath -Encoding UTF8) | Select-Object -Last 20) -join ([char]10)
    } else {
        ''
    }
    $openingFence = ([string]::new([char]96, 3) + 'python')
    $fence = [string]::new([char]96, 3)

    return @"
PROGRAM:
$program

RECENT RESULTS (tail of results.tsv):
$results

CURRENT train.py:
$openingFence
$train
$fence

Propose ONE small experimental change to train.py and return the complete new file.
"@
}

function script:Get-AiPoweredEditMockCapture {
    param([Parameter(Mandatory)][psobject]$Fixture)
    if (-not (Test-Path -LiteralPath $Fixture.CapturePath -PathType Leaf)) {
        throw 'The local ai-powered mock did not capture its input.'
    }
    return [System.IO.File]::ReadAllText($Fixture.CapturePath, [System.Text.Encoding]::UTF8) | ConvertFrom-Json
}

function script:Assert-AiPoweredEditPromptReceived {
    param(
        [Parameter(Mandatory)][psobject]$Capture,
        [Parameter(Mandatory)][string]$ExpectedPrompt
    )

    if ($Capture.prompt -cne $ExpectedPrompt) {
        throw "Mock prompt mismatch: expected $($ExpectedPrompt.Length) characters, received $($Capture.prompt.Length)."
    }
    $Capture.prompt.Length | Should -Be $ExpectedPrompt.Length
    $Capture.argvLength | Should -BeLessThan 32767
    $Capture.commandLineLength | Should -BeLessThan 32767
}

Describe 'Pester command scope' {
    It 'resolves the required utility and security commands for tests and fixtures' {
        foreach ($name in @('Get-FileHash', 'Get-Acl', 'Set-Acl')) {
            (Get-Command -Name $name -ErrorAction Stop).Name | Should -Be $name
        }

        $fixturePath = Join-Path $TestDrive 'issue14-hash-fixture.txt'
        Set-Content -LiteralPath $fixturePath -Value 'synthetic cmdlet-scope fixture' -Encoding ASCII

        (Get-AutoresearchFixtureHash -Path $fixturePath) | Should -Match '^[A-Fa-f0-9]{64}$'
    }
}

Describe 'Invoke-AiPoweredEdit prompt transport' {
    BeforeEach {
        $script:AiPoweredEditFixture = New-AiPoweredEditMockFixture 'ai-edit-prompt-transport'
        $script:AiPoweredEditSavedEnvironment = @{}
        foreach ($name in @(
            'PATH',
            'TEMP',
            'TMP',
            'AUTORESEARCH_AI_EDIT_MOCK_SCRIPT',
            'AUTORESEARCH_AI_EDIT_MOCK_CAPTURE',
            'AUTORESEARCH_AI_EDIT_MOCK_MODE',
            'AUTORESEARCH_AI_EDIT_MOCK_RESPONSE_FILE',
            'OPENAI_API_KEY',
            'ANTHROPIC_API_KEY',
            'AZURE_OPENAI_API_KEY'
        )) {
            $script:AiPoweredEditSavedEnvironment[$name] = [Environment]::GetEnvironmentVariable($name, 'Process')
        }

        $env:PATH = $script:AiPoweredEditFixture.Bin + ';' + $env:PATH
        $env:TEMP = $script:AiPoweredEditFixture.TempRoot
        $env:TMP = $script:AiPoweredEditFixture.TempRoot
        $env:AUTORESEARCH_AI_EDIT_MOCK_SCRIPT = $script:AiPoweredEditFixture.MockCliPath
        $env:AUTORESEARCH_AI_EDIT_MOCK_CAPTURE = $script:AiPoweredEditFixture.CapturePath
        $env:AUTORESEARCH_AI_EDIT_MOCK_MODE = 'success'
        [Environment]::SetEnvironmentVariable('AUTORESEARCH_AI_EDIT_MOCK_RESPONSE_FILE', $null, 'Process')

        $utf8 = New-Object System.Text.UTF8Encoding($false)
        $programText = 'Keep all program instructions. Unicode: ' + [char]0x0394 + '.'
        [System.IO.File]::WriteAllText((Join-Path $script:AiPoweredEditFixture.RepoRoot 'program.md'), $programText, $utf8)
        [System.IO.File]::WriteAllText((Join-Path $script:AiPoweredEditFixture.RepoRoot 'train.py'), "print('baseline')", $utf8)
        $tab = [char]9
        $lineFeed = [char]10
        $results = 'commit' + $tab + 'val_bpb' + $tab + 'memory_gb' + $tab + 'status' + $tab + 'description' + $lineFeed +
            'base' + $tab + '0.200000' + $tab + '1.0' + $tab + 'keep' + $tab + 'baseline' + $lineFeed
        [System.IO.File]::WriteAllText((Join-Path $script:AiPoweredEditFixture.RepoRoot 'results.tsv'), $results, $utf8)
        Mock Write-Json {}
    }

    AfterEach {
        foreach ($name in $script:AiPoweredEditSavedEnvironment.Keys) {
            [Environment]::SetEnvironmentVariable($name, $script:AiPoweredEditSavedEnvironment[$name], 'Process')
        }
        if (Test-Path -LiteralPath $script:AiPoweredEditFixture.Root) {
            Remove-Item -LiteralPath $script:AiPoweredEditFixture.Root -Recurse -Force -ErrorAction SilentlyContinue
        }
    }

    It 'keeps short input behavior and sends the complete oversized prompt through stdin' {
        $system = 'You are an autonomous ML research agent. Reply with exactly one short one-line description starting with DESCRIPTION:, then one fenced python code block containing the complete new contents of train.py. No other text.'

        $shortExpected = Get-AiPoweredEditExpectedPrompt -Fixture $script:AiPoweredEditFixture
        $shortResult = Invoke-AiPoweredEdit -RepoRootPath $script:AiPoweredEditFixture.RepoRoot
        $shortCapture = Get-AiPoweredEditMockCapture -Fixture $script:AiPoweredEditFixture
        Assert-AiPoweredEditPromptReceived -Capture $shortCapture -ExpectedPrompt $shortExpected
        $shortResult.Description | Should -BeExactly 'mock experiment'
        $shortResult.NewContent | Should -BeExactly "print('mock edit')"
        $shortCapture.args | Should -Contain 'text'
        $shortCapture.args | Should -Contain '--quiet'
        $shortCapture.args | Should -Contain '--system'
        $shortCapture.args | Should -Contain $system
        @(Get-ChildItem -LiteralPath $script:AiPoweredEditFixture.TempRoot -File).Count | Should -Be 0

        $sentinel = 'TRAIN_TAIL_SENTINEL_ISSUE_03'
        $longTrain = [string]::new([char]'x', 90000) + [Environment]::NewLine + $sentinel
        [System.IO.File]::WriteAllText(
            (Join-Path $script:AiPoweredEditFixture.RepoRoot 'train.py'),
            $longTrain,
            (New-Object System.Text.UTF8Encoding($false))
        )
        $fullExpected = Get-AiPoweredEditExpectedPrompt -Fixture $script:AiPoweredEditFixture
        $fullExpected.Length | Should -BeGreaterThan 90000

        $fullResult = Invoke-AiPoweredEdit -RepoRootPath $script:AiPoweredEditFixture.RepoRoot
        $fullCapture = Get-AiPoweredEditMockCapture -Fixture $script:AiPoweredEditFixture
        Assert-AiPoweredEditPromptReceived -Capture $fullCapture -ExpectedPrompt $fullExpected
        $fullCapture.prompt.Substring($fullCapture.prompt.Length - 256) | Should -Match ([regex]::Escape($sentinel))
        ($fullCapture.args -join ' ') | Should -Not -Match ([regex]::Escape($sentinel))
        $fullResult.Description | Should -BeExactly 'mock experiment'
        $fullResult.NewContent | Should -BeExactly "print('mock edit')"
        @(Get-ChildItem -LiteralPath $script:AiPoweredEditFixture.TempRoot -File).Count | Should -Be 0
    }

    It 'cleans the temporary prompt and skips an empty CLI response without changing train.py' {
        $env:AUTORESEARCH_AI_EDIT_MOCK_MODE = 'empty'
        $trainPath = Join-Path $script:AiPoweredEditFixture.RepoRoot 'train.py'
        $before = [System.IO.File]::ReadAllText($trainPath, [System.Text.Encoding]::UTF8)

        $result = Invoke-AiPoweredEdit -RepoRootPath $script:AiPoweredEditFixture.RepoRoot

        $result | Should -BeNullOrEmpty
        [System.IO.File]::ReadAllText($trainPath, [System.Text.Encoding]::UTF8) | Should -BeExactly $before
        (Get-AiPoweredEditMockCapture -Fixture $script:AiPoweredEditFixture).mode | Should -BeExactly 'empty'
        @(Get-ChildItem -LiteralPath $script:AiPoweredEditFixture.TempRoot -File).Count | Should -Be 0
    }

    It 'cleans the temporary prompt and preserves train.py when the CLI exits nonzero' {
        $env:AUTORESEARCH_AI_EDIT_MOCK_MODE = 'failure'
        $trainPath = Join-Path $script:AiPoweredEditFixture.RepoRoot 'train.py'
        $before = [System.IO.File]::ReadAllText($trainPath, [System.Text.Encoding]::UTF8)

        $result = Invoke-AiPoweredEdit -RepoRootPath $script:AiPoweredEditFixture.RepoRoot

        $result | Should -BeNullOrEmpty
        [System.IO.File]::ReadAllText($trainPath, [System.Text.Encoding]::UTF8) | Should -BeExactly $before
        (Get-AiPoweredEditMockCapture -Fixture $script:AiPoweredEditFixture).mode | Should -BeExactly 'failure'
        @(Get-ChildItem -LiteralPath $script:AiPoweredEditFixture.TempRoot -File).Count | Should -Be 0
    }
}

Describe 'Invoke-AiPoweredEdit provider disclosure' {
    BeforeEach {
        $script:AiDisclosurePreviousState = Get-LaunchFixtureState
        $script:AiDisclosurePreviousNoGui = $NoGui
        $script:AiDisclosureFixture = New-AiPoweredEditMockFixture 'ai-edit-provider-disclosure'
        $script:AiDisclosureSavedEnvironment = @{}
        foreach ($name in @(
            'PATH', 'TEMP', 'TMP',
            'AUTORESEARCH_AI_EDIT_MOCK_SCRIPT',
            'AUTORESEARCH_AI_EDIT_MOCK_CAPTURE',
            'AUTORESEARCH_AI_EDIT_MOCK_MODE',
            'AUTORESEARCH_AI_EDIT_MOCK_RESPONSE_FILE',
            'OPENAI_API_KEY', 'ANTHROPIC_API_KEY', 'AZURE_OPENAI_API_KEY',
            'AI_PROVIDER', 'AI_POWERED_MODEL', 'AI_MODEL', 'OLLAMA_HOST',
            'AZURE_OPENAI_ENDPOINT', 'AZURE_OPENAI_DEPLOYMENT'
        )) {
            $script:AiDisclosureSavedEnvironment[$name] = [Environment]::GetEnvironmentVariable($name, 'Process')
        }

        $env:PATH = $script:AiDisclosureFixture.Bin + ';' + $env:PATH
        $env:TEMP = $script:AiDisclosureFixture.TempRoot
        $env:TMP = $script:AiDisclosureFixture.TempRoot
        $env:AUTORESEARCH_AI_EDIT_MOCK_SCRIPT = $script:AiDisclosureFixture.MockCliPath
        $env:AUTORESEARCH_AI_EDIT_MOCK_CAPTURE = $script:AiDisclosureFixture.CapturePath
        $env:AUTORESEARCH_AI_EDIT_MOCK_MODE = 'failure'
        $env:AUTORESEARCH_AI_EDIT_MOCK_RESPONSE_FILE = $script:AiDisclosureFixture.ResponsePath
        foreach ($name in @('OPENAI_API_KEY', 'ANTHROPIC_API_KEY', 'AZURE_OPENAI_API_KEY')) {
            [Environment]::SetEnvironmentVariable($name, $null, 'Process')
        }

        $script:Provider = 'openai'
        $script:ApiKey = $null
        $script:ProviderApiKeyForAi = 'ISSUE05_SYNTHETIC_API_KEY'
        $script:Model = 'issue-05-mock-model'
        $script:OllamaHost = 'http://127.0.0.1:11434'
        $script:NoGui = $true
        $script:AiPromptDisclosureCapture = $null
        $script:AiDisclosureApproval = $true
        $script:AiDisclosurePresentationFails = $false
        $script:AiDisclosureLogRecords = @()

        $utf8 = New-Object System.Text.UTF8Encoding($false)
        [System.IO.File]::WriteAllText(
            (Join-Path $script:AiDisclosureFixture.RepoRoot 'program.md'),
            'ISSUE05_PROGRAM_MARKER', $utf8
        )
        [System.IO.File]::WriteAllText(
            (Join-Path $script:AiDisclosureFixture.RepoRoot 'train.py'),
            "print('ISSUE05_TRAIN_MARKER')", $utf8
        )
        $results = 'commit' + [char]9 + 'val_bpb' + [char]9 + 'status' + [char]9 + 'description' + [char]10 +
            'ISSUE05_RESULT_MARKER' + [char]9 + '0.123000' + [char]9 + 'keep' + [char]9 + 'synthetic run'
        [System.IO.File]::WriteAllText((Join-Path $script:AiDisclosureFixture.RepoRoot 'results.tsv'), $results, $utf8)
        [System.IO.File]::WriteAllText(
            (Join-Path $script:AiDisclosureFixture.RepoRoot '.env'),
            'OPENAI_API_KEY=ISSUE05_UNRELATED_SECRET_MARKER', $utf8
        )
        [System.IO.File]::WriteAllText(
            (Join-Path $script:AiDisclosureFixture.RepoRoot 'unrelated.md'),
            'ISSUE05_UNRELATED_FILE_MARKER', $utf8
        )

        Mock Show-AiPromptDisclosure {
            if ($script:AiDisclosurePresentationFails) {
                throw 'synthetic display failure ISSUE05_SYNTHETIC_API_KEY'
            }
            $script:AiPromptDisclosureCapture = $Disclosure
            return [bool]$script:AiDisclosureApproval
        }
        Mock Write-Json {
            $script:AiDisclosureLogRecords += [pscustomobject]@{
                Level = $Level
                Message = $Message
                Extra = $Extra
            }
        }
    }

    AfterEach {
        Set-LaunchFixtureState -State $script:AiDisclosurePreviousState
        $script:NoGui = $script:AiDisclosurePreviousNoGui
        foreach ($name in $script:AiDisclosureSavedEnvironment.Keys) {
            [Environment]::SetEnvironmentVariable($name, $script:AiDisclosureSavedEnvironment[$name], 'Process')
        }
        if (Test-Path -LiteralPath $script:AiDisclosureFixture.Root) {
            Remove-Item -LiteralPath $script:AiDisclosureFixture.Root -Recurse -Force -ErrorAction SilentlyContinue
        }
    }

    It 'shows the same files and results excerpt as the captured payload without logging prompt or credential text' {
        $edit = Invoke-AiPoweredEdit -RepoRootPath $script:AiDisclosureFixture.RepoRoot
        $edit | Should -BeNullOrEmpty

        $capture = Get-AiPoweredEditMockCapture -Fixture $script:AiDisclosureFixture
        $expectedPrompt = Get-AiPoweredEditExpectedPrompt -Fixture $script:AiDisclosureFixture
        Assert-AiPoweredEditPromptReceived -Capture $capture -ExpectedPrompt $expectedPrompt
        $script:AiPromptDisclosureCapture.ProviderName | Should -BeExactly 'OpenAI'
        $script:AiPromptDisclosureCapture.SourceFiles | Should -Be @('program.md', 'train.py')
        $script:AiPromptDisclosureCapture.ResultsFile | Should -BeExactly 'results.tsv'
        $script:AiPromptDisclosureCapture.ResultsExcerpt | Should -BeExactly (
            'commit' + [char]9 + 'val_bpb' + [char]9 + 'status' + [char]9 + 'description' + [char]10 +
            'ISSUE05_RESULT_MARKER' + [char]9 + '0.123000' + [char]9 + 'keep' + [char]9 + 'synthetic run'
        )
        $capture.prompt | Should -Match ([regex]::Escape($script:AiPromptDisclosureCapture.ResultsExcerpt))
        $capture.prompt | Should -Match 'ISSUE05_PROGRAM_MARKER'
        $capture.prompt | Should -Match 'ISSUE05_TRAIN_MARKER'
        $capture.prompt | Should -Not -Match 'ISSUE05_UNRELATED_SECRET_MARKER|ISSUE05_UNRELATED_FILE_MARKER'
        $capture.providerKeys.OPENAI_API_KEY | Should -BeExactly 'ISSUE05_SYNTHETIC_API_KEY'

        $visibleSummary = @(
            $script:AiPromptDisclosureCapture.ScopeText
            $script:AiPromptDisclosureCapture.SourceFiles
            $script:AiPromptDisclosureCapture.ResultsFile
            $script:AiPromptDisclosureCapture.ResultsExcerpt
        ) -join "`n"
        $visibleSummary | Should -Match 'OpenAI'
        $visibleSummary | Should -Match 'ISSUE05_RESULT_MARKER'
        $visibleSummary | Should -Not -Match 'ISSUE05_TRAIN_MARKER|ISSUE05_SYNTHETIC_API_KEY|ISSUE05_UNRELATED_SECRET_MARKER'
        $script:AiPromptDisclosureCapture.PSObject.Properties['PromptText'] | Should -BeNullOrEmpty

        $logText = $script:AiDisclosureLogRecords | ConvertTo-Json -Depth 8
        $logText | Should -Not -Match ([regex]::Escape($capture.prompt))
        $logText | Should -Not -Match 'ISSUE05_SYNTHETIC_API_KEY|ISSUE05_UNRELATED_SECRET_MARKER'
        Should -Invoke Show-AiPromptDisclosure -Times 1 -Exactly -Scope It
    }

    It 'cancels before the mock provider call and leaves prompt inputs byte-identical' {
        $script:AiDisclosureApproval = $false
        $paths = @(
            (Join-Path $script:AiDisclosureFixture.RepoRoot 'program.md'),
            (Join-Path $script:AiDisclosureFixture.RepoRoot 'train.py'),
            (Join-Path $script:AiDisclosureFixture.RepoRoot 'results.tsv')
        )
        $before = @{}
        foreach ($path in $paths) {
            $before[$path] = [Convert]::ToBase64String([System.IO.File]::ReadAllBytes($path))
        }

        $result = Invoke-AiPoweredEdit -RepoRootPath $script:AiDisclosureFixture.RepoRoot

        $result.DisclosureCancelled | Should -BeTrue
        Test-Path -LiteralPath $script:AiDisclosureFixture.CapturePath | Should -BeFalse
        foreach ($path in $paths) {
            [Convert]::ToBase64String([System.IO.File]::ReadAllBytes($path)) | Should -BeExactly $before[$path]
        }
        @(Get-ChildItem -LiteralPath $script:AiDisclosureFixture.TempRoot -File).Count | Should -Be 0
        $logText = $script:AiDisclosureLogRecords | ConvertTo-Json -Depth 8
        $logText | Should -Not -Match 'ISSUE05_PROGRAM_MARKER|ISSUE05_TRAIN_MARKER|ISSUE05_SYNTHETIC_API_KEY'
        Should -Invoke Show-AiPromptDisclosure -Times 1 -Exactly -Scope It
    }

    It 'fails closed with a safe tagged error when the provider preview cannot be presented' {
        $script:AiDisclosurePresentationFails = $true
        $paths = @(
            (Join-Path $script:AiDisclosureFixture.RepoRoot 'program.md'),
            (Join-Path $script:AiDisclosureFixture.RepoRoot 'train.py'),
            (Join-Path $script:AiDisclosureFixture.RepoRoot 'results.tsv')
        )
        $before = @{}
        foreach ($path in $paths) {
            $before[$path] = [Convert]::ToBase64String([System.IO.File]::ReadAllBytes($path))
        }

        $failure = $null
        try {
            Invoke-AiPoweredEdit -RepoRootPath $script:AiDisclosureFixture.RepoRoot | Out-Null
        } catch {
            $failure = $_.Exception
        }

        $failure | Should -Not -BeNullOrEmpty
        $failure.Message | Should -Match 'Could not show the provider data preview'
        $failure.Message | Should -Not -Match 'synthetic display failure|ISSUE05_SYNTHETIC_API_KEY'
        $failure.Data.Contains('AutoresearchAiPromptDisclosureFailure') | Should -BeTrue
        Test-Path -LiteralPath $script:AiDisclosureFixture.CapturePath | Should -BeFalse
        foreach ($path in $paths) {
            [Convert]::ToBase64String([System.IO.File]::ReadAllBytes($path)) | Should -BeExactly $before[$path]
        }
        @(Get-ChildItem -LiteralPath $script:AiDisclosureFixture.TempRoot -File).Count | Should -Be 0
        $logText = $script:AiDisclosureLogRecords | ConvertTo-Json -Depth 8
        $logText | Should -Match 'retry from an interactive GUI or console'
        $logText | Should -Not -Match 'ISSUE05_PROGRAM_MARKER|ISSUE05_TRAIN_MARKER|ISSUE05_SYNTHETIC_API_KEY'
    }

    It 'fails closed before provider approval when the prompt summary cannot be prepared' {
        Mock New-AiPoweredEditPromptData { throw 'synthetic prompt preparation failure ISSUE05_SYNTHETIC_API_KEY' }
        $programPath = Join-Path $script:AiDisclosureFixture.RepoRoot 'program.md'
        $trainPath = Join-Path $script:AiDisclosureFixture.RepoRoot 'train.py'
        $resultsPath = Join-Path $script:AiDisclosureFixture.RepoRoot 'results.tsv'
        $before = @{}
        foreach ($path in @($programPath, $trainPath, $resultsPath)) {
            $before[$path] = [Convert]::ToBase64String([System.IO.File]::ReadAllBytes($path))
        }

        $failure = $null
        try {
            Invoke-AiPoweredEdit -RepoRootPath $script:AiDisclosureFixture.RepoRoot | Out-Null
        } catch {
            $failure = $_.Exception
        }

        $failure | Should -Not -BeNullOrEmpty
        $failure.Message | Should -Match 'Could not prepare the provider data preview'
        $failure.Message | Should -Not -Match 'synthetic prompt preparation failure|ISSUE05_SYNTHETIC_API_KEY'
        $failure.Data.Contains('AutoresearchAiPromptDisclosureFailure') | Should -BeTrue
        Test-Path -LiteralPath $script:AiDisclosureFixture.CapturePath | Should -BeFalse
        foreach ($path in @($programPath, $trainPath, $resultsPath)) {
            [Convert]::ToBase64String([System.IO.File]::ReadAllBytes($path)) | Should -BeExactly $before[$path]
        }
        $logText = $script:AiDisclosureLogRecords | ConvertTo-Json -Depth 8
        $logText | Should -Match 'Verify that program.md, train.py, and the results file are readable'
        $logText | Should -Not -Match 'ISSUE05_PROGRAM_MARKER|ISSUE05_TRAIN_MARKER|ISSUE05_SYNTHETIC_API_KEY'
        Should -Invoke New-AiPoweredEditPromptData -Times 1 -Exactly -Scope It
        Should -Invoke Show-AiPromptDisclosure -Times 0 -Exactly -Scope It
    }

    It 'classifies Ollama destinations accurately and keeps its disclosure accessible' {
        $localScope = Get-AiPromptProviderScope -ProviderName ollama -OllamaHost 'http://127.0.0.1:11434'
        $localScope.RequiresApproval | Should -BeFalse
        $localScope.IsLocal | Should -BeTrue
        $localScope.ScopeText | Should -Match 'loopback endpoint on this device'
        $localScope.ScopeText | Should -Match 'makes no claim'
        $localScope.ScopeText | Should -Not -Match 'Ollama retains data|Ollama never stores data'

        $remoteScope = Get-AiPromptProviderScope -ProviderName ollama `
            -OllamaHost 'https://user:ISSUE05_SYNTHETIC_API_KEY@ollama.example:11434/api?token=ISSUE05_SYNTHETIC_API_KEY'
        $remoteScope.RequiresApproval | Should -BeTrue
        $remoteScope.IsLocal | Should -BeFalse
        $remoteScope.ScopeText | Should -Match 'https://ollama.example:11434'
        $remoteScope.ScopeText | Should -Not -Match 'user|ISSUE05_SYNTHETIC_API_KEY|/api|\?token'
        $remoteScope.ScopeText | Should -Match 'makes no claim about data retention'

        $sourceText = Get-Content -LiteralPath (Join-Path $PSScriptRoot '..\scripts\launch.ps1') -Raw
        $sourceText | Should -Match 'AutomationProperties.Name="Review provider request before sending"'
        $sourceText | Should -Match 'AutomationProperties.LabeledBy="\{Binding ElementName=LblResults\}"'
        $sourceText | Should -Match 'AutomationProperties.Name="Cancel provider request"'
        $sourceText | Should -Match 'AutomationProperties.Name="Send reviewed provider request"'
    }

    It 'renders the remote preview in interactive CLI mode and requires the explicit SEND response' {
        if ([Console]::IsInputRedirected) {
            Set-ItResult -Skipped -Because 'the CLI confirmation path requires a TTY; it was verified in the focused interactive run'
            return
        }
        $promptData = New-AiPoweredEditPromptData -RepoRootPath $script:AiDisclosureFixture.RepoRoot
        $disclosure = New-AiPromptDisclosure -PromptData $promptData -ProviderName openai
        $script:AiPromptDisclosureConsoleOutput = @()
        Mock Write-Host { $script:AiPromptDisclosureConsoleOutput += @($Object) }
        Mock Read-Host { 'SEND' }

        Show-AiPromptDisclosureConsole -Disclosure $disclosure | Should -BeTrue
        $consoleText = $script:AiPromptDisclosureConsoleOutput -join "`n"
        $consoleText | Should -Match 'OpenAI'
        $consoleText | Should -Match 'program.md'
        $consoleText | Should -Match 'train.py'
        $consoleText | Should -Match 'results.tsv'
        $consoleText | Should -Match 'ISSUE05_RESULT_MARKER'
        $consoleText | Should -Not -Match 'ISSUE05_SYNTHETIC_API_KEY|ISSUE05_UNRELATED_SECRET_MARKER'
        Should -Invoke Read-Host -Times 1 -Exactly -Scope It
    }
}

Describe 'Provider credential scope and generated-code review' {
    BeforeEach {
        $script:ProviderScopePreviousState = Get-LaunchFixtureState
        $script:ProviderScopeFixture = New-AiPoweredEditMockFixture 'provider-credential-scope'
        $script:ProviderScopeSavedEnvironment = @{}
        $environmentNames = @(
            'PATH', 'TEMP', 'TMP',
            'AUTORESEARCH_AI_EDIT_MOCK_SCRIPT',
            'AUTORESEARCH_AI_EDIT_MOCK_CAPTURE',
            'AUTORESEARCH_AI_EDIT_MOCK_MODE',
            'AUTORESEARCH_AI_EDIT_MOCK_RESPONSE_FILE',
            'AUTORESEARCH_PROVIDER_PROBE_PATH',
            'AUTORESEARCH_TEST_SYNTHETIC_SECRET',
            'OPENAI_API_KEY', 'ANTHROPIC_API_KEY', 'AZURE_OPENAI_API_KEY',
            'AI_PROVIDER', 'AI_MODEL', 'AI_POWERED_MODEL', 'OLLAMA_HOST',
            'AZURE_OPENAI_ENDPOINT', 'AZURE_OPENAI_DEPLOYMENT'
        )
        foreach ($name in $environmentNames) {
            $script:ProviderScopeSavedEnvironment[$name] = [Environment]::GetEnvironmentVariable($name, 'Process')
        }

        $env:PATH = $script:ProviderScopeFixture.Bin + ';' + $env:PATH
        $env:TEMP = $script:ProviderScopeFixture.TempRoot
        $env:TMP = $script:ProviderScopeFixture.TempRoot
        $env:AUTORESEARCH_AI_EDIT_MOCK_SCRIPT = $script:ProviderScopeFixture.MockCliPath
        $env:AUTORESEARCH_AI_EDIT_MOCK_CAPTURE = $script:ProviderScopeFixture.CapturePath
        $env:AUTORESEARCH_AI_EDIT_MOCK_MODE = 'success'
        $env:AUTORESEARCH_AI_EDIT_MOCK_RESPONSE_FILE = $script:ProviderScopeFixture.ResponsePath
        [System.IO.File]::WriteAllText(
            $script:ProviderScopeFixture.ResponsePath,
            "print('mock edit')",
            (New-Object System.Text.UTF8Encoding($false))
        )
        foreach ($name in @('OPENAI_API_KEY', 'ANTHROPIC_API_KEY', 'AZURE_OPENAI_API_KEY')) {
            [Environment]::SetEnvironmentVariable($name, $null, 'Process')
        }

        $script:Provider = 'ollama'
        $script:ApiKey = $null
        $script:ProviderApiKeyForAi = $null
        $script:Model = 'issue-06-model'
        $script:OllamaHost = 'http://127.0.0.1:11434'
        $script:AzureEndpoint = $null
        $script:AzureDeployment = $null
        $script:SchedulerPolicy = 'Interactive'
        $script:ProviderScopeLogRecords = @()
        $script:ProviderScopeGitFixture = $null
        Mock Show-AiPromptDisclosure { return $true }
    }

    AfterEach {
        Set-LaunchFixtureState -State $script:ProviderScopePreviousState
        foreach ($name in $script:ProviderScopeSavedEnvironment.Keys) {
            [Environment]::SetEnvironmentVariable($name, $script:ProviderScopeSavedEnvironment[$name], 'Process')
        }
        if (Test-Path -LiteralPath $script:ProviderScopeFixture.Root) {
            Remove-Item -LiteralPath $script:ProviderScopeFixture.Root -Recurse -Force -ErrorAction SilentlyContinue
        }
        if ($script:ProviderScopeGitFixture -and (Test-Path -LiteralPath $script:ProviderScopeGitFixture.Container)) {
            Remove-Item -LiteralPath $script:ProviderScopeGitFixture.Container -Recurse -Force -ErrorAction SilentlyContinue
        }
    }

    It 'passes only the selected fake provider key to the AI CLI and preserves provider configuration' {
        $sentinel = 'ISSUE06_FAKE_PROVIDER_SENTINEL'
        $cases = @(
            @{ Provider = 'openai'; KeyName = 'OPENAI_API_KEY'; Model = 'issue-06-openai-model' },
            @{ Provider = 'anthropic'; KeyName = 'ANTHROPIC_API_KEY'; Model = 'issue-06-anthropic-model' },
            @{ Provider = 'azure'; KeyName = 'AZURE_OPENAI_API_KEY'; Model = 'issue-06-azure-model' }
        )
        $keyNames = @('OPENAI_API_KEY', 'ANTHROPIC_API_KEY', 'AZURE_OPENAI_API_KEY')
        $utf8 = New-Object System.Text.UTF8Encoding($false)
        [System.IO.File]::WriteAllText((Join-Path $script:ProviderScopeFixture.RepoRoot 'program.md'), 'local provider mock', $utf8)
        [System.IO.File]::WriteAllText((Join-Path $script:ProviderScopeFixture.RepoRoot 'train.py'), "print('baseline')", $utf8)

        foreach ($case in $cases) {
            foreach ($name in $keyNames) {
                [Environment]::SetEnvironmentVariable($name, $sentinel, 'Process')
            }
            $script:Provider = $case.Provider
            $script:Model = $case.Model
            $script:AzureEndpoint = if ($case.Provider -eq 'azure') { 'https://example.invalid' } else { $null }
            $script:AzureDeployment = if ($case.Provider -eq 'azure') { 'issue-06-deployment' } else { $null }

            Set-WorkloadEnvironment
            @($keyNames | Where-Object { -not [string]::IsNullOrEmpty([Environment]::GetEnvironmentVariable($_, 'Process')) }).Count |
                Should -Be 0

            $edit = Invoke-AiPoweredEdit -RepoRootPath $script:ProviderScopeFixture.RepoRoot
            $edit.NewContent | Should -BeExactly "print('mock edit')"
            $capture = Get-AiPoweredEditMockCapture -Fixture $script:ProviderScopeFixture
            $expectedProvider = if ($case.Provider -eq 'ollama') { 'custom' } else { $case.Provider }
            $capture.provider | Should -BeExactly $expectedProvider
            $capture.model | Should -BeExactly $case.Model
            $presentKeys = @($keyNames | Where-Object {
                -not [string]::IsNullOrEmpty([string]$capture.providerKeys.PSObject.Properties[$_].Value)
            })
            $presentKeys.Count | Should -Be 1
            $presentKeys[0] | Should -BeExactly $case.KeyName
            ($capture.providerKeys.PSObject.Properties[$case.KeyName].Value -ceq $sentinel) | Should -BeTrue
            @($keyNames | Where-Object { -not [string]::IsNullOrEmpty([Environment]::GetEnvironmentVariable($_, 'Process')) }).Count |
                Should -Be 0
            if ($case.Provider -eq 'azure') {
                $capture.azureEndpoint | Should -BeExactly 'https://example.invalid'
                $capture.azureDeployment | Should -BeExactly 'issue-06-deployment'
            }
        }
    }

    It 'keeps Ollama mock selection credential-free while forwarding model and host settings' {
        $script:Provider = 'ollama'
        $script:Model = 'issue-06-ollama-model'
        $script:OllamaHost = 'http://127.0.0.1:11434'
        Set-WorkloadEnvironment
        $utf8 = New-Object System.Text.UTF8Encoding($false)
        [System.IO.File]::WriteAllText((Join-Path $script:ProviderScopeFixture.RepoRoot 'program.md'), 'local Ollama mock', $utf8)
        [System.IO.File]::WriteAllText((Join-Path $script:ProviderScopeFixture.RepoRoot 'train.py'), "print('baseline')", $utf8)

        $edit = Invoke-AiPoweredEdit -RepoRootPath $script:ProviderScopeFixture.RepoRoot
        $edit.NewContent | Should -BeExactly "print('mock edit')"
        $capture = Get-AiPoweredEditMockCapture -Fixture $script:ProviderScopeFixture
        $capture.provider | Should -BeExactly 'custom'
        $capture.model | Should -BeExactly 'issue-06-ollama-model'
        $capture.ollamaHost | Should -BeExactly 'http://127.0.0.1:11434'
        @($capture.providerKeys.PSObject.Properties | Where-Object { -not [string]::IsNullOrEmpty([string]$_.Value) }).Count |
            Should -Be 0
    }

    It 'builds an offline training child with an allowlisted environment and no ambient credentials' {
        $sentinel = 'ISSUE06_FAKE_PROVIDER_SENTINEL'
        $script:Provider = 'openai'
        $script:Model = 'issue-06-openai-model'
        $script:ApiKey = $null
        $script:SchedulerPolicy = 'Interactive'
        foreach ($name in @('OPENAI_API_KEY', 'ANTHROPIC_API_KEY', 'AZURE_OPENAI_API_KEY')) {
            [Environment]::SetEnvironmentVariable($name, $sentinel, 'Process')
        }
        [Environment]::SetEnvironmentVariable('AUTORESEARCH_TEST_SYNTHETIC_SECRET', $sentinel, 'Process')
        $repoRoot = $script:ProviderScopeFixture.RepoRoot
        $worktree = Join-Path $repoRoot 'iteration-worktree'
        $cacheRoot = Join-Path $script:ProviderScopeFixture.Root 'declared-cache'
        $venvPath = Join-Path $script:ProviderScopeFixture.Root 'fixture-venv'
        $pythonHome = Join-Path $script:ProviderScopeFixture.Root 'fixture-python'
        New-Item -ItemType Directory -Path $worktree,$cacheRoot,$venvPath,$pythonHome -Force | Out-Null
        New-Item -ItemType Directory -Path (Join-Path $venvPath 'Scripts') -Force | Out-Null
        $uvPath = Join-Path $script:ProviderScopeFixture.Bin 'uv.exe'
        [System.IO.File]::WriteAllText($uvPath, 'test executable placeholder')

        $script:ProviderTrainingEnvironment = $null
        $script:ProviderTrainingArguments = @()
        $session = [pscustomobject]@{
            Active = $true
            Sid = 'S-1-15-2-1234567890-1234567890-1234567890-1234567890-1234567890-1234567890-1234567890'
            VenvPath = $venvPath
            PythonHome = $pythonHome
            CacheRoot = $cacheRoot
        }
        Mock Invoke-AutoresearchAppContainerAcl { }
        Mock Start-AutoresearchAppContainerProcess {
            $script:ProviderTrainingEnvironment = $Environment
            $script:ProviderTrainingArguments = @($Arguments)
            return [pscustomobject]@{
                Process = [pscustomobject]@{ Id = 12345 }
                JobHandle = [IntPtr]::Zero
            }
        }

        $child = Start-AutoresearchTrainingChild -Session $session -WorktreePath $worktree `
            -CheckpointRoot (Join-Path $worktree 'artifacts\checkpoints') `
            -StdoutPath (Join-Path $worktree 'run.log') -StderrPath (Join-Path $worktree 'run.err.log')

        $child.Process.Id | Should -Be 12345
        $script:ProviderTrainingArguments | Should -Be @('run','--offline','--no-sync','train.py','--checkpoint-root',(Join-Path $worktree 'artifacts\checkpoints'))
        $script:ProviderTrainingEnvironment.USERPROFILE | Should -BeExactly $worktree
        $script:ProviderTrainingEnvironment.LOCALAPPDATA | Should -BeExactly $cacheRoot
        $script:ProviderTrainingEnvironment.AUTORESEARCH_CACHE_DIR | Should -BeExactly $cacheRoot
        $script:ProviderTrainingEnvironment.UV_OFFLINE | Should -BeExactly '1'
        $script:ProviderTrainingEnvironment.UV_NO_SYNC | Should -BeExactly '1'
        $script:ProviderTrainingEnvironment.Contains('OPENAI_API_KEY') | Should -BeFalse
        $script:ProviderTrainingEnvironment.Contains('ANTHROPIC_API_KEY') | Should -BeFalse
        $script:ProviderTrainingEnvironment.Contains('AZURE_OPENAI_API_KEY') | Should -BeFalse
        $script:ProviderTrainingEnvironment.Contains('AUTORESEARCH_TEST_SYNTHETIC_SECRET') | Should -BeFalse
        (ConvertTo-Json -InputObject $script:ProviderTrainingEnvironment -Depth 5).Contains($sentinel) | Should -BeFalse
    }

    It 'fails closed before model execution for IdleOnly and Unattended policies' {
        foreach ($policy in @('IdleOnly', 'Unattended')) {
            $script:SchedulerPolicy = $policy
            $gitFixture = New-AutoresearchGitFixture -Name ("blocked-$policy")
            {
                Invoke-AutoresearchIteration -RepoRootPath $gitFixture.Root -ResultsPath $gitFixture.ResultsPath
            } | Should -Throw '*AI-generated train.py is blocked for scheduler policy*'
            $experimentBranches = Get-AutoresearchFixtureGit -Root $gitFixture.Root `
                -GitArgs @('for-each-ref','--format=%(refname:short)','refs/heads/autoresearch/experiment*')
            $experimentBranches | Should -BeNullOrEmpty
            Test-Path -LiteralPath (Join-Path $gitFixture.Root 'worktrees') | Should -BeFalse
        }
    }

    It 'requires the exact review token before generated code may run' {
        $script:SchedulerPolicy = 'Interactive'
        Mock Assert-AutoresearchGeneratedCodeReviewAvailable {}
        Mock Read-Host { return 'RUN REVIEWED TRAIN.PY' }
        (Confirm-AutoresearchGeneratedCode -TrainPath 'C:\temp\train.py') | Should -BeTrue

        Mock Read-Host { return 'no' }
        (Confirm-AutoresearchGeneratedCode -TrainPath 'C:\temp\train.py') | Should -BeFalse
    }
}

Describe 'Autoresearch checkpoint recovery' {
    It 'promotes staged run directories without replacing existing recovery data' {
        $root = Join-Path $TestDrive ('checkpoint-promotion-' + [guid]::NewGuid().ToString('N'))
        $worktree = Join-Path $root 'worktree'
        $source = Join-Path $root 'source'
        $staging = Join-Path $worktree 'artifacts\checkpoints'
        $destination = Join-Path $source 'artifacts\checkpoints'
        New-Item -ItemType Directory -Path $staging,$destination -Force | Out-Null
        New-Item -ItemType Directory -Path (Join-Path $staging 'run-new-candidate') -Force | Out-Null
        [System.IO.File]::WriteAllText((Join-Path $staging 'run-new-candidate\metadata.json'), '{"candidate":true}')
        New-Item -ItemType Directory -Path (Join-Path $destination 'run-prior-user-data') -Force | Out-Null
        [System.IO.File]::WriteAllText((Join-Path $destination 'run-prior-user-data\keep.txt'), 'preserve')

        (Move-AutoresearchIterationCheckpoints -WorktreePath $worktree -RepositoryRootPath $source) | Should -Be 1
        Test-Path -LiteralPath (Join-Path $destination 'run-new-candidate\metadata.json') -PathType Leaf | Should -BeTrue
        [System.IO.File]::ReadAllText((Join-Path $destination 'run-prior-user-data\keep.txt')) | Should -BeExactly 'preserve'
        Test-Path -LiteralPath (Join-Path $staging 'run-new-candidate') | Should -BeFalse
    }

    It 'retains both staged and existing data when a run identifier collides' {
        $root = Join-Path $TestDrive ('checkpoint-collision-' + [guid]::NewGuid().ToString('N'))
        $worktree = Join-Path $root 'worktree'
        $source = Join-Path $root 'source'
        $staging = Join-Path $worktree 'artifacts\checkpoints'
        $destination = Join-Path $source 'artifacts\checkpoints'
        New-Item -ItemType Directory -Path (Join-Path $staging 'run-collision'),(Join-Path $destination 'run-collision') -Force | Out-Null
        [System.IO.File]::WriteAllText((Join-Path $staging 'run-collision\staged.txt'), 'staged recovery')
        [System.IO.File]::WriteAllText((Join-Path $destination 'run-collision\existing.txt'), 'existing recovery')

        { Move-AutoresearchIterationCheckpoints -WorktreePath $worktree -RepositoryRootPath $source } |
            Should -Throw '*would overwrite existing recovery data*'
        [System.IO.File]::ReadAllText((Join-Path $staging 'run-collision\staged.txt')) | Should -BeExactly 'staged recovery'
        [System.IO.File]::ReadAllText((Join-Path $destination 'run-collision\existing.txt')) | Should -BeExactly 'existing recovery'
    }
}

Describe 'Autoresearch AppContainer isolation contract' {
    It 'compiles the native launch and process-job helpers without starting a child' {
        Initialize-AutoresearchAppContainerNative
        $nativeType = 'Autoresearch.AppContainerNative' -as [type]
        $nativeType | Should -Not -BeNullOrEmpty
        $nativeType.GetMethod('CreateProfile') | Should -Not -BeNullOrEmpty
        $nativeType.GetMethod('Start') | Should -Not -BeNullOrEmpty
        $nativeType.GetMethod('TerminateAndWaitForJob') | Should -Not -BeNullOrEmpty
    }

    $script:RunDisposableIsolationProbe = ([Environment]::OSVersion.Platform -eq [System.PlatformID]::Win32NT) -and
        ($env:AUTORESEARCH_DISPOSABLE_WINDOWS_TESTS -ceq 'I_ACKNOWLEDGE_DISPOSABLE_WINDOWS_VM')

    It 'denies undeclared files, loopback, and synthetic host credentials in an AppContainer child' -Skip:(-not $script:RunDisposableIsolationProbe) {
        $testRoot = Join-Path $TestDrive ('appcontainer-capability-probe-' + [guid]::NewGuid().ToString('N'))
        $worktree = Join-Path $testRoot 'worktree'
        $outside = Join-Path $testRoot 'outside'
        New-Item -ItemType Directory -Path $worktree,$outside -Force | Out-Null
        $outsideReadPath = Join-Path $outside 'read-sentinel.txt'
        $outsideWritePath = Join-Path $outside 'write-sentinel.txt'
        [System.IO.File]::WriteAllText($outsideReadPath, 'harmless outside sentinel')
        $probePath = Join-Path $worktree 'capability-probe.py'
        Copy-Item -LiteralPath (Join-Path $PSScriptRoot 'fixtures\autoresearch-isolation-capability-probe.py') `
            -Destination $probePath -ErrorAction Stop

        $listener = [System.Net.Sockets.TcpListener]::new([System.Net.IPAddress]::Loopback, 0)
        $session = $null
        $child = $null
        $worktreeAclGranted = $false
        $previousSyntheticSecret = [Environment]::GetEnvironmentVariable('AUTORESEARCH_TEST_SYNTHETIC_SECRET', 'Process')
        try {
            $listener.Start()
            $port = ([System.Net.IPEndPoint]$listener.LocalEndpoint).Port
            [Environment]::SetEnvironmentVariable(
                'AUTORESEARCH_TEST_SYNTHETIC_SECRET', 'TEST_ONLY_SYNTHETIC_NOT_A_CREDENTIAL', 'Process'
            )

            $session = Initialize-AutoresearchIsolationSession -RepoRootPath $script:RepoRoot
            Invoke-AutoresearchAppContainerAcl -Action Grant -Path $worktree -Sid $session.Sid -Rights M
            $worktreeAclGranted = $true
            $environment = Get-AutoresearchTrainingEnvironment -Session $session -WorktreePath $worktree `
                -SandboxRuntimePath (Join-Path $worktree '.autoresearch-sandbox')
            $resultPath = Join-Path $worktree 'probe-result.json'
            $environment.AUTORESEARCH_PROBE_OUTSIDE_READ = $outsideReadPath
            $environment.AUTORESEARCH_PROBE_OUTSIDE_WRITE = $outsideWritePath
            $environment.AUTORESEARCH_PROBE_WORKTREE_WRITE = (Join-Path $worktree 'approved-marker.txt')
            $environment.AUTORESEARCH_PROBE_RESULT = $resultPath
            $environment.AUTORESEARCH_PROBE_LOOPBACK_PORT = [string]$port

            $started = Start-AutoresearchAppContainerProcess -Session $session `
                -ExecutablePath (Join-Path $session.VenvPath 'Scripts\python.exe') `
                -Arguments @($probePath) -WorkingDirectory $worktree -Environment $environment `
                -StdoutPath (Join-Path $worktree 'probe.stdout.log') -StderrPath (Join-Path $worktree 'probe.stderr.log')
            $child = [pscustomobject]@{
                Process = $started.Process
                JobHandle = $started.JobHandle
                Session = $session
                WorktreePath = $worktree
                WorktreeAclGranted = $true
                Completed = $false
            }
            $child.Process.WaitForExit(15000) | Should -BeTrue
            $child.Process.ExitCode | Should -Be 0
            $result = Get-Content -LiteralPath $resultPath -Raw | ConvertFrom-Json -ErrorAction Stop
            $result.worktree_write | Should -BeTrue
            $result.outside_read | Should -BeFalse
            $result.outside_write | Should -BeFalse
            $result.provider_credential_present | Should -BeFalse
            $result.synthetic_secret_present | Should -BeFalse
            $result.loopback_connected | Should -BeFalse
            Test-Path -LiteralPath $outsideWritePath | Should -BeFalse
        } finally {
            $cleanupErrors = @()
            if ($child) {
                try { Complete-AutoresearchTrainingChild -Child $child }
                catch { $cleanupErrors += 'training job or worktree access rule' }
                $worktreeAclGranted = [bool]$child.WorktreeAclGranted
            }
            if ($worktreeAclGranted -and $session) {
                try {
                    Invoke-AutoresearchAppContainerAcl -Action Remove -Path $worktree -Sid $session.Sid
                    $worktreeAclGranted = $false
                } catch { $cleanupErrors += 'probe worktree access rule' }
            }
            if ($session) {
                try { Remove-AutoresearchIsolationSession -Session $session }
                catch { $cleanupErrors += 'temporary training isolation session' }
            }
            try { $listener.Stop() } catch { }
            [Environment]::SetEnvironmentVariable(
                'AUTORESEARCH_TEST_SYNTHETIC_SECRET', $previousSyntheticSecret, 'Process'
            )
            if (Test-Path -LiteralPath $outsideWritePath) {
                Remove-Item -LiteralPath $outsideWritePath -Force -ErrorAction SilentlyContinue
            }
            if ($cleanupErrors.Count -gt 0) {
                throw "Capability probe cleanup could not remove $($cleanupErrors -join ', ')."
            }
        }
    }
}

Describe 'Invariant autoresearch metric parsing and TSV output' -Tag 'Issue18' {
    BeforeEach {
        $script:Issue18TestRoot = Join-Path $TestDrive ('issue18-' + [guid]::NewGuid().ToString('N'))
        New-Item -ItemType Directory -Path $script:Issue18TestRoot -Force | Out-Null
        $script:Issue18OriginalCulture = [System.Threading.Thread]::CurrentThread.CurrentCulture
        Mock Write-Json { }
    }

    AfterEach {
        [System.Threading.Thread]::CurrentThread.CurrentCulture = $script:Issue18OriginalCulture
    }

    It 'parses the same dot-decimal logs and baseline rows, makes the same decisions, and writes invariant TSV fields' {
        $runLogPath = Join-Path $script:Issue18TestRoot 'run.log'
        $baselinePath = Join-Path $script:Issue18TestRoot 'baseline.tsv'
        $baseline = "commit`tval_bpb`tmemory_gb`tstatus`tdescription`r`nbase`t0.200000`t2.0`tkeep`tbaseline`r`nfailed`t0`t0`tcrash`tno score`r`n"
        [System.IO.File]::WriteAllText($baselinePath, $baseline, [System.Text.Encoding]::UTF8)
        [System.IO.File]::WriteAllText(
            $runLogPath,
            "val_bpb:          0.250000`r`npeak_vram_mb:     1536.0`r`n",
            [System.Text.Encoding]::UTF8
        )

        $observations = @()
        foreach ($cultureName in @('en-US', 'fr-FR')) {
            [System.Threading.Thread]::CurrentThread.CurrentCulture = [System.Globalization.CultureInfo]::GetCultureInfo($cultureName)

            $metrics = Read-RunLogMetrics -Path $runLogPath
            $best = Get-CurrentBestValBpb -Path $baselinePath
            $statusForWorseScore = if ($metrics.ValBpb -lt $best) { 'keep' } else { 'discard' }
            $statusForImprovement = if (0.15 -lt $best) { 'keep' } else { 'discard' }
            $outputPath = Join-Path $script:Issue18TestRoot ('{0}.tsv' -f $cultureName)
            Add-ResultsTsvRow -Path $outputPath -Commit 'candidate' -ValBpb 0.15 `
                -MemoryGb ($metrics.PeakVramMb / 1024.0) -Status $statusForImprovement `
                -Description "candidate`trow`nfixture"

            $outputLines = [System.IO.File]::ReadAllLines($outputPath, [System.Text.Encoding]::UTF8)
            $columns = $outputLines[1].Split([char]9)
            $observations += [pscustomobject]@{
                Culture = $cultureName
                ValBpb = $metrics.ValBpb
                PeakVramMb = $metrics.PeakVramMb
                Baseline = $best
                WorseStatus = $statusForWorseScore
                ImprovementStatus = $statusForImprovement
                Header = $outputLines[0]
                ValBpbField = $columns[1]
                MemoryGbField = $columns[2]
                StatusField = $columns[3]
                DescriptionField = $columns[4]
            }
        }

        $observations | Should -HaveCount 2
        foreach ($observation in $observations) {
            $observation.ValBpb | Should -Be 0.25
            $observation.PeakVramMb | Should -Be 1536.0
            $observation.Baseline | Should -Be 0.2
            $observation.WorseStatus | Should -BeExactly 'discard'
            $observation.ImprovementStatus | Should -BeExactly 'keep'
            $observation.Header | Should -BeExactly "commit`tval_bpb`tmemory_gb`tstatus`tdescription"
            $observation.ValBpbField | Should -BeExactly '0.150000'
            $observation.MemoryGbField | Should -BeExactly '1.5'
            $observation.StatusField | Should -BeExactly 'keep'
            $observation.DescriptionField | Should -BeExactly 'candidate row fixture'
        }
        $observations[0].ValBpbField | Should -BeExactly $observations[1].ValBpbField
        $observations[0].MemoryGbField | Should -BeExactly $observations[1].MemoryGbField
        $observations[0].WorseStatus | Should -BeExactly $observations[1].WorseStatus
        $observations[0].ImprovementStatus | Should -BeExactly $observations[1].ImprovementStatus
    }

    It 'rejects missing, malformed, locale-specific, duplicate, and non-finite run-log metrics' {
        $runLogPath = Join-Path $script:Issue18TestRoot 'invalid-run.log'
        $cases = @(
            @{ Name = 'missing val_bpb'; Text = "peak_vram_mb: 1024.0`r`n"; Pattern = '*missing the val_bpb metric*' },
            @{ Name = 'missing peak memory'; Text = "val_bpb: 0.25`r`n"; Pattern = '*missing the peak_vram_mb metric*' },
            @{ Name = 'malformed score'; Text = "val_bpb: 0.25junk`r`npeak_vram_mb: 1024.0`r`n"; Pattern = '*run log val_bpb*' },
            @{ Name = 'comma decimal score'; Text = "val_bpb: 0,25`r`npeak_vram_mb: 1024.0`r`n"; Pattern = '*run log val_bpb*' },
            @{ Name = 'NaN score'; Text = "val_bpb: NaN`r`npeak_vram_mb: 1024.0`r`n"; Pattern = '*run log val_bpb*' },
            @{ Name = 'infinite score'; Text = "val_bpb: Infinity`r`npeak_vram_mb: 1024.0`r`n"; Pattern = '*run log val_bpb*' },
            @{ Name = 'negative infinite memory'; Text = "val_bpb: 0.25`r`npeak_vram_mb: -Infinity`r`n"; Pattern = '*run log peak_vram_mb*' },
            @{ Name = 'duplicate score'; Text = "val_bpb: 0.25`r`nval_bpb: 0.20`r`npeak_vram_mb: 1024.0`r`n"; Pattern = '*more than one val_bpb metric*' }
        )

        foreach ($cultureName in @('en-US', 'fr-FR')) {
            [System.Threading.Thread]::CurrentThread.CurrentCulture = [System.Globalization.CultureInfo]::GetCultureInfo($cultureName)
            foreach ($case in $cases) {
                [System.IO.File]::WriteAllText($runLogPath, $case.Text, [System.Text.Encoding]::UTF8)
                { Read-RunLogMetrics -Path $runLogPath } | Should -Throw -ExpectedMessage $case.Pattern
            }
            { Read-RunLogMetrics -Path (Join-Path $script:Issue18TestRoot 'missing.log') } |
                Should -Throw '*does not exist*'
        }
    }

    It 'rejects invalid TSV headers, column counts, metrics, and scored baseline values' {
        $resultsPath = Join-Path $script:Issue18TestRoot 'invalid.tsv'
        $cases = @(
            @{ Name = 'missing header'; Text = ""; Pattern = '*Invalid results.tsv header*' },
            @{ Name = 'wrong header order'; Text = "commit`tmemory_gb`tval_bpb`tstatus`tdescription`r`n"; Pattern = '*Invalid results.tsv header*' },
            @{ Name = 'missing column'; Text = "commit`tval_bpb`tmemory_gb`tstatus`tdescription`r`nbase`t0.2`t1.0`tkeep`r`n"; Pattern = '*expected 5 columns*' },
            @{ Name = 'extra column'; Text = "commit`tval_bpb`tmemory_gb`tstatus`tdescription`r`nbase`t0.2`t1.0`tkeep`tbaseline`textra`r`n"; Pattern = '*expected 5 columns*' },
            @{ Name = 'empty score'; Text = "commit`tval_bpb`tmemory_gb`tstatus`tdescription`r`nbase`t`t1.0`tkeep`tbaseline`r`n"; Pattern = '*results.tsv val_bpb*' },
            @{ Name = 'malformed score'; Text = "commit`tval_bpb`tmemory_gb`tstatus`tdescription`r`nbase`tbad`t1.0`tkeep`tbaseline`r`n"; Pattern = '*results.tsv val_bpb*' },
            @{ Name = 'comma decimal score'; Text = "commit`tval_bpb`tmemory_gb`tstatus`tdescription`r`nbase`t0,2`t1.0`tkeep`tbaseline`r`n"; Pattern = '*results.tsv val_bpb*' },
            @{ Name = 'NaN baseline'; Text = "commit`tval_bpb`tmemory_gb`tstatus`tdescription`r`nbase`tNaN`t1.0`tkeep`tbaseline`r`n"; Pattern = '*results.tsv val_bpb*' },
            @{ Name = 'infinite memory'; Text = "commit`tval_bpb`tmemory_gb`tstatus`tdescription`r`nbase`t0.2`tInfinity`tkeep`tbaseline`r`n"; Pattern = '*results.tsv memory_gb*' },
            @{ Name = 'negative crash metric'; Text = "commit`tval_bpb`tmemory_gb`tstatus`tdescription`r`nbase`t-0.1`t0`tcrash`tinvalid`r`n"; Pattern = '*value must not be negative*' },
            @{ Name = 'zero score baseline'; Text = "commit`tval_bpb`tmemory_gb`tstatus`tdescription`r`nbase`t0`t1.0`tkeep`tbaseline`r`n"; Pattern = '*scored rows must have a positive value*' }
        )

        foreach ($cultureName in @('en-US', 'fr-FR')) {
            [System.Threading.Thread]::CurrentThread.CurrentCulture = [System.Globalization.CultureInfo]::GetCultureInfo($cultureName)
            foreach ($case in $cases) {
                [System.IO.File]::WriteAllText($resultsPath, $case.Text, [System.Text.Encoding]::UTF8)
                { Get-CurrentBestValBpb -Path $resultsPath } | Should -Throw -ExpectedMessage $case.Pattern
            }
        }
    }

    It 'rejects non-finite values before writing any TSV row' {
        $resultsPath = Join-Path $script:Issue18TestRoot 'finite.tsv'
        $header = "commit`tval_bpb`tmemory_gb`tstatus`tdescription"
        [System.IO.File]::WriteAllText($resultsPath, $header, [System.Text.Encoding]::UTF8)
        $before = [System.IO.File]::ReadAllText($resultsPath, [System.Text.Encoding]::UTF8)

        foreach ($cultureName in @('en-US', 'fr-FR')) {
            [System.Threading.Thread]::CurrentThread.CurrentCulture = [System.Globalization.CultureInfo]::GetCultureInfo($cultureName)
            foreach ($value in @([double]::NaN, [double]::PositiveInfinity, [double]::NegativeInfinity)) {
                { Add-ResultsTsvRow -Path $resultsPath -Commit 'candidate' -ValBpb $value `
                    -MemoryGb 1.0 -Status 'crash' -Description 'invalid score' } |
                    Should -Throw '*non-finite val_bpb*'
                [System.IO.File]::ReadAllText($resultsPath, [System.Text.Encoding]::UTF8) | Should -BeExactly $before
            }

            { Add-ResultsTsvRow -Path $resultsPath -Commit 'candidate' -ValBpb 0.25 `
                -MemoryGb ([double]::PositiveInfinity) -Status 'keep' -Description 'invalid memory' } |
                Should -Throw '*invalid memory_gb*'
            [System.IO.File]::ReadAllText($resultsPath, [System.Text.Encoding]::UTF8) | Should -BeExactly $before
        }
    }
}

Describe 'Autoresearch experiment worktree transaction' {
    BeforeEach {
        $script:IterationSavedProviderEnvironment = @{}
        foreach ($name in @('OPENAI_API_KEY', 'ANTHROPIC_API_KEY', 'AZURE_OPENAI_API_KEY')) {
            $script:IterationSavedProviderEnvironment[$name] = [Environment]::GetEnvironmentVariable($name, 'Process')
            [Environment]::SetEnvironmentVariable($name, $null, 'Process')
        }
        $script:FakeTrainingScore = 0.30
        $script:FakeTrainContent = "print('experiment')"
        $script:FakeEditRoots = @()
        $script:FakeTrainingRoots = @()
        $script:FakeDisclosureCancelled = $false
        $script:AutoresearchGitFault = $null
        $script:AutoresearchGitFaultOutput = 'mock failure detail api_key=TEST_ONLY_SECRET'
        $script:AutoresearchGitCalls = @()
        $script:AutoresearchLogRecords = @()
        $script:FakeTrainingProcessMode = 'immediate'
        $script:FakeTrainingRuntimePath = $null
        $script:FakeTrainingTreeScriptPath = $null
        $script:FakeTrainingTreeMarkerPath = $null
        $script:FakeTrainingProcess = $null
        $script:FakeTrainingTrackedProcesses = @()
        $script:FakeTreeStopCalls = 0
        $script:AutoresearchIsolationSession = [pscustomobject]@{ Active = $true; ProfileName = 'pester-fake-isolation' }
        $script:AutoresearchIsolationPoisoned = $false
        Mock Initialize-AutoresearchIsolationSession { return $script:AutoresearchIsolationSession }
        Mock Remove-AutoresearchIsolationSession { }

        Mock Write-Json {
            $script:AutoresearchLogRecords += [pscustomobject]@{
                Level   = $Level
                Message = $Message
                Extra   = $Extra
            }
        }

        Mock Invoke-Git {
            $script:AutoresearchGitCalls += [pscustomobject]@{
                GitArgs = @($GitArgs)
                Cwd     = $Cwd
            }
            $subcommand = if ($GitArgs -contains 'commit') {
                'commit'
            } elseif ($GitArgs.Count -gt 0 -and $GitArgs[0] -ceq 'add') {
                'add'
            } else {
                $null
            }
            $faultMatches = ($null -ne $script:AutoresearchGitFault) -and `
                (($script:AutoresearchGitFault -ceq $subcommand) -or `
                ($script:AutoresearchGitFault -ceq 'no-head-advance' -and $subcommand -ceq 'commit')
                )
            if ($faultMatches) {
                $faultExitCode = if ($subcommand -ceq 'add') { 17 } else { 23 }
                if ($script:AutoresearchGitFault -ceq 'no-head-advance') { $faultExitCode = 0 }
                return [pscustomobject]@{
                    ExitCode = $faultExitCode
                    Output   = $script:AutoresearchGitFaultOutput
                }
            }
            $previousErrorActionPreference = $ErrorActionPreference
            try {
                $ErrorActionPreference = 'Continue'
                $output = & git -C $Cwd @GitArgs 2>&1 | Out-String
                $exitCode = $LASTEXITCODE
            } finally {
                $ErrorActionPreference = $previousErrorActionPreference
            }
            return [pscustomobject]@{
                ExitCode = $exitCode
                Output   = $output.TrimEnd([char[]]@("`r","`n"))
            }
        }

        Mock Invoke-AiPoweredEdit {
            $script:FakeEditRoots += $RepoRootPath
            if ($script:FakeDisclosureCancelled) {
                return @{ DisclosureCancelled = $true }
            }
            return @{ NewContent = $script:FakeTrainContent; Description = 'fixture experiment' }
        }

        Mock Assert-AutoresearchGeneratedCodeReviewAvailable {}
        Mock Confirm-AutoresearchGeneratedCode { return $true }
        Mock Invoke-CheckpointRetention { return 0 }

        Mock Start-AutoresearchTrainingChild {
            param(
                [psobject]$Session,
                [string]$WorktreePath,
                [string]$CheckpointRoot,
                [string]$StdoutPath,
                [string]$StderrPath
            )
            $script:FakeTrainingRoots += $WorktreePath
            if ($script:FakeTrainingProcessMode -eq 'timeout') {
                [System.IO.File]::WriteAllText($StdoutPath, "val_bpb: $script:FakeTrainingScore`n")
                [System.IO.File]::WriteAllText($StderrPath, 'peak_vram_mb: 1024' + [Environment]::NewLine)
                $script:FakeTrainingTimeoutPid = [System.Diagnostics.Process]::GetCurrentProcess().Id
                $process = [System.Diagnostics.Process]::GetCurrentProcess()
            }
            elseif ($script:FakeTrainingProcessMode -in @('tree', 'short')) {
                $role = if ($script:FakeTrainingProcessMode -ceq 'short') { 'short' } else { 'root' }
                $score = if ($role -ceq 'short') { '0.25' } else { '0.123456' }
                $quotedScript = '"' + $script:FakeTrainingTreeScriptPath + '"'
                $quotedMarker = '"' + $script:FakeTrainingTreeMarkerPath + '"'
                $quotedRuntime = '"' + $script:FakeTrainingRuntimePath + '"'
                $startInfo = New-Object System.Diagnostics.ProcessStartInfo
                $startInfo.FileName = $script:FakeTrainingRuntimePath
                $startInfo.Arguments = '-NoProfile -ExecutionPolicy Bypass -File ' + $quotedScript +
                    ' -Role ' + $role + ' -MarkerPath ' + $quotedMarker + ' -RuntimePath ' + $quotedRuntime +
                    ' -OutputPath "' + $StdoutPath + '" -ErrorPath "' + $StderrPath + '" -Score ' + $score
                $startInfo.WorkingDirectory = $WorktreePath
                $startInfo.UseShellExecute = $false
                $process = New-Object System.Diagnostics.Process
                $process.StartInfo = $startInfo
                [void]$process.Start()
                $script:FakeTrainingProcess = $process
                if ($role -ceq 'root') {
                    $readyDeadline = [DateTime]::UtcNow.AddSeconds(15)
                    while ([DateTime]::UtcNow -lt $readyDeadline) {
                        if (Test-Path -LiteralPath $script:FakeTrainingTreeMarkerPath -PathType Leaf) {
                            $readyLines = @(Get-Content -LiteralPath $script:FakeTrainingTreeMarkerPath)
                            if ($readyLines.Count -ge 3) { break }
                        }
                        if ($process.HasExited) { throw 'The fake training process tree exited before startup completed.' }
                        Start-Sleep -Milliseconds 50
                    }
                    $readyLines = @(Get-Content -LiteralPath $script:FakeTrainingTreeMarkerPath -ErrorAction SilentlyContinue)
                    if ($readyLines.Count -lt 3) { throw 'The fake training process tree did not reach its startup barrier.' }
                    foreach ($line in $readyLines) {
                        $parts = $line -split ','
                        $script:FakeTrainingTrackedProcesses += [System.Diagnostics.Process]::GetProcessById([int]$parts[1])
                    }
                }
            }
            else {
                [System.IO.File]::WriteAllText(
                    $StdoutPath,
                    "val_bpb: $script:FakeTrainingScore`npeak_vram_mb: 1024`n"
                )
                $processExitCode = if ($script:FakeTrainingProcessMode -eq 'nonzero') { 23 } else { 0 }
                $process = [pscustomobject]@{ Id = 9001; ExitCode = $processExitCode }
                $process | Add-Member -MemberType ScriptMethod -Name WaitForExit -Value {
                    param([int]$Milliseconds = -1)
                    return $true
                }
            }
            return [pscustomobject]@{
                Process = $process
                JobHandle = [IntPtr]::Zero
                Session = $Session
                WorktreePath = $WorktreePath
                WorktreeAclGranted = $false
                Completed = $false
            }
        }
        Mock Complete-AutoresearchTrainingChild { }
    }

    It 'terminates and verifies a timed-out parent-child tree before finalizing one result row' -Tag 'Issue09' {
        $fixture = New-AutoresearchGitFixture -Name 'timeout-process-tree'
        $script:FakeTrainingProcessMode = 'tree'
        $script:FakeTrainingRuntimePath = Join-Path $PSHOME $(if ($PSVersionTable.PSEdition -eq 'Core') { 'pwsh.exe' } else { 'powershell.exe' })
        $script:FakeTrainingTreeScriptPath = Join-Path $PSScriptRoot 'fixtures\issue09-process-tree.ps1'
        $script:FakeTrainingTreeMarkerPath = Join-Path $fixture.Container 'fake-training-tree-pids.txt'

        $trackedProcesses = @()
        $result = $null
        try {
            $result = Invoke-AutoresearchIteration -RepoRootPath $fixture.Root `
                -ResultsPath $fixture.ResultsPath -PerRunTimeoutMin 0

            $result.Status | Should -BeExactly 'crash'
            $result.ValBpb | Should -Be 0.123456
            $result.MemoryGb | Should -Be 2
            $pidRecords = @(Get-Content -LiteralPath $script:FakeTrainingTreeMarkerPath | ForEach-Object {
                $parts = $_ -split ','
                [pscustomobject]@{ Role = $parts[0]; ProcessId = [int]$parts[1] }
            })
            @($pidRecords | Where-Object { $_.Role -in @('root','child','grandchild') }).Count | Should -Be 3
            $trackedProcesses = @($script:FakeTrainingTrackedProcesses)
            $liveProcesses = @($trackedProcesses | Where-Object { -not $_.HasExited })
            $liveProcesses.Count | Should -Be 0

            @($script:AutoresearchLogRecords | Where-Object { $_.Message -ceq 'Iteration exceeded per-run timeout; killed' }).Count |
                Should -Be 1
            @($script:AutoresearchLogRecords | Where-Object { $_.Message -ceq 'Iteration finished' }).Count | Should -Be 1
            $resultRows = @(Get-Content -LiteralPath $fixture.ResultsPath | Where-Object { $_ -and $_ -notmatch '^commit\t' })
            $resultRows.Count | Should -Be 1
            $columns = $resultRows[0] -split "`t"
            $columns[1] | Should -BeExactly '0.123456'
            $columns[2] | Should -BeExactly '2.0'
            $columns[3] | Should -BeExactly 'crash'
            Test-Path -LiteralPath $result.WorktreePath | Should -BeFalse
        } finally {
            foreach ($trackedProcess in $trackedProcesses) {
                try {
                    if (-not $trackedProcess.HasExited) {
                        $trackedProcess.Kill()
                        [void]$trackedProcess.WaitForExit(5000)
                    }
                } catch { }
                try { $trackedProcess.Dispose() } catch { }
            }
            if ($null -ne $script:FakeTrainingProcess) {
                try {
                    if (-not $script:FakeTrainingProcess.HasExited) {
                        $script:FakeTrainingProcess.Kill()
                        [void]$script:FakeTrainingProcess.WaitForExit(5000)
                    }
                } catch { }
                try { $script:FakeTrainingProcess.Dispose() } catch { }
            }
            if ($null -ne $result -and $result.Status -ceq 'uncontained-process' -and
                (Test-Path -LiteralPath $result.WorktreePath -PathType Container)) {
                & git -C $fixture.Root worktree remove --force $result.WorktreePath 2>&1 | Out-Null
            }
        }
    }

    It 'uses mocked process-tree cleanup after a training timeout' -Tag 'Issue10' {
        $fixture = New-AutoresearchGitFixture -Name 'timeout-mock'
        $script:FakeTreeStopCalls = 0
        $script:FakeTrainingProcess = $null
        $script:FakeTrainingProcessExited = $false

        Mock Start-AutoresearchTrainingChild {
            param($Session, $WorktreePath, $CheckpointRoot, $StdoutPath, $StderrPath)
            $sleepScriptPath = Join-Path $TestDrive 'mock-timeout-training.ps1'
            [System.IO.File]::WriteAllText($sleepScriptPath, 'Start-Sleep -Seconds 60')
            [System.IO.File]::WriteAllText($StdoutPath, "val_bpb: 0.25`n")
            [System.IO.File]::WriteAllText($StderrPath, "peak_vram_mb: 1024`n")
            $runtimeName = if ($PSVersionTable.PSEdition -eq 'Core') { 'pwsh.exe' } else { 'powershell.exe' }
            $startInfo = New-Object System.Diagnostics.ProcessStartInfo
            $startInfo.FileName = Join-Path $PSHOME $runtimeName
            $startInfo.Arguments = '-NoProfile -File "' + $sleepScriptPath + '"'
            $startInfo.WorkingDirectory = $WorktreePath
            $startInfo.UseShellExecute = $false
            $process = New-Object System.Diagnostics.Process
            $process.StartInfo = $startInfo
            [void]$process.Start()
            $script:FakeTrainingProcess = $process
            return [pscustomobject]@{
                Process = $process
                JobHandle = [IntPtr]::Zero
                Session = $Session
                WorktreePath = $WorktreePath
                WorktreeAclGranted = $false
                Completed = $false
            }
        }
        Mock Stop-AutoresearchProcessTree {
            param($Process)
            $script:FakeTreeStopCalls++
            if (-not $Process.HasExited) {
                $Process.Kill()
                [void]$Process.WaitForExit(5000)
            }
            return [pscustomobject]@{ Succeeded = $true; RemainingProcessIds = @() }
        }

        $savedErrorActionPreference = $ErrorActionPreference
        try {
            # Windows PowerShell 5.1 promotes successful native Git stderr to
            # RemoteException when the shared test mock runs with Stop.
            $ErrorActionPreference = 'Continue'
            $result = Invoke-AutoresearchIteration -RepoRootPath $fixture.Root `
                -ResultsPath $fixture.ResultsPath -PerRunTimeoutMin 0
        } finally {
            $ErrorActionPreference = $savedErrorActionPreference
            if ($null -ne $script:FakeTrainingProcess) {
                try {
                    if (-not $script:FakeTrainingProcess.HasExited) {
                        $script:FakeTrainingProcess.Kill()
                        [void]$script:FakeTrainingProcess.WaitForExit(5000)
                    }
                } catch { }
                $script:FakeTrainingProcessExited = $script:FakeTrainingProcess.HasExited
                $script:FakeTrainingProcess.Dispose()
            }
        }

        $script:FakeTreeStopCalls | Should -Be 1
        $script:FakeTrainingProcessExited | Should -BeTrue
        $result.Status | Should -BeExactly 'crash'
        $resultRows = @(Get-Content -LiteralPath $fixture.ResultsPath | Where-Object { $_ -and $_ -notmatch '^commit\t' })
        $resultRows.Count | Should -Be 1
        ($resultRows[0] -split "`t")[3] | Should -BeExactly 'crash'
    }

    It 'does not score interrupted IdleOnly work and preserves its checkpoints' -Tag 'Issue10' {
        $fixture = New-AutoresearchGitFixture -Name 'idle-checkpoint'
        $resultsPath = $fixture.ResultsPath
        $baselineRow = "commit`tval_bpb`tmemory_gb`tstatus`tdescription`r`nbase`t0.200000`t1.0`tkeep`tbaseline`r`n"
        [System.IO.File]::WriteAllText($resultsPath, $baselineRow)
        $resultsHash = Get-AutoresearchFixtureHash -Path $resultsPath

        Mock Start-AutoresearchTrainingChild {
            param($Session, $WorktreePath, $CheckpointRoot, $StdoutPath, $StderrPath)
            $checkpointRun = Join-Path $CheckpointRoot 'run-idle'
            [System.IO.Directory]::CreateDirectory($checkpointRun) | Out-Null
            [System.IO.File]::WriteAllText((Join-Path $checkpointRun 'state.txt'), 'recoverable checkpoint')
            [System.IO.File]::WriteAllText($StdoutPath, '')
            [System.IO.File]::WriteAllText($StderrPath, '')
            return [pscustomobject]@{
                Process = [pscustomobject]@{ Id = 9101; HasExited = $false; ExitCode = $null }
                JobHandle = [IntPtr]::Zero
                Session = $Session
                WorktreePath = $WorktreePath
                WorktreeAclGranted = $false
                Completed = $false
            }
        }

        $idleStateProvider = {
            return [pscustomobject]@{
                Available = $true
                IdleMs = [int64]1000
                IdleMinutes = 0.02
                Reason = $null
            }
        }
        $processWaitProvider = { param($Process, $WaitMilliseconds) return $false }
        $processTreeStopper = {
            param($Process, $GraceSeconds)
            $Process.HasExited = $true
            return [pscustomobject]@{ Succeeded = $true; RemainingProcessIds = @() }
        }

        $savedErrorActionPreference = $ErrorActionPreference
        try {
            # Windows PowerShell 5.1 promotes successful native Git stderr to
            # RemoteException when the shared test mock runs with Stop.
            $ErrorActionPreference = 'Continue'
            $result = Invoke-AutoresearchIteration -RepoRootPath $fixture.Root `
                -ResultsPath $resultsPath -PerRunTimeoutMin 1 -MonitorIdlePolicy `
                -IdleStateProvider $idleStateProvider -ProcessWaitProvider $processWaitProvider `
                -ProcessTreeStopper $processTreeStopper -IdleCheckIntervalMilliseconds 1
        } finally {
            $ErrorActionPreference = $savedErrorActionPreference
        }

        $result.Status | Should -BeExactly 'idle-policy-activity'
        (Get-AutoresearchFixtureHash -Path $resultsPath) | Should -BeExactly $resultsHash
        $checkpointPath = Join-Path $fixture.Root 'artifacts\checkpoints\run-idle\state.txt'
        Test-Path -LiteralPath $checkpointPath -PathType Leaf | Should -BeTrue
        [System.IO.File]::ReadAllText($checkpointPath) | Should -BeExactly 'recoverable checkpoint'
    }

    It 'records a normal short child exit code and metrics without timeout cleanup' -Tag 'Issue09' {
        $fixture = New-AutoresearchGitFixture -Name 'short-training-child'
        $script:FakeTrainingProcessMode = 'short'
        $script:FakeTrainingRuntimePath = Join-Path $PSHOME $(if ($PSVersionTable.PSEdition -eq 'Core') { 'pwsh.exe' } else { 'powershell.exe' })
        $script:FakeTrainingTreeScriptPath = Join-Path $PSScriptRoot 'fixtures\issue09-process-tree.ps1'
        $script:FakeTrainingTreeMarkerPath = Join-Path $fixture.Container 'fake-training-short-pids.txt'
        try {
            $result = Invoke-AutoresearchIteration -RepoRootPath $fixture.Root `
                -ResultsPath $fixture.ResultsPath -PerRunTimeoutMin 1

            $result.Status | Should -BeExactly 'keep'
            $result.ExitCode | Should -Be 0
            $result.ValBpb | Should -Be 0.25
            $result.MemoryGb | Should -Be 1.5
            $finished = @($script:AutoresearchLogRecords | Where-Object { $_.Message -ceq 'Iteration finished' })
            $finished.Count | Should -Be 1
            $finished[0].Extra.exitCode | Should -Be 0
            $finished[0].Extra.valBpb | Should -Be 0.25
            $finished[0].Extra.memoryGb | Should -Be 1.5
            $resultRows = @(Get-Content -LiteralPath $fixture.ResultsPath | Where-Object { $_ -and $_ -notmatch '^commit\t' })
            $resultRows.Count | Should -Be 1
            $columns = $resultRows[0] -split "`t"
            $columns[1] | Should -BeExactly '0.250000'
            $columns[2] | Should -BeExactly '1.5'
            $columns[3] | Should -BeExactly 'keep'
            @($script:AutoresearchLogRecords | Where-Object { $_.Message -ceq 'Iteration exceeded per-run timeout; killed' }).Count |
                Should -Be 0
        } finally {
            if ($null -ne $script:FakeTrainingProcess) {
                try { if (-not $script:FakeTrainingProcess.HasExited) { $script:FakeTrainingProcess.Kill() } } catch { }
                try { $script:FakeTrainingProcess.Dispose() } catch { }
            }
        }
    }

    It 'records a nonzero training exit as a crash even when metrics were emitted' {
        $fixture = New-AutoresearchGitFixture -Name 'nonzero-training-exit'
        $script:FakeTrainingProcessMode = 'nonzero'

        $result = Invoke-AutoresearchIteration -RepoRootPath $fixture.Root `
            -ResultsPath $fixture.ResultsPath -PerRunTimeoutMin 1 -SkipAiEdit

        $result.ExitCode | Should -Be 23
        $result.ValBpb | Should -Be $script:FakeTrainingScore
        $result.Status | Should -BeExactly 'crash'
        $finished = @($script:AutoresearchLogRecords | Where-Object { $_.Message -ceq 'Iteration finished' })
        $finished.Count | Should -Be 1
        $finished[0].Extra.status | Should -BeExactly 'crash'
        $resultRows = @(Get-Content -LiteralPath $fixture.ResultsPath | Where-Object { $_ -and $_ -notmatch '^commit\t' })
        $resultRows.Count | Should -Be 1
        ($resultRows[0] -split "`t")[3] | Should -BeExactly 'crash'
    }

    AfterEach {
        foreach ($name in $script:IterationSavedProviderEnvironment.Keys) {
            [Environment]::SetEnvironmentVariable($name, $script:IterationSavedProviderEnvironment[$name], 'Process')
        }
    }

    It 'makes invariant keep and discard decisions from dot-decimal metrics under en-US and fr-FR' -Tag 'Issue18' {
        $thread = [System.Threading.Thread]::CurrentThread
        $originalCulture = $thread.CurrentCulture
        $scenarios = @(
            @{ Name = 'improvement'; ScoreText = '0.15'; Score = 0.15; Status = 'keep'; Best = 0.15; TsvScore = '0.150000' },
            @{ Name = 'worse-score'; ScoreText = '0.25'; Score = 0.25; Status = 'discard'; Best = 0.2; TsvScore = '0.250000' }
        )

        try {
            foreach ($cultureName in @('en-US', 'fr-FR')) {
                $thread.CurrentCulture = [System.Globalization.CultureInfo]::GetCultureInfo($cultureName)
                foreach ($scenario in $scenarios) {
                    $script:FakeTrainingScore = $scenario.ScoreText
                    $fixture = New-AutoresearchGitFixture -Name ('issue18-{0}-{1}' -f $cultureName, $scenario.Name)
                    $baseline = "commit`tval_bpb`tmemory_gb`tstatus`tdescription`r`nbase`t0.200000`t2.0`tkeep`tbaseline`r`n"
                    [System.IO.File]::WriteAllText($fixture.ResultsPath, $baseline, [System.Text.Encoding]::ASCII)

                    $result = Invoke-AutoresearchIteration -RepoRootPath $fixture.Root `
                        -ResultsPath $fixture.ResultsPath -PerRunTimeoutMin 1 -SkipAiEdit

                    $result.ValBpb | Should -Be $scenario.Score
                    $result.Status | Should -BeExactly $scenario.Status
                    $resultRows = [System.IO.File]::ReadAllLines($fixture.ResultsPath, [System.Text.Encoding]::UTF8)
                    $resultRows[0] | Should -BeExactly "commit`tval_bpb`tmemory_gb`tstatus`tdescription"
                    $columns = $resultRows[-1].Split([char]9)
                    $columns[1] | Should -BeExactly $scenario.TsvScore
                    $columns[2] | Should -BeExactly '1.0'
                    $columns[3] | Should -BeExactly $scenario.Status
                    (Get-CurrentBestValBpb -Path $fixture.ResultsPath) | Should -Be $scenario.Best
                }
            }
        } finally {
            $thread.CurrentCulture = $originalCulture
        }
    }

    It 'keeps an improved candidate without changing staged, unstaged, untracked, ignored, or source index data' {
        $fixture = New-AutoresearchGitFixture -Name 'dirty-keep' -Dirty
        $result = Invoke-AutoresearchIteration -RepoRootPath $fixture.Root `
            -ResultsPath $fixture.ResultsPath -PerRunTimeoutMin 1

        $result.Status | Should -BeExactly 'keep'
        $result.ExperimentBranch | Should -Match '^autoresearch/experiment-'
        (Get-AutoresearchFixtureGit -Root $fixture.Root -GitArgs @('rev-parse',("$($result.ExperimentBranch)^"))) |
            Should -BeExactly $fixture.OriginalHead
        (Get-AutoresearchFixtureGit -Root $fixture.Root -GitArgs @('diff-tree','--no-commit-id','--name-only','-r',$result.ExperimentBranch)) |
            Should -BeExactly 'train.py'
        Test-Path -LiteralPath $result.WorktreePath | Should -BeFalse
        $script:FakeEditRoots[0] | Should -Match ([regex]::Escape((Join-Path $fixture.Root 'worktrees\iteration-')))
        $script:FakeTrainingRoots[0] | Should -BeExactly $script:FakeEditRoots[0]
        Assert-AutoresearchGitFixtureUnchanged -Fixture $fixture
    }

    It 'discards a non-improving candidate only on its experiment branch and preserves all source sentinels' {
        $fixture = New-AutoresearchGitFixture -Name 'dirty-discard' -Dirty
        Set-Content -LiteralPath $fixture.ResultsPath -Value "commit`tval_bpb`tmemory_gb`tstatus`tdescription`nbase`t0.200000`t1.0`tkeep`tbaseline" -Encoding ASCII
        $result = Invoke-AutoresearchIteration -RepoRootPath $fixture.Root `
            -ResultsPath $fixture.ResultsPath -PerRunTimeoutMin 1

        $result.Status | Should -BeExactly 'discard'
        $result.ExperimentBranch | Should -Match '^autoresearch/experiment-'
        (Get-AutoresearchFixtureGit -Root $fixture.Root -GitArgs @('rev-parse',$result.ExperimentBranch)) |
            Should -BeExactly $fixture.OriginalHead
        Test-Path -LiteralPath $result.WorktreePath | Should -BeFalse
        $script:FakeEditRoots[0] | Should -Match ([regex]::Escape((Join-Path $fixture.Root 'worktrees\iteration-')))
        $script:FakeTrainingRoots[0] | Should -BeExactly $script:FakeEditRoots[0]
        Assert-AutoresearchGitFixtureUnchanged -Fixture $fixture
    }

    It 'keeps a clean-checkout improvement as a train.py-only commit on the available experiment branch' {
        $fixture = New-AutoresearchGitFixture -Name 'clean-keep'
        $sourceTrainHash = Get-AutoresearchFixtureHash -Path (Join-Path $fixture.Root 'train.py')
        $result = Invoke-AutoresearchIteration -RepoRootPath $fixture.Root `
            -ResultsPath $fixture.ResultsPath -PerRunTimeoutMin 1

        $result.Status | Should -BeExactly 'keep'
        $result.Commit | Should -Match '^[0-9a-f]{7}$'
        $fullCommit = Get-AutoresearchFixtureGit -Root $fixture.Root -GitArgs @('rev-parse',$result.ExperimentBranch)
        $result.Commit | Should -BeExactly $fullCommit.Substring(0, 7)
        (Get-AutoresearchFixtureGit -Root $fixture.Root -GitArgs @('rev-parse',('{0}^' -f $result.ExperimentBranch))) |
            Should -BeExactly $fixture.OriginalHead
        (Get-AutoresearchFixtureGit -Root $fixture.Root -GitArgs @('diff-tree','--no-commit-id','--name-only','-r',$result.ExperimentBranch)) |
            Should -BeExactly 'train.py'
        (Get-AutoresearchFixtureGit -Root $fixture.Root -GitArgs @('show',('{0}:train.py' -f $result.ExperimentBranch))) |
            Should -BeExactly $script:FakeTrainContent
        $startingLogs = @($script:AutoresearchLogRecords | Where-Object { $_.Message -ceq 'Iteration: starting uv run train.py' })
        $startingLogs.Count | Should -Be 1
        $startingLogs[0].Extra.commit | Should -BeExactly $result.Commit
        $resultRows = [System.IO.File]::ReadAllLines($fixture.ResultsPath, [System.Text.Encoding]::UTF8)
        $resultRow = $resultRows[-1]
        ($resultRow -split "`t")[0] | Should -BeExactly $result.Commit
        (Get-AutoresearchFixtureHash -Path (Join-Path $fixture.Root 'train.py')) | Should -BeExactly $sourceTrainHash
        Test-Path -LiteralPath $result.WorktreePath | Should -BeFalse
        @($script:AutoresearchGitCalls | Where-Object { $_.GitArgs.Count -gt 0 -and $_.GitArgs[0] -ceq 'add' }).Count |
            Should -Be 1
        @($script:AutoresearchGitCalls | Where-Object { $_.GitArgs -contains 'commit' }).Count | Should -Be 1
        Assert-AutoresearchGitFixtureUnchanged -Fixture $fixture
    }

    It 'cancels before training or commit and preserves source and results bytes' {
        $fixture = New-AutoresearchGitFixture -Name 'provider-disclosure-cancelled'
        $sourceTrainPath = Join-Path $fixture.Root 'train.py'
        $sourceTrainHash = Get-AutoresearchFixtureHash -Path $sourceTrainPath
        $resultsText = "commit`tval_bpb`tmemory_gb`tstatus`tdescription`r`nbase`t0.200000`t1.0`tkeep`tsynthetic prior result`r`n"
        [System.IO.File]::WriteAllText($fixture.ResultsPath, $resultsText, (New-Object System.Text.UTF8Encoding($false)))
        $resultsHash = Get-AutoresearchFixtureHash -Path $fixture.ResultsPath
        $script:FakeDisclosureCancelled = $true

        $result = Invoke-AutoresearchIteration -RepoRootPath $fixture.Root `
            -ResultsPath $fixture.ResultsPath -PerRunTimeoutMin 1

        $result.Status | Should -BeExactly 'cancelled'
        (Get-AutoresearchFixtureHash -Path $sourceTrainPath) | Should -BeExactly $sourceTrainHash
        (Get-AutoresearchFixtureHash -Path $fixture.ResultsPath) | Should -BeExactly $resultsHash
        $script:FakeEditRoots.Count | Should -Be 1
        $script:FakeTrainingRoots.Count | Should -Be 0
        @($script:AutoresearchGitCalls | Where-Object { $_.GitArgs -contains 'commit' }).Count | Should -Be 0
        @($script:AutoresearchGitCalls | Where-Object { $_.GitArgs.Count -gt 0 -and $_.GitArgs[0] -ceq 'add' }).Count |
            Should -Be 0
        Test-Path -LiteralPath $result.WorktreePath | Should -BeFalse
        Assert-AutoresearchGitFixtureUnchanged -Fixture $fixture
    }

    It 'stops before training and retains the edited worktree when git add fails' {
        $fixture = New-AutoresearchGitFixture -Name 'git-add-failure'
        $sourceTrainHash = Get-AutoresearchFixtureHash -Path (Join-Path $fixture.Root 'train.py')
        $script:AutoresearchGitFault = 'add'

        $failureMessage = $null
        try {
            Invoke-AutoresearchIteration -RepoRootPath $fixture.Root `
                -ResultsPath $fixture.ResultsPath -PerRunTimeoutMin 1 | Out-Null
        } catch {
            $failureMessage = $_.Exception.Message
        }

        $failureMessage | Should -Match 'git add -- train.py'
        $failureMessage | Should -Match 'exit code 17'
        $failureMessage | Should -Match 'retained for review'
        $failureMessage | Should -Not -Match 'TEST_ONLY_SECRET'
        $script:FakeTrainingRoots.Count | Should -Be 0
        Test-Path -LiteralPath $fixture.ResultsPath | Should -BeFalse
        @($script:AutoresearchGitCalls | Where-Object { $_.GitArgs -contains 'commit' }).Count | Should -Be 0
        @($script:AutoresearchLogRecords | Where-Object { $_.Message -match 'TEST_ONLY_SECRET' }).Count | Should -Be 0

        $retainedWorktrees = @(Get-ChildItem -LiteralPath (Join-Path $fixture.Root 'worktrees') -Directory -Filter 'iteration-*')
        $retainedWorktrees.Count | Should -Be 1
        $retainedTrain = [System.IO.File]::ReadAllBytes((Join-Path $retainedWorktrees[0].FullName 'train.py'))
        $expectedTrain = Get-AutoresearchIterationTrainBytes -Fixture $fixture -Content $script:FakeTrainContent
        [Convert]::ToBase64String($retainedTrain) | Should -BeExactly ([Convert]::ToBase64String($expectedTrain))
        (Get-AutoresearchFixtureGit -Root $retainedWorktrees[0].FullName -GitArgs @('rev-parse','HEAD')) |
            Should -BeExactly $fixture.OriginalHead
        (Get-AutoresearchFixtureHash -Path (Join-Path $fixture.Root 'train.py')) | Should -BeExactly $sourceTrainHash
        Assert-AutoresearchGitFixtureUnchanged -Fixture $fixture
    }

    It 'stops before training and retains the edited worktree when git commit fails' {
        $fixture = New-AutoresearchGitFixture -Name 'git-commit-failure'
        $sourceTrainHash = Get-AutoresearchFixtureHash -Path (Join-Path $fixture.Root 'train.py')
        $script:AutoresearchGitFault = 'commit'

        $failureMessage = $null
        try {
            Invoke-AutoresearchIteration -RepoRootPath $fixture.Root `
                -ResultsPath $fixture.ResultsPath -PerRunTimeoutMin 1 | Out-Null
        } catch {
            $failureMessage = $_.Exception.Message
        }

        $failureMessage | Should -Match 'git commit --allow-empty -m <description>'
        $failureMessage | Should -Match 'exit code 23'
        $failureMessage | Should -Match 'retained for review'
        $failureMessage | Should -Not -Match 'TEST_ONLY_SECRET'
        $script:FakeTrainingRoots.Count | Should -Be 0
        Test-Path -LiteralPath $fixture.ResultsPath | Should -BeFalse
        @($script:AutoresearchGitCalls | Where-Object { $_.GitArgs.Count -gt 0 -and $_.GitArgs[0] -ceq 'add' }).Count |
            Should -Be 1
        @($script:AutoresearchGitCalls | Where-Object { $_.GitArgs -contains 'commit' }).Count | Should -Be 1

        $retainedWorktrees = @(Get-ChildItem -LiteralPath (Join-Path $fixture.Root 'worktrees') -Directory -Filter 'iteration-*')
        $retainedWorktrees.Count | Should -Be 1
        (Get-AutoresearchFixtureGit -Root $retainedWorktrees[0].FullName -GitArgs @('diff','--cached','--name-only')) |
            Should -BeExactly 'train.py'
        $retainedTrain = [System.IO.File]::ReadAllBytes((Join-Path $retainedWorktrees[0].FullName 'train.py'))
        $expectedTrain = Get-AutoresearchIterationTrainBytes -Fixture $fixture -Content $script:FakeTrainContent
        [Convert]::ToBase64String($retainedTrain) | Should -BeExactly ([Convert]::ToBase64String($expectedTrain))
        $experimentBranch = Get-AutoresearchFixtureGit -Root $fixture.Root `
            -GitArgs @('for-each-ref','--format=%(refname:short)','refs/heads/autoresearch')
        $experimentBranch | Should -Match '^autoresearch/experiment-'
        (Get-AutoresearchFixtureGit -Root $fixture.Root -GitArgs @('rev-parse',$experimentBranch)) |
            Should -BeExactly $fixture.OriginalHead
        (Get-AutoresearchFixtureHash -Path (Join-Path $fixture.Root 'train.py')) | Should -BeExactly $sourceTrainHash
        Assert-AutoresearchGitFixtureUnchanged -Fixture $fixture
    }

    It 'rejects a successful git commit that leaves HEAD unchanged and keeps the edit for review' {
        $fixture = New-AutoresearchGitFixture -Name 'git-commit-no-head-advance'
        $sourceTrainHash = Get-AutoresearchFixtureHash -Path (Join-Path $fixture.Root 'train.py')
        $script:AutoresearchGitFault = 'no-head-advance'

        $failureMessage = $null
        try {
            Invoke-AutoresearchIteration -RepoRootPath $fixture.Root `
                -ResultsPath $fixture.ResultsPath -PerRunTimeoutMin 1 | Out-Null
        } catch {
            $failureMessage = $_.Exception.Message
        }

        $failureMessage | Should -Match 'succeeded without advancing HEAD'
        $failureMessage | Should -Match 'retained for review'
        $failureMessage | Should -Not -Match 'TEST_ONLY_SECRET'
        $script:FakeTrainingRoots.Count | Should -Be 0
        Test-Path -LiteralPath $fixture.ResultsPath | Should -BeFalse
        $commitCalls = @($script:AutoresearchGitCalls | Where-Object { $_.GitArgs -contains 'commit' })
        $commitCalls.Count | Should -Be 1

        $retainedWorktrees = @(Get-ChildItem -LiteralPath (Join-Path $fixture.Root 'worktrees') -Directory -Filter 'iteration-*')
        $retainedWorktrees.Count | Should -Be 1
        $retainedTrain = [System.IO.File]::ReadAllBytes((Join-Path $retainedWorktrees[0].FullName 'train.py'))
        $expectedTrain = Get-AutoresearchIterationTrainBytes -Fixture $fixture -Content $script:FakeTrainContent
        [Convert]::ToBase64String($retainedTrain) | Should -BeExactly ([Convert]::ToBase64String($expectedTrain))
        $experimentBranch = Get-AutoresearchFixtureGit -Root $fixture.Root `
            -GitArgs @('for-each-ref','--format=%(refname:short)','refs/heads/autoresearch')
        $experimentBranch | Should -Match '^autoresearch/experiment-'
        (Get-AutoresearchFixtureGit -Root $fixture.Root -GitArgs @('rev-parse',$experimentBranch)) |
            Should -BeExactly $fixture.OriginalHead
        (Get-AutoresearchFixtureHash -Path (Join-Path $fixture.Root 'train.py')) | Should -BeExactly $sourceTrainHash
        Assert-AutoresearchGitFixtureUnchanged -Fixture $fixture
    }

    It 'returns a nonzero loop result and stops retrying after a retained Git verification failure' {
        $fixture = New-AutoresearchGitFixture -Name 'git-loop-failure'
        $resultsPath = Join-Path $fixture.Root 'results.tsv'
        $baselineRow = "commit`tval_bpb`tmemory_gb`tstatus`tdescription`n$($fixture.OriginalHead.Substring(0, 7))`t0.200000`t1.0`tkeep`tbaseline"
        Set-Content -LiteralPath $resultsPath -Value $baselineRow -Encoding ASCII
        $fixture.OriginalStatus = Get-AutoresearchFixtureGit -Root $fixture.Root `
            -GitArgs @('status','--porcelain=1','--untracked-files=all')
        $resultsHash = Get-AutoresearchFixtureHash -Path $resultsPath

        $previousValues = @{}
        foreach ($name in @('RepoRoot','LogDir','MaxLoopMinutes','PerRunTimeoutMinutes','NoAiEdit','SchedulerPolicy','RunLogPath')) {
            $previousVariable = Get-Variable -Scope Script -Name $name -ErrorAction SilentlyContinue
            $previousValues[$name] = [pscustomobject]@{
                Exists = ($null -ne $previousVariable)
                Value  = if ($null -ne $previousVariable) { $previousVariable.Value } else { $null }
            }
        }
        $script:LoopFixture = $fixture
        $script:RepoRoot = $fixture.Root
        $script:LogDir = $fixture.Container
        $script:MaxLoopMinutes = 1
        $script:PerRunTimeoutMinutes = 1
        $script:NoAiEdit = $false
        $script:SchedulerPolicy = 'Interactive'
        $script:LoopIterationCalls = 0

        Mock Assert-AutoresearchSourceCheckoutClean {}
        Mock Invoke-IdlePolicyGate { return $true }
        Mock Assert-AutoresearchGeneratedCodeReviewAvailable {}
        Mock New-AutoresearchExperimentBranch {
            return [pscustomobject]@{ Name = 'autoresearch/experiment-loop-failure'; BaseCommit = $script:LoopFixture.OriginalHead }
        }
        Mock Set-WorkloadEnvironment {}
        Mock Get-RunModelIdentityMetadata {
            return [pscustomobject]@{
                schemaVersion = 1
                status        = 'resolved'
                source        = 'mock'
                id            = ('d' * 64)
                reason        = $null
            }
        }
        Mock Initialize-ResultsTsv {}
        Mock Limit-RunLogs {}
        Mock Invoke-AutoresearchIteration {
            $script:LoopIterationCalls++
            $failure = [System.InvalidOperationException]::new('Mock Git verification failure.')
            $failure.Data['AutoresearchGitVerificationFailure'] = $true
            throw $failure
        }

        try {
            $loopResult = Invoke-AutoresearchLoop
        } finally {
            foreach ($name in $previousValues.Keys) {
                if ($previousValues[$name].Exists) {
                    Set-Variable -Scope Script -Name $name -Value $previousValues[$name].Value
                } else {
                    Remove-Variable -Scope Script -Name $name -ErrorAction SilentlyContinue
                }
            }
        }

        $loopResult | Should -Be 1
        $script:LoopIterationCalls | Should -Be 1
        (Get-AutoresearchFixtureHash -Path $resultsPath) | Should -BeExactly $resultsHash
        $script:FakeTrainingRoots.Count | Should -Be 0
        Assert-AutoresearchGitFixtureUnchanged -Fixture $fixture
    }

    It 'returns a distinct failure and starts no next iteration when process-tree cleanup fails' -Tag 'Issue09' {
        $fixture = New-AutoresearchGitFixture -Name 'uncontained-process-loop'
        $resultsPath = Join-Path $fixture.Root 'results.tsv'
        $baselineRow = "commit`tval_bpb`tmemory_gb`tstatus`tdescription`r`nbase`t0.200000`t1.0`tkeep`tbaseline`r`n"
        [System.IO.File]::WriteAllText($resultsPath, $baselineRow)

        $previousValues = @{}
        foreach ($name in @('RepoRoot','LogDir','MaxLoopMinutes','PerRunTimeoutMinutes','NoAiEdit','SchedulerPolicy','RunLogPath')) {
            $previousVariable = Get-Variable -Scope Script -Name $name -ErrorAction SilentlyContinue
            $previousValues[$name] = [pscustomobject]@{
                Exists = ($null -ne $previousVariable)
                Value  = if ($null -ne $previousVariable) { $previousVariable.Value } else { $null }
            }
        }
        $script:RepoRoot = $fixture.Root
        $script:LogDir = $fixture.Container
        $script:MaxLoopMinutes = 1
        $script:PerRunTimeoutMinutes = 0
        $script:NoAiEdit = $false
        $script:SchedulerPolicy = 'Interactive'
        $script:FakeTrainingProcessMode = 'timeout'
        $script:FakeTrainingRoots = @()
        $script:FakeTreeStopCalls = 0
        $script:FakeTrainingTimeoutPid = $null
        $script:CapturedProcessCleanupWarnings = @()
        $resultsHash = Get-AutoresearchFixtureHash -Path $resultsPath

        Mock Assert-AutoresearchSourceCheckoutClean {}
        Mock Invoke-IdlePolicyGate { return $true }
        Mock Assert-AutoresearchGeneratedCodeReviewAvailable {}
        Mock Set-WorkloadEnvironment {}
        Mock Get-RunModelIdentityMetadata {
            return [pscustomobject]@{
                schemaVersion = 1
                status        = 'resolved'
                source        = 'mock'
                id            = ('d' * 64)
                reason        = $null
            }
        }
        Mock Initialize-ResultsTsv {}
        Mock Limit-RunLogs {}
        Mock Stop-AutoresearchProcessTree {
            $script:FakeTreeStopCalls++
            return [pscustomobject]@{
                Succeeded = $false
                RemainingProcessIds = @($script:FakeTrainingTimeoutPid)
            }
        }
        Mock Write-Warning {
            $script:CapturedProcessCleanupWarnings += $Message
        }

        try {
            $loopResult = Invoke-AutoresearchLoopCore
            $diagnosticPattern = 'Remaining or unverified PID\(s\): {0}' -f $script:FakeTrainingTimeoutPid

            $loopResult | Should -Be 3
            $script:FakeTreeStopCalls | Should -Be 1
            $script:FakeTrainingRoots.Count | Should -Be 1
            (Get-AutoresearchFixtureHash -Path $resultsPath) | Should -BeExactly $resultsHash
            @($script:AutoresearchLogRecords | Where-Object { $_.Message -match 'uncontained-process' -or $_.Message -match $diagnosticPattern }).Count |
                Should -BeGreaterThan 0
            @($script:CapturedProcessCleanupWarnings | Where-Object { $_ -match $diagnosticPattern }).Count |
                Should -Be 1
            @($script:AutoresearchLogRecords | Where-Object { $_.Message -ceq 'Autoresearch iteration #2 starting' }).Count |
                Should -Be 0
            @($script:AutoresearchLogRecords | Where-Object { $_.Message -ceq 'Iteration finished' }).Count | Should -Be 0
            $retainedWorktrees = @(Get-ChildItem -LiteralPath (Join-Path $fixture.Root 'worktrees') -Directory -Filter 'iteration-*')
            $retainedWorktrees.Count | Should -Be 1
        } finally {
            if ($script:FakeTrainingRoots.Count -gt 0 -and (Test-Path -LiteralPath $script:FakeTrainingRoots[0])) {
                & git -C $fixture.Root worktree remove --force $script:FakeTrainingRoots[0] 2>&1 | Out-Null
            }
            foreach ($name in $previousValues.Keys) {
                if ($previousValues[$name].Exists) {
                    Set-Variable -Scope Script -Name $name -Value $previousValues[$name].Value
                } else {
                    Remove-Variable -Scope Script -Name $name -ErrorAction SilentlyContinue
                }
            }
        }
    }

    It 'refuses to start the production loop when the source checkout is dirty' {
        $fixture = New-AutoresearchGitFixture -Name 'dirty-loop' -Dirty
        $previousRepoRoot = $script:RepoRoot
        $script:RepoRoot = $fixture.Root
        try {
            { Invoke-AutoresearchLoop } | Should -Throw '*source checkout is dirty*'
        } finally {
            $script:RepoRoot = $previousRepoRoot
        }
        Assert-AutoresearchGitFixtureUnchanged -Fixture $fixture
    }

    It 'fails closed and retains an approved candidate when the isolation session is missing' {
        $fixture = New-AutoresearchGitFixture -Name 'missing-training-isolation'
        $script:FakeTrainContent = "print('approved but uncontained candidate')"
        $script:AutoresearchIsolationSession = $null
        $failureMessage = $null

        try {
            Invoke-AutoresearchIteration -RepoRootPath $fixture.Root `
                -ResultsPath $fixture.ResultsPath -PerRunTimeoutMin 1 | Out-Null
        } catch {
            $failureMessage = $_.Exception.Message
        }

        $failureMessage | Should -Match 'no unrestricted process ran'
        $failureMessage | Should -Match 'No active Windows isolation session exists'
        $script:FakeTrainingRoots.Count | Should -Be 0
        Should -Invoke Start-AutoresearchTrainingChild -Times 0 -Exactly -Scope It
        Should -Invoke Start-Process -Times 0 -Exactly -Scope It
        $retainedWorktrees = @(Get-ChildItem -LiteralPath (Join-Path $fixture.Root 'worktrees') -Directory -Filter 'iteration-*')
        $retainedWorktrees.Count | Should -Be 1
        [System.IO.File]::ReadAllText((Join-Path $retainedWorktrees[0].FullName 'train.py'), [System.Text.Encoding]::UTF8) |
            Should -BeExactly $script:FakeTrainContent
        (Get-AutoresearchFixtureGit -Root $fixture.Root -GitArgs @('rev-parse','HEAD')) | Should -BeExactly $fixture.OriginalHead
        Assert-AutoresearchGitFixtureUnchanged -Fixture $fixture
    }

    It 'retains an approved candidate when isolation setup fails and never falls back' {
        $fixture = New-AutoresearchGitFixture -Name 'training-isolation-setup-failure'
        $script:FakeTrainContent = "print('candidate retained after setup failure')"
        Mock Start-AutoresearchTrainingChild { throw 'synthetic AppContainer setup failure' }

        $failureMessage = $null
        try {
            Invoke-AutoresearchIteration -RepoRootPath $fixture.Root `
                -ResultsPath $fixture.ResultsPath -PerRunTimeoutMin 1 | Out-Null
        } catch {
            $failureMessage = $_.Exception.Message
        }

        $failureMessage | Should -Match 'no unrestricted process ran'
        $failureMessage | Should -Match 'synthetic AppContainer setup failure'
        Should -Invoke Start-Process -Times 0 -Exactly -Scope It
        $retainedWorktrees = @(Get-ChildItem -LiteralPath (Join-Path $fixture.Root 'worktrees') -Directory -Filter 'iteration-*')
        $retainedWorktrees.Count | Should -Be 1
        [System.IO.File]::ReadAllText((Join-Path $retainedWorktrees[0].FullName 'train.py'), [System.Text.Encoding]::UTF8) |
            Should -BeExactly $script:FakeTrainContent
        (Get-AutoresearchFixtureGit -Root $fixture.Root -GitArgs @('rev-parse','HEAD')) | Should -BeExactly $fixture.OriginalHead
        Assert-AutoresearchGitFixtureUnchanged -Fixture $fixture
    }

    It 'retains a declined model edit for review and never starts uv' {
        $fixture = New-AutoresearchGitFixture -Name 'review-declined'
        $script:FakeTrainContent = "print('review candidate')"
        Mock Confirm-AutoresearchGeneratedCode { return $false }

        $failureMessage = $null
        try {
            Invoke-AutoresearchIteration -RepoRootPath $fixture.Root -ResultsPath $fixture.ResultsPath -PerRunTimeoutMin 1 | Out-Null
        } catch {
            $failureMessage = $_.Exception.Message
        }

        $failureMessage | Should -Match 'not approved; training did not run'
        $failureMessage | Should -Match 'retained for review'
        $script:FakeTrainingRoots.Count | Should -Be 0
        @($script:AutoresearchGitCalls | Where-Object { $_.GitArgs -contains 'commit' }).Count | Should -Be 0
        $retainedWorktrees = @(Get-ChildItem -LiteralPath (Join-Path $fixture.Root 'worktrees') -Directory -Filter 'iteration-*')
        $retainedWorktrees.Count | Should -Be 1
        [System.IO.File]::ReadAllText((Join-Path $retainedWorktrees[0].FullName 'train.py'), [System.Text.Encoding]::UTF8) |
            Should -BeExactly $script:FakeTrainContent
        (Get-AutoresearchFixtureGit -Root $fixture.Root -GitArgs @('rev-parse','HEAD')) | Should -BeExactly $fixture.OriginalHead
        Assert-AutoresearchGitFixtureUnchanged -Fixture $fixture
    }
}

function script:New-AutoresearchLoopTestOutcome {
    param(
        [string]$Status = 'crash',
        [switch]$Throw,
        [string]$Marker,
        [switch]$AdvanceToDeadline
    )

    return [pscustomobject]@{
        Status            = $Status
        Throw             = [bool]$Throw
        Marker            = $Marker
        AdvanceToDeadline = [bool]$AdvanceToDeadline
    }
}

Describe 'Invoke-AutoresearchLoopCore reliability' {
    BeforeEach {
        $script:LoopCorePreviousState = Get-LaunchFixtureState
        $script:LoopCoreFixture = New-AutoresearchLoopProcessFixture -Name 'loop-core-reliability'
        $script:RepoRoot = $script:LoopCoreFixture.Root
        $script:LogDir = $script:LoopCoreFixture.LogDir
        $script:RunLogPath = $null
        $script:MaxLoopMinutes = 1
        $script:MaxConsecutiveIterationFailures = 3
        $script:PerRunTimeoutMinutes = 1
        $script:NoAiEdit = $false
        $script:SchedulerPolicy = 'Interactive'
        $script:LoopFakeTime = [DateTime]::SpecifyKind([DateTime]::Parse('2026-11-06T12:00:00'), [DateTimeKind]::Utc)
        $script:LoopFakeDeadline = $script:LoopFakeTime.AddMinutes($script:MaxLoopMinutes)
        $script:LoopOutcomes = @()
        $script:LoopIterationCalls = 0
        $script:LoopBaselineFlags = @()
        $script:LoopBackoffDelays = @()
        $script:LoopLimitRunLogsCalls = 0
        $script:AutoresearchLogRecords = @()
        $script:PreviousLoopLogPath = Join-Path $script:LogDir 'previous-run.jsonl'
        [System.IO.File]::WriteAllText($script:PreviousLoopLogPath, 'previous log must remain intact')

        Mock Write-Json {
            $script:AutoresearchLogRecords += [pscustomobject]@{
                Level   = $Level
                Message = $Message
                Extra   = $Extra
            }
        }
        Mock Assert-AutoresearchSourceCheckoutClean { }
        Mock Invoke-IdlePolicyGate { return $true }
        Mock Assert-AutoresearchGeneratedCodeReviewAvailable { }
        Mock New-AutoresearchExperimentBranch {
            return [pscustomobject]@{
                Name       = 'autoresearch/experiment-loop-reliability'
                BaseCommit = 'fixture-base'
            }
        }
        Mock Set-WorkloadEnvironment { }
        Mock Get-RunModelIdentityMetadata {
            return [pscustomobject]@{
                schemaVersion = 1
                status        = 'resolved'
                source        = 'mock'
                id            = ('d' * 64)
                reason        = $null
            }
        }
        Mock Initialize-ResultsTsv { }
        Mock Limit-RunLogs { $script:LoopLimitRunLogsCalls++ }
        Mock Get-AutoresearchLoopTime { return $script:LoopFakeTime }
        Mock Start-AutoresearchLoopSleep {
            $script:LoopBackoffDelays += $Milliseconds
            $script:LoopFakeTime = $script:LoopFakeTime.AddMilliseconds($Milliseconds)
        }
        Mock Invoke-AutoresearchIteration {
            $script:LoopIterationCalls++
            $script:LoopBaselineFlags += [bool]$BaselineRun
            if ($script:LoopIterationCalls -gt $script:LoopOutcomes.Count) {
                throw 'Fake iteration sequence exhausted.'
            }
            $outcome = $script:LoopOutcomes[$script:LoopIterationCalls - 1]
            if ($outcome.AdvanceToDeadline) {
                $script:LoopFakeTime = $script:LoopFakeDeadline
            }
            if ($outcome.Throw) {
                $failure = [System.InvalidOperationException]::new('Mock iteration failure.')
                if (-not [string]::IsNullOrWhiteSpace($outcome.Marker)) {
                    $failure.Data[$outcome.Marker] = $true
                }
                throw $failure
            }
            return @{ Status = $outcome.Status; Commit = 'mocked' }
        }
    }

    AfterEach {
        if ($script:LoopCoreFixture -and (Test-Path -LiteralPath $script:LoopCoreFixture.Container -PathType Container)) {
            Remove-Item -LiteralPath $script:LoopCoreFixture.Container -Recurse -Force
        }
        Set-LaunchFixtureState -State $script:LoopCorePreviousState
    }

    It 'finishes a finite all-success loop with keep and discard counted as completed experiments' {
        $script:LoopOutcomes = @(
            (New-AutoresearchLoopTestOutcome -Status 'keep'),
            (New-AutoresearchLoopTestOutcome -Status 'discard' -AdvanceToDeadline)
        )

        $result = Invoke-AutoresearchLoopCore

        $result | Should -Be 0
        $script:LoopIterationCalls | Should -Be 2
        $script:LoopBackoffDelays.Count | Should -Be 0
        $summary = @($script:AutoresearchLogRecords | Where-Object { $_.Message -ceq "Autoresearch loop finished with status 'deadline-complete'." })
        $summary.Count | Should -Be 1
        $summary[0].Extra.attemptedIterations | Should -Be 2
        $summary[0].Extra.successfulIterations | Should -Be 2
        $summary[0].Extra.failedIterations | Should -Be 0
        $summary[0].Extra.consecutiveFailures | Should -Be 0
        $startRecord = @($script:AutoresearchLogRecords | Where-Object { $_.Message -ceq 'Starting autoresearch loop' })[0]
        $startRecord.Extra.provider | Should -BeExactly 'ollama'
        $startRecord.Extra.model | Should -BeExactly 'qwen2.5-coder:latest'
        $startRecord.Extra.modelIdentity.status | Should -BeExactly 'resolved'
        $startRecord.Extra.modelIdentity.id | Should -BeExactly ('d' * 64)
    }

    It 'returns cleanly on provider disclosure cancellation without retrying' {
        $script:LoopOutcomes = @(
            (New-AutoresearchLoopTestOutcome -Status 'cancelled'),
            (New-AutoresearchLoopTestOutcome -Status 'keep')
        )

        $result = Invoke-AutoresearchLoopCore

        $result | Should -Be 0
        $script:LoopIterationCalls | Should -Be 1
        $script:LoopBackoffDelays.Count | Should -Be 0
        $summary = @($script:AutoresearchLogRecords | Where-Object { $_.Message -ceq "Autoresearch loop finished with status 'cancelled'." })
        $summary.Count | Should -Be 1
        $summary[0].Extra.exitCode | Should -Be 0
        $summary[0].Extra.attemptedIterations | Should -Be 1
        $summary[0].Extra.successfulIterations | Should -Be 0
        $summary[0].Extra.failedIterations | Should -Be 0
    }

    It 'stops with a nonzero result when provider disclosure presentation fails' {
        $script:LoopOutcomes = @(
            (New-AutoresearchLoopTestOutcome -Throw -Marker 'AutoresearchAiPromptDisclosureFailure'),
            (New-AutoresearchLoopTestOutcome -Status 'keep')
        )

        $result = Invoke-AutoresearchLoopCore

        $result | Should -Be 1
        $script:LoopIterationCalls | Should -Be 1
        $script:LoopBackoffDelays.Count | Should -Be 0
        $summary = @($script:AutoresearchLogRecords | Where-Object { $_.Message -ceq "Autoresearch loop finished with status 'provider-disclosure-failure'." })
        $summary.Count | Should -Be 1
        $summary[0].Extra.exitCode | Should -Be 1
        $summary[0].Extra.attemptedIterations | Should -Be 1
        $summary[0].Extra.failedIterations | Should -Be 0
    }

    It 'counts valid discards as success and resets consecutive failures after mixed outcomes' {
        $script:LoopOutcomes = @(
            (New-AutoresearchLoopTestOutcome -Status 'crash'),
            (New-AutoresearchLoopTestOutcome -Status 'discard'),
            (New-AutoresearchLoopTestOutcome -Throw),
            (New-AutoresearchLoopTestOutcome -Status 'keep' -AdvanceToDeadline)
        )

        $result = Invoke-AutoresearchLoopCore

        $result | Should -Be 0
        $script:LoopIterationCalls | Should -Be 4
        $script:LoopBackoffDelays | Should -Be @(5000, 5000)
        $summary = @($script:AutoresearchLogRecords | Where-Object { $_.Message -ceq "Autoresearch loop finished with status 'deadline-complete'." })
        $summary.Count | Should -Be 1
        $summary[0].Extra.attemptedIterations | Should -Be 4
        $summary[0].Extra.successfulIterations | Should -Be 2
        $summary[0].Extra.failedIterations | Should -Be 2
        $summary[0].Extra.consecutiveFailures | Should -Be 0
    }

    It 'stops an unbounded all-failure loop at the configured threshold and preserves prior results and logs' {
        $script:MaxLoopMinutes = 0
        $script:MaxConsecutiveIterationFailures = 3
        $script:LoopOutcomes = @(
            (New-AutoresearchLoopTestOutcome -Status 'crash'),
            (New-AutoresearchLoopTestOutcome -Status 'crash'),
            (New-AutoresearchLoopTestOutcome -Status 'crash')
        )
        $resultsHash = Get-AutoresearchFixtureHash -Path $script:LoopCoreFixture.ResultsPath
        $priorLog = [System.IO.File]::ReadAllText($script:PreviousLoopLogPath)

        $result = Invoke-AutoresearchLoopCore

        $result | Should -Be 4
        $script:LoopIterationCalls | Should -Be 3
        $script:LoopBackoffDelays | Should -Be @(5000, 10000)
        (Get-AutoresearchFixtureHash -Path $script:LoopCoreFixture.ResultsPath) | Should -BeExactly $resultsHash
        [System.IO.File]::ReadAllText($script:PreviousLoopLogPath) | Should -BeExactly $priorLog
        Test-Path -LiteralPath $script:RunLogPath | Should -BeTrue
        $summary = @($script:AutoresearchLogRecords | Where-Object { $_.Message -ceq "Autoresearch loop finished with status 'failure-threshold'." })
        $summary.Count | Should -Be 1
        $summary[0].Extra.attemptedIterations | Should -Be 3
        $summary[0].Extra.successfulIterations | Should -Be 0
        $summary[0].Extra.failedIterations | Should -Be 3
        $summary[0].Extra.consecutiveFailures | Should -Be 3
    }

    It 'allows threshold minus one failures and resets the count on a valid discard' {
        $script:LoopOutcomes = @(
            (New-AutoresearchLoopTestOutcome -Status 'crash'),
            (New-AutoresearchLoopTestOutcome -Status 'crash'),
            (New-AutoresearchLoopTestOutcome -Status 'discard' -AdvanceToDeadline)
        )

        $result = Invoke-AutoresearchLoopCore

        $result | Should -Be 0
        $script:LoopIterationCalls | Should -Be 3
        $script:LoopBackoffDelays | Should -Be @(5000, 10000)
        $summary = @($script:AutoresearchLogRecords | Where-Object { $_.Message -ceq "Autoresearch loop finished with status 'deadline-complete'." })
        $summary.Count | Should -Be 1
        $summary[0].Extra.successfulIterations | Should -Be 1
        $summary[0].Extra.failedIterations | Should -Be 2
        $summary[0].Extra.consecutiveFailures | Should -Be 0
    }

    It 'returns degraded at a finite deadline when no iteration completed successfully' {
        $script:LoopOutcomes = @(
            (New-AutoresearchLoopTestOutcome -Status 'crash' -AdvanceToDeadline)
        )

        $result = Invoke-AutoresearchLoopCore

        $result | Should -Be 4
        $script:LoopIterationCalls | Should -Be 1
        $script:LoopBackoffDelays.Count | Should -Be 0
        $summary = @($script:AutoresearchLogRecords | Where-Object { $_.Message -ceq "Autoresearch loop finished with status 'deadline-no-success'." })
        $summary.Count | Should -Be 1
        $summary[0].Extra.attemptedIterations | Should -Be 1
        $summary[0].Extra.successfulIterations | Should -Be 0
        $summary[0].Extra.failedIterations | Should -Be 1
    }

    It 'returns success at the deadline after a recoverable failure followed by a keep' {
        $script:LoopOutcomes = @(
            (New-AutoresearchLoopTestOutcome -Status 'crash'),
            (New-AutoresearchLoopTestOutcome -Status 'keep' -AdvanceToDeadline)
        )

        $result = Invoke-AutoresearchLoopCore

        $result | Should -Be 0
        $script:LoopIterationCalls | Should -Be 2
        $script:LoopBackoffDelays | Should -Be @(5000)
        $summary = @($script:AutoresearchLogRecords | Where-Object { $_.Message -ceq "Autoresearch loop finished with status 'deadline-complete'." })
        $summary.Count | Should -Be 1
        $summary[0].Extra.successfulIterations | Should -Be 1
        $summary[0].Extra.failedIterations | Should -Be 1
        $summary[0].Extra.consecutiveFailures | Should -Be 0
    }

    It 'clips the exponential backoff to the deadline and caps it at sixty seconds' {
        Get-AutoresearchLoopBackoffDelayMilliseconds -ConsecutiveFailureCount 10 | Should -Be 60000
        $shortDeadline = $script:LoopFakeTime.AddMilliseconds(2000)

        $delay = Wait-AutoresearchLoopBackoff -ConsecutiveFailureCount 5 -Deadline $shortDeadline

        $delay | Should -Be 2000
        $script:LoopBackoffDelays | Should -Be @(2000)
        $script:LoopFakeTime | Should -Be $shortDeadline
    }

    It 'counts a failed baseline attempt toward the same failure threshold' {
        Remove-Item -LiteralPath $script:LoopCoreFixture.ResultsPath -Force
        $script:MaxConsecutiveIterationFailures = 1
        $script:LoopOutcomes = @((New-AutoresearchLoopTestOutcome -Throw))

        $result = Invoke-AutoresearchLoopCore

        $result | Should -Be 4
        $script:LoopIterationCalls | Should -Be 1
        $script:LoopBaselineFlags | Should -Be @($true)
        @($script:AutoresearchLogRecords | Where-Object { $_.Message -ceq 'No baseline row in results.tsv; running baseline iteration' }).Count |
            Should -Be 1
        @($script:AutoresearchLogRecords | Where-Object { $_.Message -ceq 'Autoresearch iteration #2 starting' }).Count |
            Should -Be 0
    }

    It 'stops immediately on an uncontained process result without sleeping or retrying' {
        $script:LoopOutcomes = @(
            (New-AutoresearchLoopTestOutcome -Status 'uncontained-process'),
            (New-AutoresearchLoopTestOutcome -Status 'keep')
        )

        $result = Invoke-AutoresearchLoopCore

        $result | Should -Be 3
        $script:LoopIterationCalls | Should -Be 1
        $script:LoopBackoffDelays.Count | Should -Be 0
        $summary = @($script:AutoresearchLogRecords | Where-Object { $_.Message -ceq "Autoresearch loop finished with status 'uncontained-process'." })
        $summary.Count | Should -Be 1
    }

    It 'stops immediately on an isolation failure without retrying in the active session' {
        $script:LoopOutcomes = @(
            (New-AutoresearchLoopTestOutcome -Throw -Marker 'AutoresearchIsolationFailure'),
            (New-AutoresearchLoopTestOutcome -Status 'keep')
        )

        $result = Invoke-AutoresearchLoopCore

        $result | Should -Be 5
        $script:LoopIterationCalls | Should -Be 1
        $script:LoopBackoffDelays.Count | Should -Be 0
        $summary = @($script:AutoresearchLogRecords | Where-Object { $_.Message -ceq "Autoresearch loop finished with status 'isolation-failure'." })
        $summary.Count | Should -Be 1
        $summary[0].Extra.status | Should -BeExactly 'isolation-failure'
        $summary[0].Extra.exitCode | Should -Be 5
    }

    It 'does not start another iteration when activity resumes during the previous run' {
        $script:SchedulerPolicy = 'IdleOnly'
        $script:LoopIdleState = [pscustomobject]@{
            Available = $true
            IdleMs = [int64]300000
            IdleMinutes = 5
            Reason = $null
        }
        $script:LoopIdleProviderCalls = 0
        $script:LoopMonitorFlags = @()
        $script:LoopTreeStopCalls = @()
        $idleStateProvider = {
            $script:LoopIdleProviderCalls++
            return $script:LoopIdleState
        }
        $resultsHash = Get-AutoresearchFixtureHash -Path $script:LoopCoreFixture.ResultsPath

        Mock Invoke-IdlePolicyGate {
            param($Policy, $IdleMinutes, $WaitTimeoutMinutes, $IdleStateProvider)
            return $true
        }
        Mock Invoke-AutoresearchIteration {
            param(
                $RepoRootPath,
                $ResultsPath,
                $PerRunTimeoutMin,
                $SkipAiEdit,
                $BaselineRun,
                $ExperimentBranch,
                $MonitorIdlePolicy,
                $IdleStateProvider
            )
            $script:LoopIterationCalls++
            $script:LoopBaselineFlags += [bool]$BaselineRun
            $script:LoopMonitorFlags += [bool]$MonitorIdlePolicy
            if ($script:LoopIterationCalls -eq 1) {
                $fakeProcess = [pscustomobject]@{ Id = 4321; HasExited = $false; ExitCode = $null }
                $processWaitProvider = {
                    param($Process, $WaitMilliseconds)
                    $script:LoopIdleState = [pscustomobject]@{
                        Available = $true
                        IdleMs = [int64]1000
                        IdleMinutes = 0.02
                        Reason = $null
                    }
                    return $false
                }
                $processTreeStopper = {
                    param($Process, $GraceSeconds)
                    $script:LoopTreeStopCalls += [pscustomobject]@{
                        ProcessId = $Process.Id
                        GraceSeconds = $GraceSeconds
                    }
                    return [pscustomobject]@{ Succeeded = $true; RemainingProcessIds = @() }
                }
                $waitResult = Wait-AutoresearchProcess -Process $fakeProcess -TimeoutMilliseconds 10000 `
                    -MonitorIdlePolicy:$MonitorIdlePolicy -IdleStateProvider $IdleStateProvider `
                    -ProcessWaitProvider $processWaitProvider -ProcessTreeStopper $processTreeStopper `
                    -IdleCheckIntervalMilliseconds 1
                return @{ Status = $waitResult.Outcome; Commit = 'mocked' }
            }

            $script:LoopFakeTime = $script:LoopFakeDeadline
            return @{ Status = 'discard'; Commit = 'mocked' }
        }

        $result = Invoke-AutoresearchLoopCore -IdleStateProvider $idleStateProvider

        $result | Should -Be 0
        $script:LoopIterationCalls | Should -Be 1
        $script:LoopBaselineFlags | Should -Be @($false)
        $script:LoopMonitorFlags | Should -Be @($true)
        $script:LoopIdleProviderCalls | Should -Be 3
        $script:LoopTreeStopCalls.Count | Should -Be 1
        $script:LoopTreeStopCalls[0].ProcessId | Should -Be 4321
        $script:LoopTreeStopCalls[0].GraceSeconds | Should -Be 15
        (Get-AutoresearchFixtureHash -Path $script:LoopCoreFixture.ResultsPath) | Should -BeExactly $resultsHash
        @($script:AutoresearchLogRecords | Where-Object { $_.Message -ceq 'Autoresearch iteration #2 starting' }).Count |
            Should -Be 0
        @($script:AutoresearchLogRecords | Where-Object { $_.Message -ceq "Autoresearch loop finished with status 'idle-policy-activity'." }).Count |
            Should -Be 1
    }

    It 'fails the IdleOnly loop closed when idle state becomes unavailable and cleanup is unverifiable' {
        $script:SchedulerPolicy = 'IdleOnly'
        $script:LoopIdleProviderCalls = 0
        $script:LoopMonitorFlags = @()
        $script:LoopTreeStopCalls = @()
        $idleStateProvider = {
            $script:LoopIdleProviderCalls++
            if ($script:LoopIdleProviderCalls -lt 3) {
                return [pscustomobject]@{
                    Available = $true
                    IdleMs = [int64]300000
                    IdleMinutes = 5
                    Reason = $null
                }
            }

            return [pscustomobject]@{
                Available = $false
                IdleMs = $null
                IdleMinutes = $null
                Reason = 'Windows idle detection failed.'
            }
        }
        $resultsHash = Get-AutoresearchFixtureHash -Path $script:LoopCoreFixture.ResultsPath

        Mock Invoke-IdlePolicyGate { return $true }
        Mock Invoke-AutoresearchIteration {
            param(
                $RepoRootPath,
                $ResultsPath,
                $PerRunTimeoutMin,
                $SkipAiEdit,
                $BaselineRun,
                $ExperimentBranch,
                $MonitorIdlePolicy,
                $IdleStateProvider
            )
            $script:LoopIterationCalls++
            $script:LoopMonitorFlags += [bool]$MonitorIdlePolicy
            $fakeProcess = [pscustomobject]@{ Id = 4322; HasExited = $false; ExitCode = $null }
            $processWaitProvider = { param($Process, $WaitMilliseconds) return $false }
            $processTreeStopper = {
                param($Process, $GraceSeconds)
                $script:LoopTreeStopCalls += [pscustomobject]@{
                    ProcessId = $Process.Id
                    GraceSeconds = $GraceSeconds
                }
                return [pscustomobject]@{
                    Succeeded = $false
                    RemainingProcessIds = @($Process.Id, 4323)
                }
            }
            $waitResult = Wait-AutoresearchProcess -Process $fakeProcess -TimeoutMilliseconds 10000 `
                -MonitorIdlePolicy:$MonitorIdlePolicy -IdleStateProvider $IdleStateProvider `
                -ProcessWaitProvider $processWaitProvider -ProcessTreeStopper $processTreeStopper `
                -IdleCheckIntervalMilliseconds 1
            return @{ Status = $waitResult.Outcome; Commit = 'mocked' }
        }

        $result = Invoke-AutoresearchLoopCore -IdleStateProvider $idleStateProvider

        $result | Should -Be 3
        $script:LoopIterationCalls | Should -Be 1
        $script:LoopMonitorFlags | Should -Be @($true)
        $script:LoopIdleProviderCalls | Should -Be 3
        $script:LoopTreeStopCalls.Count | Should -Be 1
        $script:LoopTreeStopCalls[0].ProcessId | Should -Be 4322
        $script:LoopTreeStopCalls[0].GraceSeconds | Should -Be 15
        (Get-AutoresearchFixtureHash -Path $script:LoopCoreFixture.ResultsPath) | Should -BeExactly $resultsHash
        @($script:AutoresearchLogRecords | Where-Object { $_.Message -ceq 'Autoresearch iteration #2 starting' }).Count |
            Should -Be 0
        $summary = @($script:AutoresearchLogRecords | Where-Object {
            $_.Message -ceq "Autoresearch loop finished with status 'uncontained-process'."
        })
        $summary.Count | Should -Be 1
        $summary[0].Extra.exitCode | Should -Be 3
    }

    It 'records an idle-policy skip as a successful zero-attempt terminal outcome' {
        Mock Invoke-IdlePolicyGate { return $false }

        $result = Invoke-AutoresearchLoopCore

        $result | Should -Be 0
        $script:LoopIterationCalls | Should -Be 0
        $summary = @($script:AutoresearchLogRecords | Where-Object { $_.Message -ceq "Autoresearch loop finished with status 'idle-policy-skipped'." })
        $summary.Count | Should -Be 1
        $summary[0].Extra.attemptedIterations | Should -Be 0
    }
}

Describe 'Invoke-AutoresearchLoop repository lock' {
    BeforeEach {
        $script:LoopLockPreviousState = Get-LaunchFixtureState
        $script:LoopLockFixtures = @()
        $script:LoopLockWorkers = @()
        $script:LoopLockWorkerRecords = @()
        $script:LoopLockRecoveryRecords = @()
        $script:AutoresearchLoopLock = $null
        Mock Assert-AutoresearchSourceCheckoutClean { }
        Mock Assert-AutoresearchGeneratedCodeReviewAvailable { }
        Mock Initialize-AutoresearchIsolationSession {
            return [pscustomobject]@{ Active = $true; ProfileName = 'pester-loop-lock-isolation' }
        }
        Mock Remove-AutoresearchIsolationSession { }
    }

    AfterEach {
        foreach ($record in $script:LoopLockWorkerRecords) {
            if (-not [string]::IsNullOrWhiteSpace($record.Paths.ReleasePath)) {
                [System.IO.File]::WriteAllText($record.Paths.ReleasePath, 'release')
            }
        }
        foreach ($worker in $script:LoopLockWorkers) {
            if ($null -ne $worker -and -not $worker.HasExited) {
                try {
                    if (-not $worker.WaitForExit(5000)) {
                        Stop-Process -Id $worker.Id -Force -ErrorAction SilentlyContinue
                        [void]$worker.WaitForExit(5000)
                    }
                } catch { }
            }
        }
        foreach ($fixture in $script:LoopLockFixtures) {
            $ownerPath = $null
            if ($fixture -and $fixture.Root -and (Test-Path -LiteralPath $fixture.Root -PathType Container)) {
                try {
                    $identity = Get-AutoresearchLoopLockIdentity -RepoRootPath $fixture.Root
                    $ownerPath = $identity.OwnerPath
                } catch { }
            }
            if ($ownerPath -and (Test-Path -LiteralPath $ownerPath -PathType Leaf)) {
                Remove-Item -LiteralPath $ownerPath -Force -ErrorAction SilentlyContinue
            }
            if ($fixture -and (Test-Path -LiteralPath $fixture.Container -PathType Container)) {
                Remove-Item -LiteralPath $fixture.Container -Recurse -Force -ErrorAction SilentlyContinue
            }
        }
        Set-LaunchFixtureState -State $script:LoopLockPreviousState
    }

    It 'lets one process own the shared repo, results, and fixed run log while a second exits busy' {
        $fixture = New-AutoresearchLoopProcessFixture -Name 'same-root-race'
        $script:LoopLockFixtures += $fixture.GitFixture
        $ownerPaths = Get-AutoresearchLoopWorkerPaths -Fixture $fixture -RunId 'owner'
        $contenderPaths = Get-AutoresearchLoopWorkerPaths -Fixture $fixture -RunId 'contender'
        $owner = Start-AutoresearchLoopWorker -Paths $ownerPaths
        $script:LoopLockWorkers += $owner
        $script:LoopLockWorkerRecords += [pscustomobject]@{ Paths = $ownerPaths }
        Wait-AutoresearchLoopWorkerReady -Process $owner -Paths $ownerPaths

        $ownerPid = [int]((Get-Content -LiteralPath $ownerPaths.ReadyPath -Raw) -split '\|')[1]
        $logHashBeforeContender = Get-AutoresearchFixtureHash -Path $fixture.RunLogPath
        $contender = Start-AutoresearchLoopWorker -Paths $contenderPaths
        $script:LoopLockWorkers += $contender
        $script:LoopLockWorkerRecords += [pscustomobject]@{ Paths = $contenderPaths }

        (Wait-AutoresearchLoopWorkerExit -Process $contender -Paths $contenderPaths) | Should -Be 2
        $contenderOutput = Get-Content -LiteralPath $contenderPaths.StdOutPath -Raw
        $contenderOutput | Should -Match 'Autoresearch loop busy'
        $contenderOutput | Should -Match "PID $ownerPid"
        (Get-AutoresearchFixtureHash -Path $fixture.RunLogPath) | Should -BeExactly $logHashBeforeContender
        $owner.HasExited | Should -BeFalse

        [System.IO.File]::WriteAllText($ownerPaths.ReleasePath, 'release')
        (Wait-AutoresearchLoopWorkerExit -Process $owner -Paths $ownerPaths) | Should -Be 0

        $aiCalls = [System.IO.File]::ReadAllLines($fixture.AiCallsPath)
        $aiCalls.Count | Should -Be 1
        $aiCalls[0] | Should -Match '^owner\|'
        $gitMutations = [System.IO.File]::ReadAllLines($fixture.GitMutationsPath)
        $gitMutations.Count | Should -Be 1
        $gitMutations[0] | Should -Match '^owner\|branch\|'
        $branchOutput = Get-AutoresearchFixtureGit -Root $fixture.Root `
            -GitArgs @('for-each-ref','--format=%(refname:short)','refs/heads/autoresearch/lock-test-owner')
        @($branchOutput -split "`r?`n" | Where-Object { -not [string]::IsNullOrWhiteSpace($_) }).Count | Should -Be 1

        $resultRows = [System.IO.File]::ReadAllLines($fixture.ResultsPath)
        $resultRows.Count | Should -Be 3
        foreach ($row in $resultRows) { ($row -split "`t").Count | Should -Be 5 }
        ($resultRows[2] -split "`t")[0] | Should -BeExactly 'owner'

        $logRecords = @([System.IO.File]::ReadAllLines($fixture.RunLogPath) | ForEach-Object { $_ | ConvertFrom-Json -ErrorAction Stop })
        $logRecords.Count | Should -Be 2
        @($logRecords | Select-Object -ExpandProperty ownerId -Unique) | Should -Be @('owner')
        @($logRecords | Select-Object -ExpandProperty ownerPid -Unique) | Should -Be @($ownerPid)
        Test-Path -LiteralPath $contenderPaths.ReadyPath | Should -BeFalse
    }

    It 'allows loop processes for separate repository roots to overlap and complete' {
        $firstFixture = New-AutoresearchLoopProcessFixture -Name 'separate-root-one'
        $secondFixture = New-AutoresearchLoopProcessFixture -Name 'separate-root-two'
        $script:LoopLockFixtures += @($firstFixture.GitFixture, $secondFixture.GitFixture)
        $firstPaths = Get-AutoresearchLoopWorkerPaths -Fixture $firstFixture -RunId 'first'
        $secondPaths = Get-AutoresearchLoopWorkerPaths -Fixture $secondFixture -RunId 'second'
        $first = Start-AutoresearchLoopWorker -Paths $firstPaths
        $script:LoopLockWorkers += $first
        $script:LoopLockWorkerRecords += [pscustomobject]@{ Paths = $firstPaths }
        Wait-AutoresearchLoopWorkerReady -Process $first -Paths $firstPaths
        $second = Start-AutoresearchLoopWorker -Paths $secondPaths
        $script:LoopLockWorkers += $second
        $script:LoopLockWorkerRecords += [pscustomobject]@{ Paths = $secondPaths }
        Wait-AutoresearchLoopWorkerReady -Process $second -Paths $secondPaths

        [System.IO.File]::WriteAllText($firstPaths.ReleasePath, 'release')
        [System.IO.File]::WriteAllText($secondPaths.ReleasePath, 'release')
        (Wait-AutoresearchLoopWorkerExit -Process $first -Paths $firstPaths) | Should -Be 0
        (Wait-AutoresearchLoopWorkerExit -Process $second -Paths $secondPaths) | Should -Be 0

        foreach ($entry in @(
            @{ Fixture = $firstFixture; RunId = 'first' },
            @{ Fixture = $secondFixture; RunId = 'second' }
        )) {
            [System.IO.File]::ReadAllLines($entry.Fixture.AiCallsPath).Count | Should -Be 1
            [System.IO.File]::ReadAllLines($entry.Fixture.GitMutationsPath).Count | Should -Be 1
            $rows = [System.IO.File]::ReadAllLines($entry.Fixture.ResultsPath)
            $rows.Count | Should -Be 3
            ($rows[2] -split "`t")[0] | Should -BeExactly $entry.RunId
            $records = @([System.IO.File]::ReadAllLines($entry.Fixture.RunLogPath) | ForEach-Object { $_ | ConvertFrom-Json -ErrorAction Stop })
            $records.Count | Should -Be 2
            @($records | Select-Object -ExpandProperty ownerId -Unique) | Should -Be @($entry.RunId)
        }
    }

    It 'rejects RunNow while RunLoop owns the repository and preserves the active run' {
        Assert-AutoresearchWorkloadContention -OwnerMode RunLoop -ContenderMode RunNow `
            -Name 'runloop-owner-runnow-contender'
    }

    It 'rejects RunLoop while RunNow owns the repository and preserves the active run' {
        Assert-AutoresearchWorkloadContention -OwnerMode RunNow -ContenderMode RunLoop `
            -Name 'runnow-owner-runloop-contender'
    }

    It 'releases the mutex in finally when the loop raises an unexpected exception' {
        $fixture = New-AutoresearchGitFixture -Name 'unexpected-loop-error'
        $script:LoopLockFixtures += $fixture
        $script:RepoRoot = $fixture.Root
        Mock Invoke-AutoresearchLoopCore { throw [System.InvalidOperationException]::new('synthetic loop failure') }

        { Invoke-AutoresearchLoop } | Should -Throw '*synthetic loop failure*'
        $lock = Enter-AutoresearchLoopLock -RepoRootPath $fixture.Root
        $lock.Acquired | Should -BeTrue
        Exit-AutoresearchLoopLock -Lock $lock
    }

    It 'recovers a dead owner record and reports its PID after the kernel mutex is available' {
        $fixture = New-AutoresearchLoopProcessFixture -Name 'abandoned-loop-owner'
        $script:LoopLockFixtures += $fixture.GitFixture
        $abandonedPaths = Get-AutoresearchLoopWorkerPaths -Fixture $fixture -RunId 'abandoned'
        $abandonedProcess = Start-AutoresearchLoopWorker -Paths $abandonedPaths -Mode Abandon
        $script:LoopLockWorkers += $abandonedProcess
        $script:LoopLockWorkerRecords += [pscustomobject]@{ Paths = $abandonedPaths }

        (Wait-AutoresearchLoopWorkerExit -Process $abandonedProcess -Paths $abandonedPaths) | Should -Be 86
        $abandonedOutput = Get-Content -LiteralPath $abandonedPaths.StdOutPath -Raw
        $abandonedPidMatch = [regex]::Match($abandonedOutput, 'ABANDONED_PID=(\d+)')
        $abandonedPidMatch.Success | Should -BeTrue
        $abandonedPid = [int]$abandonedPidMatch.Groups[1].Value
        $script:RepoRoot = $fixture.Root
        Mock Invoke-AutoresearchLoopCore { return 0 }
        Mock Write-Json {
            $script:LoopLockRecoveryRecords += [pscustomobject]@{
                Level = $Level
                Message = $Message
                Extra = $Extra
            }
        }

        (Invoke-AutoresearchLoop) | Should -Be 0
        $script:LoopLockRecoveryRecords.Count | Should -Be 1
        $script:LoopLockRecoveryRecords[0].Extra.staleOwnerRecovered | Should -BeTrue
        $script:LoopLockRecoveryRecords[0].Extra.staleOwnerProcessId | Should -Be $abandonedPid
        $script:LoopLockRecoveryRecords[0].Message | Should -Match 'stale autoresearch repository lock owner'
    }

    It 'acquires the shared action lock before initializing storage or running preflight' {
        $launchPath = Join-Path $PSScriptRoot '..\scripts\launch.ps1'
        $source = [System.IO.File]::ReadAllText($launchPath, [System.Text.Encoding]::UTF8)
        $mainMatch = [regex]::Match($source, '(?s)try\s*\{\s*if\s*\(\$RunNow\s+-or\s+\$RunLoop\)\s*\{(?<lockBlock>.*?)\}\s*Initialize-LauncherStorage')
        $mainMatch.Success | Should -BeTrue
        $mainMatch.Groups['lockBlock'].Value | Should -Match '\$requestedWorkload\s*=\s*if \(\$RunNow\)'
        $mainMatch.Groups['lockBlock'].Value | Should -Match 'Acquire-AutoresearchActionLock -Workload \$requestedWorkload'

        $mainStart = $mainMatch.Index
        $storagePosition = $source.IndexOf('Initialize-LauncherStorage', $mainStart, [System.StringComparison]::Ordinal)
        $preflightPosition = $source.IndexOf('Invoke-Preflight', $mainStart, [System.StringComparison]::Ordinal)
        $loopPosition = $source.IndexOf('Invoke-AutoresearchLoop', $mainStart, [System.StringComparison]::Ordinal)
        $guiActionLockPosition = $source.IndexOf('Acquire-AutoresearchActionLock -Workload $requestedWorkload', $storagePosition, [System.StringComparison]::Ordinal)
        $storagePosition | Should -BeGreaterThan $mainStart
        $guiActionLockPosition | Should -BeGreaterThan $storagePosition
        $guiActionLockPosition | Should -BeLessThan $preflightPosition
        $preflightPosition | Should -BeGreaterThan $storagePosition
        $loopPosition | Should -BeGreaterThan $preflightPosition
    }
}

Describe 'Test-ScheduleTime' {
    Context 'Hourly frequency' {
        It 'accepts every documented 10-minute offset' {
            foreach ($v in ':00',':10',':20',':30',':40',':50') {
                { Test-ScheduleTime -Frequency Hourly -Value $v } | Should -Not -Throw
            }
        }
        It 'rejects an off-grid minute value and lists the allowed set' {
            { Test-ScheduleTime -Frequency Hourly -Value ':07' } |
                Should -Throw -ExpectedMessage "*Hourly*Expected one of:*:00*"
        }
    }

    Context 'Daily frequency' {
        It 'accepts a 15-minute-aligned time' {
            { Test-ScheduleTime -Frequency Daily -Value '18:00' } | Should -Not -Throw
        }
        It 'rejects a non-aligned time' {
            { Test-ScheduleTime -Frequency Daily -Value '18:05' } | Should -Throw
        }
    }

    Context 'Weekly frequency' {
        It 'accepts a weekday name' {
            { Test-ScheduleTime -Frequency Weekly -Value 'Wednesday' } | Should -Not -Throw
        }
        It 'rejects a non-weekday value' {
            { Test-ScheduleTime -Frequency Weekly -Value 'Funday' } |
                Should -Throw -ExpectedMessage "*Weekly*"
        }
    }
}

Describe 'Get-TaskTrigger' {
    BeforeEach {
        Mock New-ScheduledTaskTrigger { return [pscustomobject]@{
            Once               = [bool]$Once
            Daily              = [bool]$Daily
            Weekly             = [bool]$Weekly
            At                 = $At
            RepetitionInterval = $RepetitionInterval
            DaysOfWeek         = $DaysOfWeek
        } }
    }

    It 'builds an Hourly trigger anchored at the chosen minute offset' {
        $script:ScheduleFrequency = 'Hourly'
        $script:ScheduleTime = ':30'
        $t = Get-TaskTrigger
        $t.Once | Should -BeTrue
        $t.At.Minute | Should -Be 30
        $t.At.Hour | Should -Be 0
        $t.RepetitionInterval | Should -Be ([timespan]::FromHours(1))
    }

    It 'builds a Daily trigger anchored at the chosen time-of-day' {
        $script:ScheduleFrequency = 'Daily'
        $script:ScheduleTime = '18:00'
        $t = Get-TaskTrigger
        $t.Daily | Should -BeTrue
        $t.At.Hour | Should -Be 18
        $t.At.Minute | Should -Be 0
    }

    It 'builds a Weekly trigger using the named day' {
        $script:ScheduleFrequency = 'Weekly'
        $script:ScheduleTime = 'Wednesday'
        $t = Get-TaskTrigger
        $t.Weekly | Should -BeTrue
        $t.DaysOfWeek | Should -Be 'Wednesday'
    }

    It 'propagates Test-ScheduleTime errors for invalid combinations' {
        $script:ScheduleFrequency = 'Hourly'
        $script:ScheduleTime = '18:00'
        { Get-TaskTrigger } | Should -Throw -ExpectedMessage "*not valid for ScheduleFrequency 'Hourly'*"
    }
}

Describe 'Scheduler policy' {
    It 'describes the interactive policy as logged-on only' {
        $p = Get-SchedulerPolicyInfo -Policy Interactive
        $p.LogonTypeName | Should -Be 'InteractiveToken'
        $p.RequiresDesktopSession | Should -BeTrue
        $p.UsesIdleGate | Should -BeFalse
        $p.Summary | Should -Match 'logged on'
    }

    It 'describes the idle-only policy with a 5 minute idle window' {
        $p = Get-SchedulerPolicyInfo -Policy IdleOnly
        $p.LogonTypeName | Should -Be 'InteractiveToken'
        $p.RequiresDesktopSession | Should -BeTrue
        $p.UsesIdleGate | Should -BeTrue
        $p.IdleDuration | Should -Be 'PT5M'
        $p.IdleWaitTimeout | Should -Be 'PT1H'
        $p.StopOnIdleEnd | Should -BeTrue
        $p.Summary | Should -Match 'rechecks before each iteration and during training'
        $p.Summary | Should -Match 'activity or unavailable idle state stops the loop'
    }

    It 'describes the unattended policy as S4U based' {
        $p = Get-SchedulerPolicyInfo -Policy Unattended
        $p.LogonTypeName | Should -Be 'S4U'
        $p.RequiresDesktopSession | Should -BeFalse
        $p.UsesIdleGate | Should -BeFalse
        $p.Summary | Should -Match 'without an active desktop session'
    }
}

function script:New-FakeTaskService {
    $task = [pscustomobject]@{
        RegistrationInfo = [pscustomobject]@{ Author = $null; Description = $null }
        Principal = [pscustomobject]@{ UserId = $null; LogonType = $null; RunLevel = $null }
        Settings = [pscustomobject]@{
            StartWhenAvailable = $false
            AllowDemandStart = $false
            DisallowStartIfOnBatteries = $true
            StopIfGoingOnBatteries = $true
            RestartCount = 0
            RestartInterval = $null
            RunOnlyIfIdle = $false
            IdleSettings = [pscustomobject]@{ IdleDuration = $null; WaitTimeout = $null; StopOnIdleEnd = $true }
        }
        Triggers = $null
        Actions = $null
    }
    $triggerCollection = [pscustomobject]@{}
    $triggerCollection | Add-Member -MemberType ScriptMethod -Name Create -Value {
        param($TriggerType)
        return [pscustomobject]@{
            StartBoundary = $null
            Repetition = [pscustomobject]@{ Interval = $null }
            DaysInterval = $null
            WeeksInterval = $null
            DaysOfWeek = $null
        }
    }
    $actionCollection = [pscustomobject]@{ Action = $null }
    $actionCollection | Add-Member -MemberType ScriptMethod -Name Create -Value {
        param($ActionType)
        $this.Action = [pscustomobject]@{ Path = $null; Arguments = $null; WorkingDirectory = $null }
        return $this.Action
    }
    $task.Triggers = $triggerCollection
    $task.Actions = $actionCollection
    $task | Add-Member -MemberType ScriptProperty -Name XmlText -Value {
        $logonType = switch ([int]$this.Principal.LogonType) {
            2 { 'S4U' }
            3 { 'InteractiveToken' }
            default { 'None' }
        }
        $runLevel = if ([int]$this.Principal.RunLevel -eq 1) { 'HighestAvailable' } else { 'LeastPrivilege' }
        $author = [System.Security.SecurityElement]::Escape([string]$this.RegistrationInfo.Author)
        $description = [System.Security.SecurityElement]::Escape([string]$this.RegistrationInfo.Description)
        $userId = [System.Security.SecurityElement]::Escape([string]$this.Principal.UserId)
        $command = [System.Security.SecurityElement]::Escape([string]$this.Actions.Action.Path)
        $arguments = [System.Security.SecurityElement]::Escape([string]$this.Actions.Action.Arguments)
        $workingDirectory = [System.Security.SecurityElement]::Escape([string]$this.Actions.Action.WorkingDirectory)
        $runOnlyIfIdle = ([bool]$this.Settings.RunOnlyIfIdle).ToString().ToLowerInvariant()
        $stopOnIdleEnd = ([bool]$this.Settings.IdleSettings.StopOnIdleEnd).ToString().ToLowerInvariant()
        $duration = [System.Security.SecurityElement]::Escape([string]$this.Settings.IdleSettings.IdleDuration)
        $waitTimeout = [System.Security.SecurityElement]::Escape([string]$this.Settings.IdleSettings.WaitTimeout)
        $restartOnFailure = ''
        if ([int]$this.Settings.RestartCount -gt 0) {
            $restartCount = [int]$this.Settings.RestartCount
            $restartInterval = [System.Security.SecurityElement]::Escape([string]$this.Settings.RestartInterval)
            $restartOnFailure = "<RestartOnFailure><Interval>$restartInterval</Interval><Count>$restartCount</Count></RestartOnFailure>"
        }
        return @"
<Task xmlns="http://schemas.microsoft.com/windows/2004/02/mit/task">
  <RegistrationInfo><Author>$author</Author><Description>$description</Description></RegistrationInfo>
  <Triggers />
  <Principals><Principal><UserId>$userId</UserId><LogonType>$logonType</LogonType><RunLevel>$runLevel</RunLevel></Principal></Principals>
  <Settings>$restartOnFailure<RunOnlyIfIdle>$runOnlyIfIdle</RunOnlyIfIdle><IdleSettings><Duration>$duration</Duration><WaitTimeout>$waitTimeout</WaitTimeout><StopOnIdleEnd>$stopOnIdleEnd</StopOnIdleEnd></IdleSettings></Settings>
  <Actions><Exec><Command>$command</Command><Arguments>$arguments</Arguments><WorkingDirectory>$workingDirectory</WorkingDirectory></Exec></Actions>
</Task>
"@
    }

    $service = [pscustomobject]@{ FakeTask = $task }
    $service | Add-Member -MemberType ScriptMethod -Name Connect -Value { }
    $service | Add-Member -MemberType ScriptMethod -Name NewTask -Value {
        param($Flags)
        return $this.FakeTask
    }
    return $service
}

Describe 'Get-TaskXml' {
    BeforeEach {
        $script:Provider = 'openai'
        $script:Model = 'gpt-4o'
        $script:OllamaHost = 'http://127.0.0.1:11434'
        $script:MaxLoopMinutes = 0
        $script:PerRunTimeoutMinutes = 10
        $script:NoAiEdit = $false
        $script:FakeTaskService = New-FakeTaskService
        Mock Register-ScheduledTask { throw 'Get-TaskXml tests must not register a real Scheduled Task.' }
        Mock Unregister-ScheduledTask { throw 'Get-TaskXml tests must not unregister a real Scheduled Task.' }
    }

    It 'emits idle-only XML with explicit cleanup behavior without registering a task' {
        $script:SchedulerPolicy = 'IdleOnly'
        $script:ScheduleFrequency = 'Daily'
        $script:ScheduleTime = '18:00'
        $xml = [xml](Get-TaskXml -TaskServiceProvider { $script:FakeTaskService })
        $ns = New-Object System.Xml.XmlNamespaceManager($xml.NameTable)
        $ns.AddNamespace('t', 'http://schemas.microsoft.com/windows/2004/02/mit/task')
        ($xml.SelectSingleNode('//t:Principals/t:Principal/t:LogonType', $ns).InnerText) | Should -Be 'InteractiveToken'
        ($xml.SelectSingleNode('//t:Settings/t:RunOnlyIfIdle', $ns).InnerText) | Should -Be 'true'
        ($xml.SelectSingleNode('//t:Settings/t:IdleSettings/t:Duration', $ns).InnerText) | Should -Be 'PT5M'
        ($xml.SelectSingleNode('//t:Settings/t:IdleSettings/t:WaitTimeout', $ns).InnerText) | Should -Be 'PT1H'
        ($xml.SelectSingleNode('//t:Settings/t:IdleSettings/t:StopOnIdleEnd', $ns).InnerText) | Should -Be 'true'
        ($xml.SelectSingleNode('//t:RegistrationInfo/t:Description', $ns).InnerText) | Should -Match 'activity or unavailable idle state stops the loop'
        ($xml.SelectSingleNode('//t:RegistrationInfo/t:Description', $ns).InnerText) | Should -Match 'bounded process-tree cleanup'
        $arguments = $xml.SelectSingleNode('//t:Actions/t:Exec/t:Arguments', $ns).InnerText
        $arguments | Should -Match '-NoGui'
        $arguments | Should -Match '-TaskSupervisor'
        $arguments | Should -Match '-SchedulerPolicy'
        $arguments | Should -Match 'IdleOnly'
        $arguments | Should -Not -Match '-EncodedCommand'
        $arguments | Should -Not -Match '-RunLoop'
        Should -Invoke Register-ScheduledTask -Times 0 -Exactly -Scope It
        Should -Invoke Unregister-ScheduledTask -Times 0 -Exactly -Scope It
    }

    It 'keeps a synthetic API key out of Scheduled Task XML' {
        $script:SchedulerPolicy = 'Interactive'
        $script:ScheduleFrequency = 'Daily'
        $script:ScheduleTime = '18:00'
        $script:ApiKey = 'synthetic-task-xml-credential-only'

        $xml = [xml](Get-TaskXml -TaskServiceProvider { $script:FakeTaskService })

        $xml.OuterXml | Should -Not -Match 'synthetic-task-xml-credential-only'
    }

    It 'uses the supplied interpreter plan for the task action' {
        $script:SchedulerPolicy = 'Interactive'
        $script:ScheduleFrequency = 'Daily'
        $script:ScheduleTime = '18:00'
        $plan = [pscustomobject]@{
            PowerShellPath      = 'C:\Windows\System32\WindowsPowerShell\v1.0\powershell.exe'
            TaskActionArguments = '-NoProfile -File launch.ps1 -NoGui -TaskSupervisor'
        }
        Mock Get-TaskLauncherPlan { throw 'The supplied plan should be reused.' }

        $xml = [xml](Get-TaskXml -Plan $plan -TaskServiceProvider { $script:FakeTaskService })
        $ns = New-Object System.Xml.XmlNamespaceManager($xml.NameTable)
        $ns.AddNamespace('t', 'http://schemas.microsoft.com/windows/2004/02/mit/task')

        ($xml.SelectSingleNode('//t:Actions/t:Exec/t:Command', $ns).InnerText) | Should -Be $plan.PowerShellPath
        ($xml.SelectSingleNode('//t:Actions/t:Exec/t:Arguments', $ns).InnerText) | Should -Be $plan.TaskActionArguments
        Should -Invoke Get-TaskLauncherPlan -Times 0 -Exactly -Scope It
    }

    It 'emits interactive XML with zero idle window' {
        $script:SchedulerPolicy = 'Interactive'
        $script:ScheduleFrequency = 'Hourly'
        $script:ScheduleTime = ':30'
        $xml = [xml](Get-TaskXml -TaskServiceProvider { $script:FakeTaskService })
        $ns = New-Object System.Xml.XmlNamespaceManager($xml.NameTable)
        $ns.AddNamespace('t', 'http://schemas.microsoft.com/windows/2004/02/mit/task')
        ($xml.SelectSingleNode('//t:Principals/t:Principal/t:LogonType', $ns).InnerText) | Should -Be 'InteractiveToken'
        ($xml.SelectSingleNode('//t:Settings/t:RunOnlyIfIdle', $ns).InnerText) | Should -Be 'false'
        ($xml.SelectSingleNode('//t:Settings/t:IdleSettings/t:Duration', $ns).InnerText) | Should -Be 'PT0M'
        ($xml.SelectSingleNode('//t:Settings/t:IdleSettings/t:WaitTimeout', $ns).InnerText) | Should -Be 'PT0M'
        ($xml.SelectSingleNode('//t:Settings/t:IdleSettings/t:StopOnIdleEnd', $ns).InnerText) | Should -Be 'true'
        ($xml.SelectSingleNode('//t:RegistrationInfo/t:Description', $ns).InnerText) | Should -Match 'Interactive'
    }

    It 'emits unattended XML with S4U logon and zero idle window' {
        $script:SchedulerPolicy = 'Unattended'
        $script:ScheduleFrequency = 'Weekly'
        $script:ScheduleTime = 'Wednesday'
        $xml = [xml](Get-TaskXml -TaskServiceProvider { $script:FakeTaskService })
        $ns = New-Object System.Xml.XmlNamespaceManager($xml.NameTable)
        $ns.AddNamespace('t', 'http://schemas.microsoft.com/windows/2004/02/mit/task')
        ($xml.SelectSingleNode('//t:Principals/t:Principal/t:LogonType', $ns).InnerText) | Should -Be 'S4U'
        ($xml.SelectSingleNode('//t:Settings/t:RunOnlyIfIdle', $ns).InnerText) | Should -Be 'false'
        ($xml.SelectSingleNode('//t:Settings/t:IdleSettings/t:Duration', $ns).InnerText) | Should -Be 'PT0M'
        ($xml.SelectSingleNode('//t:Settings/t:IdleSettings/t:WaitTimeout', $ns).InnerText) | Should -Be 'PT0M'
        ($xml.SelectSingleNode('//t:Settings/t:IdleSettings/t:StopOnIdleEnd', $ns).InnerText) | Should -Be 'true'
        ($xml.SelectSingleNode('//t:RegistrationInfo/t:Description', $ns).InnerText) | Should -Match 'Unattended'
    }

    It 'omits scheduler restart-on-failure settings for every policy' {
        foreach ($policy in @('Interactive', 'IdleOnly', 'Unattended')) {
            $script:SchedulerPolicy = $policy
            $script:ScheduleFrequency = 'Daily'
            $script:ScheduleTime = '18:00'

            $xml = [xml](Get-TaskXml -TaskServiceProvider { $script:FakeTaskService })
            $ns = New-Object System.Xml.XmlNamespaceManager($xml.NameTable)
            $ns.AddNamespace('t', 'http://schemas.microsoft.com/windows/2004/02/mit/task')

            $xml.SelectSingleNode('//t:Settings/t:RestartOnFailure', $ns) | Should -BeNullOrEmpty
            $script:FakeTaskService.FakeTask.Settings.RestartCount | Should -Be 0
            $script:FakeTaskService.FakeTask.Settings.RestartInterval | Should -BeNullOrEmpty
        }
    }
}

Describe 'Invoke-IdlePolicyGate' {
    BeforeAll {
        $script:idleNativeSampleForGate = [pscustomobject]@{
            Success       = $false
            StructureSize = [uint32]0
            LastInputTime = [uint32]0
            CurrentTick   = [uint32]0
        }
        [void](Get-ComputerIdleState -TestNativeSample $script:idleNativeSampleForGate)
        $script:idleNativeInfoSize = [Autoresearch.IdleNative]::LastInputInfoSize
    }

    BeforeEach {
        $script:captured = @()
        $script:idleNativeProbeCount = 0
        Mock Write-Json {
            param([string]$Level, [string]$Message, [hashtable]$Extra)
            $script:captured += [pscustomobject]@{ Level = $Level; Message = $Message; Extra = $Extra }
        }
    }

    It 'logs an explicit skip reason when the idle window is never reached' {
        Mock Get-ComputerIdleState {
            return [pscustomobject]@{
                Available   = $true
                IdleMs      = 0
                IdleMinutes = 0
                Reason      = $null
            }
        }
        $result = Invoke-IdlePolicyGate -Policy IdleOnly -IdleMinutes 5 -WaitTimeoutMinutes 0 -PollIntervalSeconds 0
        $result | Should -BeFalse
        @($script:captured | Where-Object { $_.Message -match 'Idle-only policy skipped' }).Count | Should -Be 1
    }

    It 'marks a false native result unavailable and skips IdleOnly' {
        $script:idleNativeSampleForGate = [pscustomobject]@{
            Success       = $false
            StructureSize = $script:idleNativeInfoSize
            LastInputTime = [uint32]100
            CurrentTick   = [uint32]900100
        }

        $state = Get-ComputerIdleState -TestNativeSample $script:idleNativeSampleForGate
        $state.Available | Should -BeFalse
        $state.IdleMs | Should -BeNullOrEmpty
        $state.Reason | Should -Be 'GetLastInputInfo returned false.'

        $provider = {
            $script:idleNativeProbeCount++
            Get-ComputerIdleState -TestNativeSample $script:idleNativeSampleForGate
        }
        $result = Invoke-IdlePolicyGate -Policy IdleOnly -IdleMinutes 5 -WaitTimeoutMinutes 1 -IdleStateProvider $provider

        $result | Should -BeFalse
        $script:idleNativeProbeCount | Should -Be 1
        @($script:captured | Where-Object { $_.Message -match 'could not be determined' }).Count | Should -Be 1
        $script:captured[1].Extra.reason | Should -Be 'GetLastInputInfo returned false.'
        $script:captured[1].Extra.reason | Should -Not -Match '[\\/]|Exception| at '
    }

    It 'reports the sanitized reason when only the final idle probe is unavailable' {
        $script:idleNativeSampleForGate = [pscustomobject]@{
            Success       = $false
            StructureSize = $script:idleNativeInfoSize
            LastInputTime = [uint32]100
            CurrentTick   = [uint32]900100
        }
        $provider = { Get-ComputerIdleState -TestNativeSample $script:idleNativeSampleForGate }

        $result = Invoke-IdlePolicyGate -Policy IdleOnly -IdleMinutes 5 -WaitTimeoutMinutes 0 -IdleStateProvider $provider

        $result | Should -BeFalse
        $skip = @($script:captured | Where-Object { $_.Message -match 'Idle-only policy skipped' })[-1]
        $skip.Message | Should -Match 'could not be determined: GetLastInputInfo returned false\.'
        $skip.Extra.reason | Should -Be 'GetLastInputInfo returned false.'
    }

    It 'rejects zero, mismatched, and future timestamps before they can satisfy IdleOnly' {
        $invalidSamples = @(
            [pscustomobject]@{
                Success       = $true
                StructureSize = $script:idleNativeInfoSize
                LastInputTime = [uint32]0
                CurrentTick   = [uint32]900000
            },
            [pscustomobject]@{
                Success       = $true
                StructureSize = [uint32]($script:idleNativeInfoSize + 4)
                LastInputTime = [uint32]100
                CurrentTick   = [uint32]900100
            },
            [pscustomobject]@{
                Success       = $true
                StructureSize = $script:idleNativeInfoSize
                LastInputTime = [uint32]900001
                CurrentTick   = [uint32]900000
            }
        )

        foreach ($sample in $invalidSamples) {
            $script:idleNativeSampleForGate = $sample
            $state = Get-ComputerIdleState -TestNativeSample $sample
            $state.Available | Should -BeFalse
            $state.IdleMs | Should -BeNullOrEmpty
            $state.Reason | Should -Be 'GetLastInputInfo returned invalid idle data.'

            $provider = { Get-ComputerIdleState -TestNativeSample $script:idleNativeSampleForGate }
            $result = Invoke-IdlePolicyGate -Policy IdleOnly -IdleMinutes 5 -WaitTimeoutMinutes 1 -IdleStateProvider $provider
            $result | Should -BeFalse
        }
    }

    It 'accepts a valid recent timestamp but does not satisfy the idle threshold' {
        $script:idleNativeSampleForGate = [pscustomobject]@{
            Success       = $true
            StructureSize = $script:idleNativeInfoSize
            LastInputTime = [uint32]599000
            CurrentTick   = [uint32]600000
        }

        $state = Get-ComputerIdleState -TestNativeSample $script:idleNativeSampleForGate
        $state.Available | Should -BeTrue
        $state.IdleMs | Should -Be 1000

        $provider = { Get-ComputerIdleState -TestNativeSample $script:idleNativeSampleForGate }
        $result = Invoke-IdlePolicyGate -Policy IdleOnly -IdleMinutes 5 -WaitTimeoutMinutes 0 -IdleStateProvider $provider
        $result | Should -BeFalse
    }

    It 'handles a wrapped tick counter and starts work only for validated long idle data' {
        $currentTick = [uint32]250000
        $idleMilliseconds = [uint32]600000
        $lastInputTime = [uint32]([uint64]4294967296 + $currentTick - $idleMilliseconds)
        $script:idleNativeSampleForGate = [pscustomobject]@{
            Success       = $true
            StructureSize = $script:idleNativeInfoSize
            LastInputTime = $lastInputTime
            CurrentTick   = $currentTick
        }

        $state = Get-ComputerIdleState -TestNativeSample $script:idleNativeSampleForGate
        $state.Available | Should -BeTrue
        $state.IdleMs | Should -Be 600000
        $state.IdleMinutes | Should -Be 10

        $provider = { Get-ComputerIdleState -TestNativeSample $script:idleNativeSampleForGate }
        $result = Invoke-IdlePolicyGate -Policy IdleOnly -IdleMinutes 5 -WaitTimeoutMinutes 1 -IdleStateProvider $provider
        $result | Should -BeTrue
    }

    It 'treats malformed native data exceptions as unavailable' {
        $script:idleNativeSampleForGate = [pscustomobject]@{
            Success       = $true
            StructureSize = $script:idleNativeInfoSize
            LastInputTime = [uint32]100
            CurrentTick   = 'not-a-tick'
        }

        $state = Get-ComputerIdleState -TestNativeSample $script:idleNativeSampleForGate
        $state.Available | Should -BeFalse
        $state.IdleMs | Should -BeNullOrEmpty
        $state.Reason | Should -Be 'Windows idle detection failed.'

        $provider = { Get-ComputerIdleState -TestNativeSample $script:idleNativeSampleForGate }
        $result = Invoke-IdlePolicyGate -Policy IdleOnly -IdleMinutes 5 -WaitTimeoutMinutes 1 -IdleStateProvider $provider
        $result | Should -BeFalse
    }

    It 'preserves Interactive and Unattended bypass behavior without probing idle state' {
        $provider = {
            $script:idleNativeProbeCount++
            Get-ComputerIdleState -TestNativeSample $script:idleNativeSampleForGate
        }

        $interactive = Invoke-IdlePolicyGate -Policy Interactive -IdleMinutes 5 -WaitTimeoutMinutes 0 -PollIntervalSeconds 0 -IdleStateProvider $provider
        $unattended = Invoke-IdlePolicyGate -Policy Unattended -IdleMinutes 5 -WaitTimeoutMinutes 0 -PollIntervalSeconds 0 -IdleStateProvider $provider

        $interactive | Should -BeTrue
        $unattended | Should -BeTrue
        $script:idleNativeProbeCount | Should -Be 0
    }
}

Describe 'Continuous IdleOnly process supervision' {
    It 'stops a fake active process tree within the cleanup grace period' {
        $script:idleProcessWaitCount = 0
        $script:idleProcessStopCalls = @()
        $process = [pscustomobject]@{ Id = 4312; HasExited = $false; ExitCode = $null }
        $idleProvider = {
            return [pscustomobject]@{
                Available = $true
                IdleMs = [int64]1000
                IdleMinutes = 0.02
                Reason = $null
            }
        }
        $processWaitProvider = {
            param($Process, $WaitMilliseconds)
            $script:idleProcessWaitCount++
            return $false
        }
        $processTreeStopper = {
            param($Process, $GraceSeconds)
            $script:idleProcessStopCalls += [pscustomobject]@{
                ProcessId = $Process.Id
                GraceSeconds = $GraceSeconds
            }
            return [pscustomobject]@{ Succeeded = $true; RemainingProcessIds = @() }
        }

        $result = Wait-AutoresearchProcess -Process $process -TimeoutMilliseconds 10000 `
            -MonitorIdlePolicy -IdleStateProvider $idleProvider -ProcessWaitProvider $processWaitProvider `
            -ProcessTreeStopper $processTreeStopper -IdleCheckIntervalMilliseconds 1

        $result.Outcome | Should -Be 'idle-policy-activity'
        $script:idleProcessWaitCount | Should -Be 1
        $script:idleProcessStopCalls.Count | Should -Be 1
        $script:idleProcessStopCalls[0].ProcessId | Should -Be 4312
        $script:idleProcessStopCalls[0].GraceSeconds | Should -Be 15
        $result.RemainingProcessIds | Should -BeNullOrEmpty
    }

    It 'fails closed and reports uncontained descendants when idle state is unavailable' {
        $process = [pscustomobject]@{ Id = 4313; HasExited = $false; ExitCode = $null }
        $idleProvider = {
            return [pscustomobject]@{
                Available = $false
                IdleMs = $null
                IdleMinutes = $null
                Reason = 'Windows idle detection failed.'
            }
        }
        $processWaitProvider = { param($Process, $WaitMilliseconds) return $false }
        $processTreeStopper = {
            param($Process, $GraceSeconds)
            return [pscustomobject]@{
                Succeeded = $false
                RemainingProcessIds = @($Process.Id, 4314)
            }
        }

        $result = Wait-AutoresearchProcess -Process $process -TimeoutMilliseconds 10000 `
            -MonitorIdlePolicy -IdleStateProvider $idleProvider -ProcessWaitProvider $processWaitProvider `
            -ProcessTreeStopper $processTreeStopper -IdleCheckIntervalMilliseconds 1

        $result.Outcome | Should -Be 'uncontained-process'
        $result.IdlePolicyStatus | Should -Be 'unavailable'
        $result.RemainingProcessIds | Should -Be @(4313, 4314)
    }

    It 'preserves Interactive and Unattended bypass behavior without probing idle state' {
        $script:idleEligibilityProbeCount = 0
        $provider = {
            $script:idleEligibilityProbeCount++
            throw 'Non-idle policy must not sample activity.'
        }

        $interactive = Get-IdlePolicyEligibility -Policy Interactive -IdleStateProvider $provider
        $unattended = Get-IdlePolicyEligibility -Policy Unattended -IdleStateProvider $provider

        $interactive.Status | Should -Be 'not-required'
        $unattended.Status | Should -Be 'not-required'
        $script:idleEligibilityProbeCount | Should -Be 0
    }
}

Describe 'Register-LauncherTask' {
    BeforeEach {
        $script:Provider = 'ollama'
        $script:SchedulerPolicy = 'Interactive'
        $script:ScheduleFrequency = 'Daily'
        $script:ScheduleTime = '18:00'
        $script:registerCount = 0
        $script:unregisterCount = 0
        $script:historyCount = 0
        $script:registeredTaskProbes = 0
        $script:taskStore = @{}
        $script:targetTaskKey = "$($script:TaskPath)|$($script:TaskName)"
        $script:registrationForceValues = @()
        $script:registrationTargets = @()
        Mock Write-Json { }
        Mock Initialize-LauncherStorage { }
        Mock Get-TaskXml {
            param([psobject]$Plan)
            return '<Task />'
        }
        Mock Enable-TaskHistoryLog { $script:historyCount++ }
        Mock Export-ScheduledTask {
            return $script:taskStore[$script:targetTaskKey]
        }
        Mock Register-ScheduledTask {
            param([string]$TaskName, [string]$TaskPath, [string]$Xml, [switch]$Force)
            $script:registerCount++
            $script:registrationForceValues += [bool]$Force
            $script:registrationTargets += "$TaskPath|$TaskName"
            $script:taskStore["$TaskPath|$TaskName"] = $Xml
        }
        Mock Unregister-ScheduledTask {
            param([string]$TaskPath, [string]$TaskName)
            $script:unregisterCount++
            [void]$script:taskStore.Remove("$TaskPath|$TaskName")
        }
        Mock Get-RegisteredLauncherTask {
            $script:registeredTaskProbes++
            if (-not $script:taskStore.ContainsKey($script:targetTaskKey)) { return $null }
            return [pscustomobject]@{
                TaskPath = $script:TaskPath
                TaskName = $script:TaskName
            }
        }
    }

    It 'replaces an existing task instead of duplicating it on repeated registration' {
        $script:SchedulerPolicy = 'IdleOnly'
        $script:ScheduleFrequency = 'Daily'
        $script:ScheduleTime = '18:00'
        Register-LauncherTask
        Register-LauncherTask
        $script:registerCount | Should -Be 2
        $script:unregisterCount | Should -Be 0
        $script:historyCount | Should -Be 2
        $script:taskStore.Count | Should -Be 1
        $script:registrationForceValues[0] | Should -BeFalse
        $script:registrationForceValues[1] | Should -BeTrue
        $script:registrationTargets | Should -Be @($script:targetTaskKey, $script:targetTaskKey)
    }

    It 'leaves an existing task unchanged when XML generation fails' {
        $oldTaskXml = '<Task><Actions><Exec><Command>old-launcher.exe</Command></Exec></Actions>' +
            '<Triggers><CalendarTrigger /></Triggers></Task>'
        $script:taskStore[$script:targetTaskKey] = $oldTaskXml
        Mock Get-TaskXml { throw 'simulated XML generation failure' }

        { Register-LauncherTask } | Should -Throw -ExpectedMessage '*simulated XML generation failure*'

        $script:taskStore[$script:targetTaskKey] | Should -BeExactly $oldTaskXml
        $script:registerCount | Should -Be 0
        $script:unregisterCount | Should -Be 0
        Should -Invoke Export-ScheduledTask -Times 0 -Exactly -Scope It
    }

    It 'leaves an existing task unchanged when generated XML is invalid' {
        $oldTaskXml = '<Task><Actions><Exec><Command>old-launcher.exe</Command></Exec></Actions></Task>'
        $script:taskStore[$script:targetTaskKey] = $oldTaskXml
        Mock Get-TaskXml { return '<Task' }

        { Register-LauncherTask } | Should -Throw -ExpectedMessage '*scheduled task XML is invalid*'

        $script:taskStore[$script:targetTaskKey] | Should -BeExactly $oldTaskXml
        $script:registerCount | Should -Be 0
        $script:unregisterCount | Should -Be 0
        Should -Invoke Export-ScheduledTask -Times 0 -Exactly -Scope It
    }

    It 'leaves an existing task unchanged when its rollback export fails' {
        $oldTaskXml = '<Task><Actions><Exec><Command>old-launcher.exe</Command></Exec></Actions></Task>'
        $script:taskStore[$script:targetTaskKey] = $oldTaskXml
        Mock Export-ScheduledTask { throw 'simulated task export failure' }

        { Register-LauncherTask } | Should -Throw -ExpectedMessage '*could not be exported for safe replacement*'

        $script:taskStore[$script:targetTaskKey] | Should -BeExactly $oldTaskXml
        $script:registerCount | Should -Be 0
        $script:unregisterCount | Should -Be 0
    }

    It 'restores the existing definition when replacement registration fails' {
        $oldTaskXml = '<Task><Actions><Exec><Command>old-launcher.exe</Command></Exec></Actions>' +
            '<Triggers><CalendarTrigger><ScheduleByDay /></CalendarTrigger></Triggers>' +
            '<Settings><MultipleInstancesPolicy>IgnoreNew</MultipleInstancesPolicy></Settings></Task>'
        $newTaskXml = '<Task><Actions><Exec><Command>new-launcher.exe</Command></Exec></Actions>' +
            '<Triggers><CalendarTrigger /></Triggers></Task>'
        $script:newTaskXml = $newTaskXml
        $script:taskStore[$script:targetTaskKey] = $oldTaskXml
        Mock Get-TaskXml { return $script:newTaskXml }
        Mock Register-ScheduledTask {
            param([string]$TaskName, [string]$TaskPath, [string]$Xml, [switch]$Force)
            $script:registerCount++
            $script:registrationForceValues += [bool]$Force
            $script:registrationTargets += "$TaskPath|$TaskName"
            $script:taskStore["$TaskPath|$TaskName"] = $Xml
            if ($Xml -eq $script:newTaskXml) { throw 'simulated replacement registration failure' }
        }

        $message = $null
        try { Register-LauncherTask } catch { $message = $_.Exception.Message }

        $message | Should -Match 'previous task definition was restored'
        $script:taskStore[$script:targetTaskKey] | Should -BeExactly $oldTaskXml
        $script:registerCount | Should -Be 2
        $script:unregisterCount | Should -Be 0
        $script:registrationForceValues | Should -Be @($true, $true)
        $script:registrationTargets | Should -Be @($script:targetTaskKey, $script:targetTaskKey)
    }

    It 'returns a distinct exit code when replacement rollback fails' {
        $oldTaskXml = '<Task><Actions><Exec><Command>old-launcher.exe</Command></Exec></Actions>' +
            '<Triggers><CalendarTrigger /></Triggers></Task>'
        $newTaskXml = '<Task><Actions><Exec><Command>new-launcher.exe</Command></Exec></Actions></Task>'
        $script:newTaskXml = $newTaskXml
        $script:taskStore[$script:targetTaskKey] = $oldTaskXml
        Mock Get-TaskXml { return $script:newTaskXml }
        Mock Register-ScheduledTask {
            param([string]$TaskName, [string]$TaskPath, [string]$Xml, [switch]$Force)
            $script:registerCount++
            $script:taskStore["$TaskPath|$TaskName"] = $Xml
            throw 'simulated scheduler rejection'
        }

        $errorRecord = $null
        try { Register-LauncherTask } catch { $errorRecord = $_ }

        $errorRecord.Exception.Message | Should -Match 'replacement failed and rollback failed'
        $errorRecord.Exception.Data['FailureCode'] | Should -BeExactly 'ScheduledTaskRollbackFailed'
        (Get-LauncherErrorExitCode -ErrorRecord $errorRecord) | Should -Be 2
        $script:registerCount | Should -Be 2
        $script:unregisterCount | Should -Be 0
    }

    It 'updates only the configured task on successful replacement' {
        $oldTaskXml = '<Task><Actions><Exec><Command>old-launcher.exe</Command></Exec></Actions></Task>'
        $newTaskXml = '<Task><Actions><Exec><Command>new-launcher.exe</Command></Exec></Actions></Task>'
        $script:newTaskXml = $newTaskXml
        $otherTaskKey = '\\Other\\|UnrelatedTask'
        $otherTaskXml = '<Task><Actions><Exec><Command>unrelated.exe</Command></Exec></Actions></Task>'
        $script:taskStore[$script:targetTaskKey] = $oldTaskXml
        $script:taskStore[$otherTaskKey] = $otherTaskXml
        Mock Get-TaskXml { return $script:newTaskXml }

        Register-LauncherTask

        $script:taskStore[$script:targetTaskKey] | Should -BeExactly $newTaskXml
        $script:taskStore[$otherTaskKey] | Should -BeExactly $otherTaskXml
        $script:taskStore.Count | Should -Be 2
        $script:registerCount | Should -Be 1
        $script:unregisterCount | Should -Be 0
        $script:registrationForceValues[0] | Should -BeTrue
        $script:registrationTargets | Should -Be @($script:targetTaskKey)
    }

    It 'refuses to replace a same-named task in another folder' {
        $otherTaskKey = '\\Legacy\\|Autoresearch-Train'
        $oldTaskXml = '<Task><Actions><Exec><Command>old-launcher.exe</Command></Exec></Actions></Task>'
        $script:taskStore[$otherTaskKey] = $oldTaskXml
        Mock Get-RegisteredLauncherTask {
            return [pscustomobject]@{ TaskPath = '\\Legacy\\'; TaskName = $script:TaskName }
        }

        { Register-LauncherTask } | Should -Throw -ExpectedMessage '*exists outside the configured task path*'

        $script:taskStore[$otherTaskKey] | Should -BeExactly $oldTaskXml
        $script:registerCount | Should -Be 0
        $script:unregisterCount | Should -Be 0
    }

    It 'refuses before changing an existing task when no compatible interpreter is available' {
        $script:taskStore[$script:targetTaskKey] = `
            '<Task><Actions><Exec><Command>old-launcher.exe</Command></Exec></Actions></Task>'
        $originalTaskXml = $script:taskStore[$script:targetTaskKey]
        Mock Get-PwshExePath {
            throw 'No compatible PowerShell executable was found. Install PowerShell 7 (pwsh.exe) or use Windows PowerShell 5.1 (powershell.exe).'
        }

        { Register-LauncherTask } | Should -Throw -ExpectedMessage '*No compatible PowerShell executable was found*'
        $script:unregisterCount | Should -Be 0
        $script:registerCount | Should -Be 0
        $script:historyCount | Should -Be 0
        $script:registeredTaskProbes | Should -Be 0
        $script:taskStore[$script:targetTaskKey] | Should -BeExactly $originalTaskXml
    }

    It 'refuses GUI-only cloud registration before replacing an existing task' -Tag 'Issue02' {
        $script:Provider = 'openai'
        $script:ApiKey = 'synthetic-issue02-key'
        $script:SchedulerPolicy = 'Interactive'
        $script:ScheduleFrequency = 'Daily'
        $script:ScheduleTime = '18:00'
        Mock Initialize-LauncherStorage { }
        Mock Get-CurrentWindowsUserSid { return 'S-1-5-21-100-200-300-1001' }
        Mock Read-WindowsGenericCredential { return $null }
        Mock Get-TaskLauncherPlan {
            return [pscustomobject]@{
                PowerShellPath = 'powershell.exe'
                TaskActionArguments = '-NoProfile -File launch.ps1 -NoGui -TaskSupervisor'
            }
        }
        Mock Get-RegisteredLauncherTask {
            return [pscustomobject]@{ TaskPath = $script:TaskPath; TaskName = $script:TaskName }
        }

        { Register-LauncherTask } | Should -Throw -ExpectedMessage '*Windows Credential Manager*'

        Should -Invoke Unregister-ScheduledTask -Times 0 -Exactly -Scope It
        Should -Invoke Register-ScheduledTask -Times 0 -Exactly -Scope It
        $script:registeredTaskProbes | Should -Be 0
        $script:historyCount | Should -Be 0
    }

    It 'registers a cloud task from the matching secure store without serializing its key' -Tag 'Issue02' {
        $script:Provider = 'openai'
        $script:ApiKey = 'synthetic-issue02-key'
        $script:SchedulerPolicy = 'IdleOnly'
        $script:ScheduleFrequency = 'Daily'
        $script:ScheduleTime = '18:00'
        $script:DefaultsPath = Join-Path $TestDrive 'issue02-launch.json'
        $script:LegacyDefaultsPath = Join-Path $TestDrive 'legacy-launch.json'
        $script:credentialRegisterLogs = @()
        $script:credentialRegisterXml = $null
        $script:credentialRegisterPlan = $null
        Mock Initialize-LauncherStorage { }
        Mock Get-CurrentWindowsUserSid { return 'S-1-5-21-100-200-300-1001' }
        Mock Read-WindowsGenericCredential {
            return [pscustomobject]@{
                Target = 'myTech.Today/autoresearch-win-rtx-scheduled/openai'
                UserName = 'S-1-5-21-100-200-300-1001'
                Secret = 'synthetic-issue02-key'
                Persistence = 2
            }
        }
        Mock Get-PwshExePath { return 'C:\Program Files\PowerShell\7\pwsh.exe' }
        Mock Get-RegisteredLauncherTask { return $null }
        Mock Get-TaskXml {
            param([psobject]$Plan)
            $script:credentialRegisterPlan = $Plan
            return '<Task><Arguments>-NoGui -TaskSupervisor</Arguments></Task>'
        }
        Mock Register-ScheduledTask {
            param([string]$TaskName, [string]$TaskPath, [string]$Xml)
            $script:registerCount++
            $script:credentialRegisterXml = $Xml
        }
        Mock Write-Json {
            param([string]$Level, [string]$Message, [hashtable]$Extra)
            $script:credentialRegisterLogs += (ConvertTo-Json -InputObject @{ Level = $Level; Message = $Message; Extra = $Extra } -Depth 10 -Compress)
        }
        Mock Ensure-LauncherDirectoryAcl { }

        Save-LaunchDefaults -Values @{
            Provider = $script:Provider
            Model = 'gpt-4o'
            ApiKey = 'synthetic-issue02-key'
        }
        Register-LauncherTask

        $script:registerCount | Should -Be 1
        $script:unregisterCount | Should -Be 0
        $script:credentialRegisterXml | Should -Not -Match 'synthetic-issue02-key'
        $script:credentialRegisterPlan.TaskActionArguments | Should -Not -Match 'synthetic-issue02-key'
        $script:credentialRegisterPlan.WorkloadArguments | Should -Not -Match 'synthetic-issue02-key'
        ($script:credentialRegisterLogs -join "`n") | Should -Not -Match 'synthetic-issue02-key'
        (Get-Content -LiteralPath $script:DefaultsPath -Raw) | Should -Not -Match 'synthetic-issue02-key'
    }
}

Describe 'Scheduled provider credential lookup' -Tag 'Issue02' {
    BeforeEach {
        $script:credentialSid = 'S-1-5-21-100-200-300-1001'
        $script:credentialFixture = [pscustomobject]@{
            Target = 'myTech.Today/autoresearch-win-rtx-scheduled/openai'
            UserName = $script:credentialSid
            Secret = 'synthetic-scheduled-provider-key'
            Persistence = 2
        }
        Mock Get-CurrentWindowsUserSid { return $script:credentialSid }
        Mock Read-WindowsGenericCredential { return $script:credentialFixture }
    }

    It 'uses a provider-specific target and accepts a persistent credential tagged for the current SID' {
        $target = Get-ScheduledCredentialTarget -ProviderName openai
        $target | Should -Be 'myTech.Today/autoresearch-win-rtx-scheduled/openai'

        $credential = Get-ScheduledProviderCredential -ProviderName openai -SchedulerPolicy Interactive

        $credential.Target | Should -Be $target
        $credential.PrincipalSid | Should -Be $script:credentialSid
        $credential.Credential.UserName | Should -Be $script:credentialSid
        $credential.Credential.GetNetworkCredential().Password | Should -Be 'synthetic-scheduled-provider-key'
        $script:credentialFixture.Secret | Should -BeNullOrEmpty
        Should -Invoke Read-WindowsGenericCredential -Times 1 -Exactly -Scope It -ParameterFilter {
            $Target -eq 'myTech.Today/autoresearch-win-rtx-scheduled/openai'
        }
    }

    It 'rejects an entry tagged for a different Windows SID' {
        $script:credentialFixture.UserName = 'S-1-5-21-900-800-700-600'

        { Get-ScheduledProviderCredential -ProviderName openai -SchedulerPolicy IdleOnly } |
            Should -Throw -ExpectedMessage '*matching persistent openai credential*for Windows SID*'
        $script:credentialFixture.Secret | Should -BeNullOrEmpty
    }

    It 'rejects a session-only credential' {
        $script:credentialFixture.Persistence = 1

        { Get-ScheduledProviderCredential -ProviderName openai -SchedulerPolicy IdleOnly } |
            Should -Throw -ExpectedMessage '*matching persistent openai credential*'
        $script:credentialFixture.Secret | Should -BeNullOrEmpty
    }

    It 'rejects cloud credentials with Unattended S4U before reading the store' {
        { Get-ScheduledProviderCredential -ProviderName openai -SchedulerPolicy Unattended } |
            Should -Throw -ExpectedMessage '*S4U*network*Interactive or IdleOnly*'

        Should -Invoke Read-WindowsGenericCredential -Times 0 -Exactly -Scope It
    }

    It 'does not look up a cloud credential for Ollama' {
        Get-ScheduledProviderCredential -ProviderName ollama -SchedulerPolicy Unattended |
            Should -BeNullOrEmpty

        Should -Invoke Read-WindowsGenericCredential -Times 0 -Exactly -Scope It
    }
}

Describe 'Native Windows Credential Manager reader' -Tag 'Issue02' {
    It 'reads a unique absent target as missing without creating or exposing a credential' {
        $target = 'myTech.Today/autoresearch-win-rtx-scheduled/probe-' + [guid]::NewGuid().ToString('N')

        Read-WindowsGenericCredential -Target $target | Should -BeNullOrEmpty
    }
}

Describe 'Launcher plan' {
    It 'forwards the scheduler policy into the supervisor and worker launch arguments' {
        $script:SchedulerPolicy = 'Unattended'
        $script:ScheduleFrequency = 'Weekly'
        $script:ScheduleTime = 'Wednesday'
        $script:Provider = 'ollama'
        $script:Model = 'qwen2.5-coder:latest'
        $script:MaxLoopMinutes = 0
        $script:MaxConsecutiveIterationFailures = 3
        $script:PerRunTimeoutMinutes = 10
        Mock Get-PwshExePath { return 'C:\Program Files\PowerShell\7\pwsh.exe' }
        $plan = Get-TaskLauncherPlan
        $plan.PowerShellPath | Should -Be 'C:\Program Files\PowerShell\7\pwsh.exe'
        $plan.InnerArgList | Should -Contain '-SchedulerPolicy'
        $plan.InnerArgList | Should -Contain 'Unattended'
        $plan.InnerArgList | Should -Contain '-RunLoop'
        $plan.TaskActionArguments | Should -Match '-TaskSupervisor'
        $plan.TaskActionArguments | Should -Not -Match '-RunLoop'
        $plan.TaskActionCommand | Should -Match '-TaskSupervisor'
        $plan.TaskActionCommand | Should -Match "^'C:\\Program Files\\PowerShell\\7\\pwsh\.exe'"
        $plan.WorkloadCommand | Should -Match "^'C:\\Program Files\\PowerShell\\7\\pwsh\.exe'"
        $plan.WorkloadCommand | Should -Match '-RunLoop'
        $plan.TaskLaunchStatePath | Should -Match 'autoresearch-task-launch\.json$'

        $expectedCommonArgs = @(
            '-Provider', 'ollama',
            '-Model', 'qwen2.5-coder:latest',
            '-SchedulerPolicy', 'Unattended',
            '-MaxLoopMinutes', 0,
            '-MaxConsecutiveIterationFailures', 3,
            '-PerRunTimeoutMinutes', 10,
            '-OllamaHost', 'http://127.0.0.1:11434'
        )
        $expectedInnerArgs = @('-NoProfile', '-ExecutionPolicy', 'Bypass', '-File', $script:CanonicalScript, '-NoGui', '-RunLoop') + $expectedCommonArgs
        $expectedTaskArgs = @('-NoProfile', '-ExecutionPolicy', 'Bypass', '-File', $script:CanonicalScript, '-NoGui', '-TaskSupervisor') + $expectedCommonArgs
        $plan.InnerArgList | Should -Be $expectedInnerArgs
        $plan.TaskActionArgList | Should -Be $expectedTaskArgs
    }

    It 'uses the selected Windows PowerShell fallback for both task actions' {
        $script:SchedulerPolicy = 'Interactive'
        $script:ScheduleFrequency = 'Daily'
        $script:ScheduleTime = '18:00'
        $script:Provider = 'ollama'
        $script:Model = 'qwen2.5-coder:latest'
        $script:MaxLoopMinutes = 0
        $script:PerRunTimeoutMinutes = 10
        Mock Get-PwshExePath { return 'C:\WINDOWS\System32\WindowsPowerShell\v1.0\powershell.exe' }

        $plan = Get-TaskLauncherPlan

        $plan.PowerShellPath | Should -Be 'C:\WINDOWS\System32\WindowsPowerShell\v1.0\powershell.exe'
        $plan.TaskActionCommand | Should -Match "^'C:\\WINDOWS\\System32\\WindowsPowerShell\\v1\.0\\powershell\.exe'"
        $plan.WorkloadCommand | Should -Match "^'C:\\WINDOWS\\System32\\WindowsPowerShell\\v1\.0\\powershell\.exe'"
    }
}

Describe 'PowerShell runtime compatibility' {
    It 'uses the platform helper under StrictMode for command-line lookup' {
        Mock Test-WindowsHost { return $false }

        $commandLine = & {
            Set-StrictMode -Version Latest
            Get-CurrentProcessCommandLine
        }

        $commandLine | Should -BeNullOrEmpty
        Should -Invoke Test-WindowsHost -Times 1 -Exactly -Scope It
    }

    It 'returns the current process command line under StrictMode on Windows' {
        Mock Test-WindowsHost { return $true }
        Mock Get-CimInstance {
            return [pscustomobject]@{ CommandLine = 'powershell.exe -NoProfile -File launch.ps1' }
        }

        $commandLine = & {
            Set-StrictMode -Version Latest
            Get-CurrentProcessCommandLine
        }

        $commandLine | Should -Be 'powershell.exe -NoProfile -File launch.ps1'
    }

    It 'prefers an existing PowerShell 7 executable' {
        $script:preferredInterpreterPath = Join-Path $TestDrive 'PowerShell 7\pwsh.exe'
        New-Item -ItemType Directory -Path (Split-Path -Parent $script:preferredInterpreterPath) -Force | Out-Null
        New-Item -ItemType File -Path $script:preferredInterpreterPath | Out-Null
        Mock Test-WindowsHost { return $true }
        Mock Get-Command {
            return [pscustomobject]@{ Source = $script:preferredInterpreterPath }
        } -ParameterFilter { $Name -eq 'pwsh.exe' }

        Get-PwshExePath | Should -Be $script:preferredInterpreterPath
    }

    It 'falls back to an existing Windows PowerShell executable when pwsh is absent' {
        $script:fallbackInterpreterPath = Join-Path $TestDrive 'Windows PowerShell\powershell.exe'
        New-Item -ItemType Directory -Path (Split-Path -Parent $script:fallbackInterpreterPath) -Force | Out-Null
        New-Item -ItemType File -Path $script:fallbackInterpreterPath | Out-Null
        Mock Test-WindowsHost { return $true }
        Mock Get-Command { return $null } -ParameterFilter { $Name -in @('pwsh.exe', 'pwsh') }
        Mock Get-Command {
            return [pscustomobject]@{ Source = $script:fallbackInterpreterPath }
        } -ParameterFilter { $Name -eq 'powershell.exe' }

        Get-PwshExePath | Should -Be $script:fallbackInterpreterPath
    }

    It 'reports an actionable error when no compatible executable exists' {
        Mock Test-WindowsHost { return $true }
        Mock Get-Command { return $null } -ParameterFilter {
            $Name -in @('pwsh.exe', 'pwsh', 'powershell.exe', 'powershell')
        }

        { Get-PwshExePath } | Should -Throw -ExpectedMessage '*Install PowerShell 7 (pwsh.exe) or use Windows PowerShell 5.1 (powershell.exe)*'
    }
}

Describe 'Launcher ACL hardening' {
    BeforeEach {
        $script:LauncherAclStatus = @{}
        $script:LauncherAclFailure = $null
    }

    AfterEach {
        $script:LauncherAclFailure = $null
        $script:LauncherAclStatus = @{}
    }

    It 'creates log, task-state, and per-user configuration directories with explicit readable ACLs' {
        if (-not (Test-WindowsHost)) {
            Set-ItResult -Skipped -Because 'The launcher ACL policy is Windows-specific.'
            return
        }

        $root = New-TestRoot 'launcher-acl'
        $script:LogDir = Join-Path $root 'logs'
        $script:AggregateLog = Join-Path $script:LogDir 'autoresearch.jsonl'
        $stateDirectory = Join-Path $root 'task-state'
        $script:TaskLaunchStatePath = Join-Path $stateDirectory 'autoresearch-task-launch.json'
        $configDirectory = Join-Path $root 'per-user-config'
        $script:DefaultsPath = Join-Path $configDirectory 'launch.json'
        $script:LegacyDefaultsPath = Join-Path $root 'scripts\launch.json'

        Mock Test-WindowsHost { return $true }
        $script:hardenedAclFixture = [System.Security.AccessControl.DirectorySecurity]::new()
        $fixturePrincipals = @(Get-LauncherAclPrincipals)
        $script:hardenedAclFixture.SetOwner($fixturePrincipals[0])
        $script:hardenedAclFixture.SetAccessRuleProtection($true, $false)
        $fixtureInheritance = [System.Security.AccessControl.InheritanceFlags]::ContainerInherit -bor
            [System.Security.AccessControl.InheritanceFlags]::ObjectInherit
        foreach ($principal in $fixturePrincipals) {
            $fixtureRule = [System.Security.AccessControl.FileSystemAccessRule]::new(
                $principal,
                [System.Security.AccessControl.FileSystemRights]::FullControl,
                $fixtureInheritance,
                [System.Security.AccessControl.PropagationFlags]::None,
                [System.Security.AccessControl.AccessControlType]::Allow
            )
            $script:hardenedAclFixture.AddAccessRule($fixtureRule)
        }
        Mock Get-Acl { return $script:hardenedAclFixture }
        Mock Set-Acl { throw 'The hardened ACL fixture must not write to the file system.' }

        Initialize-LauncherStorage

        foreach ($directory in @($script:LogDir, $stateDirectory, $configDirectory)) {
            $verification = Test-LauncherDirectoryAcl -Path $directory
            $verification.IsHardened | Should -BeTrue
            $verification.Status | Should -Be 'Verified'
            $verification.InheritanceLocked | Should -BeTrue
            $verification.MissingPrincipals | Should -HaveCount 0
            $verification.UnexpectedRules | Should -HaveCount 0

            $acl = Get-Acl -LiteralPath $directory
            $acl.AreAccessRulesProtected | Should -BeTrue
            foreach ($principal in @(Get-LauncherAclPrincipals)) {
                $readRules = @($acl.Access | Where-Object {
                    (ConvertTo-LauncherSidValue -IdentityReference $_.IdentityReference) -eq $principal.Value -and
                        $_.AccessControlType -eq [System.Security.AccessControl.AccessControlType]::Allow -and
                        (([int]$_.FileSystemRights -band [int][System.Security.AccessControl.FileSystemRights]::Read) -eq [int][System.Security.AccessControl.FileSystemRights]::Read)
                })
                $readRules.Count | Should -BeGreaterThan 0
            }
        }
        Should -Invoke Set-Acl -Times 0 -Exactly -Scope It
    }

    It 'reports a refusal with an actionable repair step when Windows ACLs are unavailable' {
        $root = New-TestRoot 'launcher-acl-warning'
        $script:aclWarnings = @()
        Mock Test-WindowsHost { return $false }
        Mock Write-Warning {
            param([string]$Message)
            $script:aclWarnings += $Message
        }

        $result = Set-LauncherDirectoryAcl -Path (Join-Path $root 'logs') -Purpose 'launcher log root'

        $result.IsHardened | Should -BeFalse
        $result.Status | Should -Be 'Refused'
        $result.FailureOperation | Should -Be 'Windows ACL verification'
        $script:aclWarnings | Should -HaveCount 1
        $script:aclWarnings[0] | Should -Match 'Refusing launcher storage'
        $script:aclWarnings[0] | Should -Match ([regex]::Escape($result.Path))
        $script:aclWarnings[0] | Should -Match 'Repair step:'
        $script:aclWarnings[0] | Should -Not -Match 'will continue'
    }

    It 'classifies inherited broad access as degraded' {
        Mock Test-WindowsHost { return $true }
        $script:aclTestPrincipals = @(
            [System.Security.Principal.SecurityIdentifier]::new('S-1-5-21-111-222-333-1001'),
            [System.Security.Principal.SecurityIdentifier]::new('S-1-5-18'),
            [System.Security.Principal.SecurityIdentifier]::new('S-1-5-32-544')
        )
        $everyone = [System.Security.Principal.SecurityIdentifier]::new('S-1-1-0')
        $broadRule = [pscustomobject]@{
            IdentityReference  = $everyone
            FileSystemRights   = [System.Security.AccessControl.FileSystemRights]::FullControl
            AccessControlType  = [System.Security.AccessControl.AccessControlType]::Allow
            IsInherited        = $true
        }
        $script:aclFixture = [pscustomobject]@{
            Access = @($broadRule)
            AreAccessRulesProtected = $false
            Owner = $script:aclTestPrincipals[0]
        }
        $script:aclFixture | Add-Member -MemberType ScriptMethod -Name GetOwner -Value {
            param($TargetType)
            return $this.Owner
        }
        Mock Get-LauncherAclPrincipals { return $script:aclTestPrincipals }
        Mock Get-Acl { return $script:aclFixture }

        $result = Test-LauncherDirectoryAcl -Path (New-TestRoot 'launcher-acl-inherited')

        $result.IsHardened | Should -BeFalse
        $result.Status | Should -Be 'Degraded'
        $result.InheritanceLocked | Should -BeFalse
        $result.UnexpectedRules | Should -Contain 'S-1-1-0:Allow:FullControl'
    }

    It 'refuses initialization, state writes, and task registration after Set-Acl denial' {
        if (-not (Test-WindowsHost)) {
            Set-ItResult -Skipped -Because 'The Set-Acl denial path uses Windows ACL types on temporary fixture directories.'
            return
        }

        $root = New-TestRoot 'launcher-acl-denied'
        $script:LogDir = Join-Path $root 'logs'
        $script:AggregateLog = Join-Path $script:LogDir 'autoresearch.jsonl'
        $stateDirectory = Join-Path $root 'task-state'
        $script:TaskLaunchStatePath = Join-Path $stateDirectory 'autoresearch-task-launch.json'
        $script:DefaultsPath = Join-Path $root 'config\launch.json'
        $script:LegacyDefaultsPath = Join-Path $root 'scripts\launch.json'
        New-Item -ItemType Directory -Path $stateDirectory -Force | Out-Null
        $sentinelPath = Join-Path $stateDirectory 'existing.json'
        Set-Content -LiteralPath $sentinelPath -Value 'preserve this state' -Encoding UTF8
        $sentinelBefore = Get-Content -LiteralPath $sentinelPath -Raw
        $script:taskStateDirectoryFixture = $stateDirectory
        $script:protectedWriteCount = 0
        $script:taskRegistrationCount = 0

        Mock Test-WindowsHost { return $true }
        Mock Test-LauncherDirectoryAcl {
            if ($Path -eq $script:taskStateDirectoryFixture) {
                return [pscustomobject]@{
                    Path = $Path; IsHardened = $false; Status = 'Degraded'
                    FailureOperation = 'ACL policy verification'; Reason = 'Inherited broad access remains.'
                }
            }
            return [pscustomobject]@{
                Path = $Path; IsHardened = $true; Status = 'Verified'
                FailureOperation = $null; Reason = $null
            }
        }
        Mock Set-Acl { throw [System.UnauthorizedAccessException]::new('Access denied by fixture.') }
        Mock Write-Json { $script:protectedWriteCount++ }
        Mock Add-Content { $script:protectedWriteCount++ }
        Mock Set-Content { $script:protectedWriteCount++ }
        Mock Register-ScheduledTask { $script:taskRegistrationCount++ }

        { Initialize-LauncherStorage } | Should -Throw -ExpectedMessage "*'$stateDirectory'*Set-Acl*Repair step:*"
        $script:LauncherAclFailure.Data['LauncherAclStatus'] | Should -Be 'Refused'
        { Write-TaskLaunchState -State @{ status = 'starting'; parentPid = 1234 } } |
            Should -Throw -ExpectedMessage "*'$stateDirectory'*Set-Acl*Repair step:*"
        { Register-LauncherTask } | Should -Throw -ExpectedMessage "*'$stateDirectory'*Set-Acl*Repair step:*"

        $script:protectedWriteCount | Should -Be 0
        $script:taskRegistrationCount | Should -Be 0
        Get-Content -LiteralPath $sentinelPath -Raw | Should -Be $sentinelBefore
        Should -Invoke Register-ScheduledTask -Times 0 -Exactly -Scope It
        Should -Invoke Write-Json -Times 0 -Exactly -Scope It
        Should -Invoke Add-Content -Times 0 -Exactly -Scope It
        Should -Invoke Set-Content -Times 0 -Exactly -Scope It
    }

    It 'reports a mocked Set-Acl denial as refused without changing the fixture ACL' {
        if (-not (Test-WindowsHost)) {
            Set-ItResult -Skipped -Because 'Set-Acl denial coverage uses Windows ACL types on a temporary fixture directory.'
            return
        }

        $path = New-TestRoot 'launcher-acl-set-denied'
        Mock Test-WindowsHost { return $true }
        Mock Set-Acl { throw [System.UnauthorizedAccessException]::new('Access denied by fixture.') }

        $result = Set-LauncherDirectoryAcl -Path $path -Purpose 'launcher log directory'

        $result.Status | Should -Be 'Refused'
        $result.FailureOperation | Should -Be 'Set-Acl'
        $result.Warning | Should -Match ([regex]::Escape($path))
        $result.Warning | Should -Match 'Set-Acl'
        $result.Warning | Should -Match 'Repair step:'
        Should -Invoke Set-Acl -Times 1 -Exactly -Scope It
    }

    It 'refuses an ACL readback mismatch after the repair write' {
        if (-not (Test-WindowsHost)) {
            Set-ItResult -Skipped -Because 'ACL readback coverage uses Windows ACL types on a temporary fixture directory.'
            return
        }

        $path = New-TestRoot 'launcher-acl-readback-mismatch'
        Mock Test-WindowsHost { return $true }
        Mock Set-Acl { }
        Mock Test-LauncherDirectoryAcl {
            return [pscustomobject]@{
                Path = $Path; IsHardened = $false; Status = 'Degraded'
                FailureOperation = 'ACL policy verification'; Reason = 'An unexpected principal remains.'
            }
        }

        $result = Set-LauncherDirectoryAcl -Path $path -Purpose 'task launch state directory'

        $result.Status | Should -Be 'Refused'
        $result.FailureOperation | Should -Be 'ACL readback verification'
        $result.Warning | Should -Match 'readback'
        $result.Warning | Should -Match 'Inspect'
        Should -Invoke Set-Acl -Times 1 -Exactly -Scope It
        Should -Invoke Test-LauncherDirectoryAcl -Times 1 -Exactly -Scope It
    }

    It 'refuses to write per-user configuration when its required ACL cannot be set' {
        if (-not (Test-WindowsHost)) {
            Set-ItResult -Skipped -Because 'The config ACL denial path uses Windows ACL types on a temporary fixture directory.'
            return
        }

        $root = New-TestRoot 'launcher-acl-config-denied'
        $script:configDirectoryFixture = Join-Path $root 'per-user-config'
        $script:DefaultsPath = Join-Path $script:configDirectoryFixture 'launch.json'
        $script:LegacyDefaultsPath = Join-Path $root 'scripts\launch.json'
        $script:protectedConfigWriteCount = 0
        Mock Test-WindowsHost { return $true }
        Mock Test-LauncherDirectoryAcl {
            if ($Path -eq $script:configDirectoryFixture) {
                return [pscustomobject]@{
                    Path = $Path; IsHardened = $false; Status = 'Degraded'
                    FailureOperation = 'ACL policy verification'; Reason = 'Inherited broad access remains.'
                }
            }
            return [pscustomobject]@{
                Path = $Path; IsHardened = $true; Status = 'Verified'
                FailureOperation = $null; Reason = $null
            }
        }
        Mock Set-Acl { throw [System.UnauthorizedAccessException]::new('Access denied by fixture.') }
        Mock Set-Content { $script:protectedConfigWriteCount++ }

        { Save-LaunchDefaults -Values @{ Provider = 'ollama'; Model = 'fixture-model' } } |
            Should -Throw -ExpectedMessage "*'$script:configDirectoryFixture'*Set-Acl*Repair step:*"

        $script:protectedConfigWriteCount | Should -Be 0
        Should -Invoke Set-Content -Times 0 -Exactly -Scope It
    }

    It 'refuses JSON log writes after any required ACL failure' {
        $script:LauncherAclFailure = [System.InvalidOperationException]::new(
            'Refusing launcher storage because a required ACL was not verified.'
        )
        $script:protectedLogWriteCount = 0
        Mock Add-Content { $script:protectedLogWriteCount++ }

        { Write-Json -Level error -Message 'ACL failure diagnostic' } |
            Should -Throw '*required ACL was not verified*'

        $script:protectedLogWriteCount | Should -Be 0
        Should -Invoke Add-Content -Times 0 -Exactly -Scope It
    }

    It 'repairs a degraded ACL and returns a readback-verified status' {
        if (-not (Test-WindowsHost)) {
            Set-ItResult -Skipped -Because 'ACL repair coverage uses Windows ACL types on a temporary fixture directory.'
            return
        }

        $path = New-TestRoot 'launcher-acl-repair'
        $script:aclVerificationCount = 0
        Mock Test-WindowsHost { return $true }
        Mock Set-Acl { }
        Mock Test-LauncherDirectoryAcl {
            $script:aclVerificationCount++
            if ($script:aclVerificationCount -eq 1) {
                return [pscustomobject]@{
                    Path = $Path; IsHardened = $false; Status = 'Degraded'
                    FailureOperation = 'ACL policy verification'; Reason = 'Inherited broad access remains.'
                }
            }
            return [pscustomobject]@{
                Path = $Path; IsHardened = $true; Status = 'Verified'
                FailureOperation = $null; Reason = $null
            }
        }

        $result = Ensure-LauncherDirectoryAcl -Path $path -Purpose 'launcher log directory'

        $result.IsHardened | Should -BeTrue
        $result.Status | Should -Be 'Repaired'
        $script:aclVerificationCount | Should -Be 2
        Should -Invoke Set-Acl -Times 1 -Exactly -Scope It
    }

    It 'rechecks ACLs on repeated initialization without rewriting hardened directories' {
        $root = New-TestRoot 'launcher-acl-repeat'
        $script:LogDir = Join-Path $root 'logs'
        $script:AggregateLog = Join-Path $script:LogDir 'autoresearch.jsonl'
        $script:TaskLaunchStatePath = Join-Path (Join-Path $root 'task-state') 'autoresearch-task-launch.json'
        $script:DefaultsPath = Join-Path $root 'config\launch.json'
        $script:LegacyDefaultsPath = Join-Path $root 'scripts\launch.json'
        $script:aclVerificationCount = 0
        Mock Test-LauncherDirectoryAcl {
            $script:aclVerificationCount++
            return [pscustomobject]@{
                Path = $Path; IsHardened = $true; Status = 'Verified'
                FailureOperation = $null; Reason = $null
            }
        }
        Mock Set-LauncherDirectoryAcl { throw 'A hardened directory should not be rewritten.' }

        Initialize-LauncherStorage
        Initialize-LauncherStorage

        $script:aclVerificationCount | Should -Be 6
        Should -Invoke Set-LauncherDirectoryAcl -Times 0 -Exactly -Scope It
    }
}

Describe 'Run model identity metadata' -Tag 'Issue15' {
    BeforeEach {
        $script:RunModelIdentityPreviousState = Get-LaunchFixtureState
        $script:RunStartRecords = @()
        $script:Provider = 'ollama'
        $script:Model = 'issue-15-fixture:latest'
        $script:OllamaHost = 'http://127.0.0.1:11434'
    }

    AfterEach {
        Set-LaunchFixtureState -State $script:RunModelIdentityPreviousState
    }

    It 'records the selected Ollama tag and immutable digest when metadata exposes one' {
        Mock Invoke-RestMethod {
            return [pscustomobject]@{
                models = @([pscustomobject]@{
                    name   = $script:Model
                    model  = $script:Model
                    digest = ('a' * 64)
                })
            }
        }

        $identity = Get-RunModelIdentityMetadata -ProviderName $script:Provider `
            -ModelTag $script:Model -OllamaHost $script:OllamaHost

        $identity.schemaVersion | Should -Be 1
        $identity.status | Should -BeExactly 'resolved'
        $identity.source | Should -BeExactly 'ollama-api-tags'
        $identity.id | Should -BeExactly ('a' * 64)
        $script:Model | Should -BeExactly 'issue-15-fixture:latest'
        Should -Invoke Invoke-RestMethod -Times 1 -Exactly -ParameterFilter {
            $Method -eq 'Get' -and $TimeoutSec -eq 5 -and $Uri.AbsolutePath -eq '/api/tags'
        }
    }

    It 'records an explicit unavailable status when the selected Ollama model has no digest' {
        Mock Invoke-RestMethod {
            return [pscustomobject]@{
                models = @([pscustomobject]@{
                    name  = $script:Model
                    model = $script:Model
                })
            }
        }

        $identity = Get-RunModelIdentityMetadata -ProviderName $script:Provider `
            -ModelTag $script:Model -OllamaHost $script:OllamaHost

        $identity.status | Should -BeExactly 'unavailable'
        $identity.id | Should -BeNullOrEmpty
        $identity.reason | Should -BeExactly 'digest-not-provided'
        $script:Model | Should -BeExactly 'issue-15-fixture:latest'
    }

    It 'marks providers without a launcher identity source as not exposed without making a request' {
        Mock Invoke-RestMethod { throw 'Unsupported providers must not be queried.' }

        $identity = Get-RunModelIdentityMetadata -ProviderName 'openai' `
            -ModelTag 'fixture-cloud-model' -OllamaHost $script:OllamaHost

        $identity.status | Should -BeExactly 'not-exposed'
        $identity.id | Should -BeNullOrEmpty
        $identity.reason | Should -BeExactly 'provider-identity-not-exposed'
        Should -Invoke Invoke-RestMethod -Times 0 -Exactly
    }

    It 'does not expose endpoint or provider errors in identity metadata' {
        Mock Invoke-RestMethod { throw 'Credentialed endpoints must not be queried.' }
        $script:OllamaHost = 'https://fixture-user:fixture-secret@127.0.0.1:11434/path?token=fixture-token'

        $identity = Get-RunModelIdentityMetadata -ProviderName $script:Provider `
            -ModelTag $script:Model -OllamaHost $script:OllamaHost

        $identity.status | Should -BeExactly 'unavailable'
        $identity.reason | Should -BeExactly 'credentialed-endpoint-not-queried'
        ($identity | ConvertTo-Json -Compress) | Should -Not -Match 'fixture-secret|fixture-token'
        Should -Invoke Invoke-RestMethod -Times 0 -Exactly
    }

    It 'converts an unexpected metadata error to a safe unavailable result' {
        Mock Invoke-RestMethod { throw 'fixture-secret fixture-prompt-marker' }

        $identity = Get-RunModelIdentityMetadata -ProviderName $script:Provider `
            -ModelTag $script:Model -OllamaHost $script:OllamaHost

        $identity.status | Should -BeExactly 'unavailable'
        $identity.id | Should -BeNullOrEmpty
        $identity.reason | Should -BeExactly 'lookup-failed'
        ($identity | ConvertTo-Json -Compress) | Should -Not -Match 'fixture-secret|fixture-prompt-marker'
    }

    It 'records the model tag and digest in a workload start record' {
        Mock Invoke-RestMethod {
            return [pscustomobject]@{
                models = @([pscustomobject]@{
                    name   = $script:Model
                    model  = $script:Model
                    digest = ('b' * 64)
                })
            }
        }
        Mock Write-Json {
            $script:RunStartRecords += [pscustomobject]@{
                Level   = $Level
                Message = $Message
                Extra   = $Extra
            }
        }

        Write-RunStartMetadata -Message 'Starting workload' -Extra @{
            repoRoot   = 'C:\fixture\repo'
            ollamaHost = $script:OllamaHost
            apiKey     = 'fixture-secret-marker'
            promptText = 'fixture-prompt-marker'
        }

        $startRecords = @($script:RunStartRecords | Where-Object { $_.Message -ceq 'Starting workload' })
        $startRecords | Should -HaveCount 1
        $startRecords[0].Extra.provider | Should -BeExactly 'ollama'
        $startRecords[0].Extra.model | Should -BeExactly 'issue-15-fixture:latest'
        $startRecords[0].Extra.modelIdentity.schemaVersion | Should -Be 1
        $startRecords[0].Extra.modelIdentity.status | Should -BeExactly 'resolved'
        $startRecords[0].Extra.modelIdentity.id | Should -BeExactly ('b' * 64)
        $startRecords[0].Extra.ollamaHost | Should -BeExactly 'http://127.0.0.1:11434'
        ($script:RunStartRecords | ConvertTo-Json -Compress -Depth 8) | Should -Not -Match 'fixture-secret-marker|fixture-prompt-marker'
    }

    It 'records an explicit unavailable status and safe warning when no digest is available' {
        Mock Invoke-RestMethod {
            return [pscustomobject]@{
                models = @([pscustomobject]@{
                    name  = $script:Model
                    model = $script:Model
                })
            }
        }
        Mock Write-Json {
            $script:RunStartRecords += [pscustomobject]@{
                Level   = $Level
                Message = $Message
                Extra   = $Extra
            }
        }

        Write-RunStartMetadata -Message 'Starting workload' -Extra @{ runLog = 'fixture-run.jsonl' }

        $startRecord = @($script:RunStartRecords | Where-Object { $_.Message -ceq 'Starting workload' })[0]
        $startRecord.Extra.model | Should -BeExactly 'issue-15-fixture:latest'
        $startRecord.Extra.modelIdentity.status | Should -BeExactly 'unavailable'
        $startRecord.Extra.modelIdentity.id | Should -BeNullOrEmpty
        $startRecord.Extra.modelIdentity.reason | Should -BeExactly 'digest-not-provided'
        $warning = @($script:RunStartRecords | Where-Object { $_.Level -ceq 'warn' })[0]
        $warning.Message | Should -Match 'Check the configured Ollama service and selected model'
        $warning.Extra.modelIdentityReason | Should -BeExactly 'digest-not-provided'
    }

    It 'marks unsupported providers in run metadata without requesting provider identity' {
        $script:Provider = 'openai'
        $script:Model = 'fixture-cloud-model'
        Mock Invoke-RestMethod { throw 'Unsupported providers must not be queried.' }
        Mock Write-Json {
            $script:RunStartRecords += [pscustomobject]@{
                Level   = $Level
                Message = $Message
                Extra   = $Extra
            }
        }

        Write-RunStartMetadata -Message 'Starting workload' -Extra @{ runLog = 'fixture-run.jsonl' }

        $startRecord = @($script:RunStartRecords | Where-Object { $_.Message -ceq 'Starting workload' })[0]
        $startRecord.Extra.provider | Should -BeExactly 'openai'
        $startRecord.Extra.model | Should -BeExactly 'fixture-cloud-model'
        $startRecord.Extra.modelIdentity.status | Should -BeExactly 'not-exposed'
        $startRecord.Extra.modelIdentity.id | Should -BeNullOrEmpty
        Should -Invoke Invoke-RestMethod -Times 0 -Exactly
    }

    It 'keeps pre-identity run logs readable' {
        $legacyLogPath = Join-Path $TestDrive 'autoresearch-run-legacy.jsonl'
        [System.IO.File]::WriteAllText($legacyLogPath, '{"msg":"Workload finished","exitCode":0}')

        $metadata = Get-RunLogMetadata -FileInfo (Get-Item -LiteralPath $legacyLogPath)

        $metadata.ExitCode | Should -Be 0
        $metadata.Outcome | Should -BeExactly 'success'
    }

    It 'omits endpoint credentials, prompt fields, and private launcher state from start logs' {
        $script:OllamaHost = 'https://fixture-user:fixture-secret-marker@127.0.0.1:11434/private?token=fixture-token'
        $script:ApiKey = 'fixture-secret-marker'
        $script:ProviderApiKeyForAi = 'fixture-secret-marker'
        $promptText = 'fixture-prompt-marker'
        Mock Invoke-RestMethod { throw 'Credentialed endpoints must not be queried.' }
        Mock Write-Json {
            $script:RunStartRecords += [pscustomobject]@{
                Level   = $Level
                Message = $Message
                Extra   = $Extra
            }
        }

        Write-RunStartMetadata -Message 'Starting workload' -Extra @{
            repoRoot   = 'C:\fixture\repo'
            ollamaHost = $script:OllamaHost
            apiKey     = $script:ApiKey
            promptText = $promptText
        }

        $serialized = $script:RunStartRecords | ConvertTo-Json -Compress -Depth 8
        $serialized | Should -Not -Match 'fixture-user|fixture-secret-marker|fixture-token|fixture-prompt-marker'
        $startRecord = @($script:RunStartRecords | Where-Object { $_.Message -ceq 'Starting workload' })[0]
        $startRecord.Extra.ollamaHost | Should -BeExactly 'https://127.0.0.1:11434'
        $startRecord.Extra.modelIdentity.status | Should -BeExactly 'unavailable'
        Should -Invoke Invoke-RestMethod -Times 0 -Exactly
    }
}

Describe 'Invoke-Workload model identity startup' -Tag 'Issue15' {
    BeforeEach {
        $script:RunWorkloadPreviousState = Get-LaunchFixtureState
        $script:RunWorkloadPreviousFunctions = @{}
        foreach ($name in @('ai-powered', 'uv')) {
            $script:RunWorkloadPreviousFunctions[$name] = Get-Item -LiteralPath "Function:global:$name" -ErrorAction SilentlyContinue
        }
        Set-Item -LiteralPath 'Function:global:ai-powered' -Value {
            $global:LASTEXITCODE = 0
            return 'fixture-version'
        } -Force
        Set-Item -LiteralPath 'Function:global:uv' -Value {
            $global:LASTEXITCODE = 0
            return 0
        } -Force

        $script:RepoRoot = $TestDrive
        $script:LogDir = Join-Path $TestDrive 'run-workload-logs'
        New-Item -ItemType Directory -Path $script:LogDir -Force | Out-Null
        $script:AggregateLog = Join-Path $script:LogDir 'aggregate.jsonl'
        $script:RunLogPath = $null
        $script:Provider = 'ollama'
        $script:Model = 'issue-15-fixture:latest'
        $script:OllamaHost = 'http://127.0.0.1:11434'
        $script:SchedulerPolicy = 'Interactive'
        $script:DebugEnabled = $false
        $script:RunStartRecords = @()

        Mock Set-WorkloadEnvironment { }
        Mock Clear-ProviderApiKeyEnvironment { }
        Mock Invoke-CheckpointRetention { return 0 }
        Mock Limit-RunLogs { }
        Mock Invoke-RestMethod {
            return [pscustomobject]@{
                models = @([pscustomobject]@{
                    name   = $script:Model
                    model  = $script:Model
                    digest = ('e' * 64)
                })
            }
        }
        Mock Write-Json {
            $script:RunStartRecords += [pscustomobject]@{
                Level   = $Level
                Message = $Message
                Extra   = $Extra
            }
        }
    }

    AfterEach {
        Set-LaunchFixtureState -State $script:RunWorkloadPreviousState
        foreach ($name in @('ai-powered', 'uv')) {
            $previous = $script:RunWorkloadPreviousFunctions[$name]
            if ($null -eq $previous) {
                Remove-Item -LiteralPath "Function:global:$name" -ErrorAction SilentlyContinue
            } else {
                Set-Item -LiteralPath "Function:global:$name" -Value $previous.ScriptBlock -Force
            }
        }
    }

    It 'records the immutable identity before running the existing mocked workload' {
        $result = Invoke-Workload

        $result | Should -Be 0
        $startRecord = @($script:RunStartRecords | Where-Object { $_.Message -ceq 'Starting workload' })[0]
        $startRecord.Extra.provider | Should -BeExactly 'ollama'
        $startRecord.Extra.model | Should -BeExactly 'issue-15-fixture:latest'
        $startRecord.Extra.modelIdentity.status | Should -BeExactly 'resolved'
        $startRecord.Extra.modelIdentity.id | Should -BeExactly ('e' * 64)
        Should -Invoke Invoke-RestMethod -Times 1 -Exactly -ParameterFilter {
            $Method -eq 'Get' -and $TimeoutSec -eq 5 -and $Uri.AbsolutePath -eq '/api/tags'
        }
    }
}

Describe 'Run log retention' {
    BeforeEach {
        $script:previousLaunchScope = Get-LaunchFixtureState
        $root = New-TestRoot 'run-log-retention'
        $script:LogDir = Join-Path $root 'logs'
        New-Item -ItemType Directory -Path $script:LogDir -Force | Out-Null
        $script:AggregateLog = Join-Path $script:LogDir 'autoresearch.jsonl'
        $script:RunLogPath = Join-Path $script:LogDir 'session-summary.jsonl'
    }

    AfterEach {
        Set-LaunchFixtureState -State $script:previousLaunchScope
    }

    It 'keeps the latest failure and most recent success even when older logs exceed the age window' {
        $keptSuccess = Write-RunLogFixture -Directory $script:LogDir -Name 'autoresearch-run-20260907-090000.jsonl' -ExitCode 0 -LastWriteTimeUtc ([datetime]::UtcNow.AddDays(-1))
        $keptFailure = Write-RunLogFixture -Directory $script:LogDir -Name 'autoresearch-run-20260906-090000.jsonl' -ExitCode 1 -LastWriteTimeUtc ([datetime]::UtcNow.AddDays(-20)) -IncludeErrorLine
        $prunedSuccess = Write-RunLogFixture -Directory $script:LogDir -Name 'autoresearch-run-20260905-090000.jsonl' -ExitCode 0 -LastWriteTimeUtc ([datetime]::UtcNow.AddDays(-21))

        $plan = Get-RunLogRetentionPlan -LogDir $script:LogDir -LogRetentionCount 0 -LogRetentionDays 7

        $plan.LatestSuccess.Name | Should -Be (Split-Path -Leaf $keptSuccess)
        $plan.LatestFailure.Name | Should -Be (Split-Path -Leaf $keptFailure)
        @($plan.Kept.Name) | Should -Contain (Split-Path -Leaf $keptSuccess)
        @($plan.Kept.Name) | Should -Contain (Split-Path -Leaf $keptFailure)
        @($plan.Pruned.Name) | Should -Contain (Split-Path -Leaf $prunedSuccess)
    }

    It 'respects the configured count without deleting the most recent useful diagnostic files' {
        $recentSuccess = Write-RunLogFixture -Directory $script:LogDir -Name 'autoresearch-run-20260907-100000.jsonl' -ExitCode 0 -LastWriteTimeUtc ([datetime]::UtcNow.AddDays(-1))
        $recentFailure = Write-RunLogFixture -Directory $script:LogDir -Name 'autoresearch-run-20260906-100000.jsonl' -ExitCode 2 -LastWriteTimeUtc ([datetime]::UtcNow.AddDays(-2)) -IncludeErrorLine
        $oldOne = Write-RunLogFixture -Directory $script:LogDir -Name 'autoresearch-run-20260810-100000.jsonl' -ExitCode 0 -LastWriteTimeUtc ([datetime]::UtcNow.AddDays(-20))
        $oldTwo = Write-RunLogFixture -Directory $script:LogDir -Name 'autoresearch-run-20260809-100000.jsonl' -ExitCode 0 -LastWriteTimeUtc ([datetime]::UtcNow.AddDays(-21))
        $oldThree = Write-RunLogFixture -Directory $script:LogDir -Name 'autoresearch-run-20260808-100000.jsonl' -ExitCode 0 -LastWriteTimeUtc ([datetime]::UtcNow.AddDays(-22))

        $plan = Get-RunLogRetentionPlan -LogDir $script:LogDir -LogRetentionCount 1 -LogRetentionDays 7

        @($plan.Kept.Name) | Should -Contain (Split-Path -Leaf $recentSuccess)
        @($plan.Kept.Name) | Should -Contain (Split-Path -Leaf $recentFailure)
        @($plan.Pruned.Name) | Should -Contain (Split-Path -Leaf $oldTwo)
        @($plan.Pruned.Name) | Should -Contain (Split-Path -Leaf $oldThree)
        @($plan.Kept.Name) | Should -Contain (Split-Path -Leaf $oldOne)
        $plan.Pruned.Count | Should -Be 2
    }

    It 'prunes deterministically when multiple files share the same write time' {
        $stamp = [datetime]::UtcNow.AddDays(-30)
        $keepD = Write-RunLogFixture -Directory $script:LogDir -Name 'autoresearch-run-20260801-120000-d.jsonl' -ExitCode 0 -LastWriteTimeUtc $stamp
        $keepC = Write-RunLogFixture -Directory $script:LogDir -Name 'autoresearch-run-20260801-120000-c.jsonl' -ExitCode 0 -LastWriteTimeUtc $stamp
        $pruneB = Write-RunLogFixture -Directory $script:LogDir -Name 'autoresearch-run-20260801-120000-b.jsonl' -ExitCode 0 -LastWriteTimeUtc $stamp
        $pruneA = Write-RunLogFixture -Directory $script:LogDir -Name 'autoresearch-run-20260801-120000-a.jsonl' -ExitCode 0 -LastWriteTimeUtc $stamp

        $plan = Get-RunLogRetentionPlan -LogDir $script:LogDir -LogRetentionCount 2 -LogRetentionDays 7

        @($plan.Kept.Name) | Should -Contain (Split-Path -Leaf $keepD)
        @($plan.Kept.Name) | Should -Contain (Split-Path -Leaf $keepC)
        @($plan.Pruned.Name) | Should -Contain (Split-Path -Leaf $pruneB)
        @($plan.Pruned.Name) | Should -Contain (Split-Path -Leaf $pruneA)
        $plan.Kept[0].Name | Should -Be (Split-Path -Leaf $keepD)
        $plan.Kept[1].Name | Should -Be (Split-Path -Leaf $keepC)
    }

    It 'appends a pruning summary to the aggregate log after deleting older files' {
        $oldOne = Write-RunLogFixture -Directory $script:LogDir -Name 'autoresearch-run-20260810-080000.jsonl' -ExitCode 0 -LastWriteTimeUtc ([datetime]::UtcNow.AddDays(-20))
        $oldTwo = Write-RunLogFixture -Directory $script:LogDir -Name 'autoresearch-run-20260809-080000.jsonl' -ExitCode 0 -LastWriteTimeUtc ([datetime]::UtcNow.AddDays(-21))
        $oldThree = Write-RunLogFixture -Directory $script:LogDir -Name 'autoresearch-run-20260808-080000.jsonl' -ExitCode 0 -LastWriteTimeUtc ([datetime]::UtcNow.AddDays(-22))
        $recentSuccess = Write-RunLogFixture -Directory $script:LogDir -Name 'autoresearch-run-20260907-080000.jsonl' -ExitCode 0 -LastWriteTimeUtc ([datetime]::UtcNow.AddDays(-1))

        $result = Limit-RunLogs -LogDir $script:LogDir -LogRetentionCount 1 -LogRetentionDays 7

        Test-Path -LiteralPath $oldOne | Should -BeTrue
        Test-Path -LiteralPath $oldTwo | Should -BeFalse
        Test-Path -LiteralPath $oldThree | Should -BeFalse
        Test-Path -LiteralPath $recentSuccess | Should -BeTrue
        Test-Path -LiteralPath $script:AggregateLog | Should -BeTrue
        $summary = ((Get-Content -LiteralPath $script:AggregateLog -Raw) -split "`r?`n" | Where-Object { $_ }) | Select-Object -Last 1 | ConvertFrom-Json
        $summary.msg | Should -Match 'Run log pruning reviewed'
        $summary.pruning.phase | Should -Be 'completed'
        $summary.pruning.plannedDeleteCount | Should -Be 2
        $summary.pruning.deletedCount | Should -Be 2
        @($summary.pruning.deleted) | Should -HaveCount 2
        $result.Summary.deletedCount | Should -Be 2
    }

    It 'captures the pruning plan before deleting older files' {
        Write-RunLogFixture -Directory $script:LogDir -Name 'autoresearch-run-20260810-070000.jsonl' -ExitCode 0 -LastWriteTimeUtc ([datetime]::UtcNow.AddDays(-20)) | Out-Null
        Write-RunLogFixture -Directory $script:LogDir -Name 'autoresearch-run-20260809-070000.jsonl' -ExitCode 0 -LastWriteTimeUtc ([datetime]::UtcNow.AddDays(-21)) | Out-Null
        Write-RunLogFixture -Directory $script:LogDir -Name 'autoresearch-run-20260808-070000.jsonl' -ExitCode 0 -LastWriteTimeUtc ([datetime]::UtcNow.AddDays(-22)) | Out-Null
        Write-RunLogFixture -Directory $script:LogDir -Name 'autoresearch-run-20260907-070000.jsonl' -ExitCode 0 -LastWriteTimeUtc ([datetime]::UtcNow.AddDays(-1)) | Out-Null

        $events = New-Object System.Collections.Generic.List[string]
        Mock Write-Json {
            $events.Add('summary') | Out-Null
        }
        Mock Remove-Item {
            param(
                [string]$LiteralPath,
                [switch]$Force,
                [System.Management.Automation.ActionPreference]$ErrorAction
            )
            $events.Add("delete:$([System.IO.Path]::GetFileName($LiteralPath))") | Out-Null
        }

        $result = Limit-RunLogs -LogDir $script:LogDir -LogRetentionCount 1 -LogRetentionDays 7

        $events[0] | Should -Be 'summary'
        @($events | Where-Object { $_ -like 'delete:*' }) | Should -HaveCount 2
        $events[-1] | Should -Be 'summary'
        $result.Summary.phase | Should -Be 'completed'
        $result.Summary.deletedCount | Should -Be 2
    }

    It 'does not delete older files when the pre-delete summary cannot be written' {
        $oldOne = Write-RunLogFixture -Directory $script:LogDir -Name 'autoresearch-run-20260810-060000.jsonl' -ExitCode 0 -LastWriteTimeUtc ([datetime]::UtcNow.AddDays(-20))
        $oldTwo = Write-RunLogFixture -Directory $script:LogDir -Name 'autoresearch-run-20260809-060000.jsonl' -ExitCode 0 -LastWriteTimeUtc ([datetime]::UtcNow.AddDays(-21))
        Write-RunLogFixture -Directory $script:LogDir -Name 'autoresearch-run-20260808-060000.jsonl' -ExitCode 0 -LastWriteTimeUtc ([datetime]::UtcNow.AddDays(-22)) | Out-Null
        Write-RunLogFixture -Directory $script:LogDir -Name 'autoresearch-run-20260907-060000.jsonl' -ExitCode 0 -LastWriteTimeUtc ([datetime]::UtcNow.AddDays(-1)) | Out-Null

        $deleteAttempts = 0
        Mock Write-Json {
            throw 'simulated aggregate log write failure'
        }
        Mock Remove-Item {
            $deleteAttempts++
        }

        {
            Limit-RunLogs -LogDir $script:LogDir -LogRetentionCount 1 -LogRetentionDays 7
        } | Should -Throw '*could not be recorded before deletion*'

        $deleteAttempts | Should -Be 0
        Test-Path -LiteralPath $oldOne | Should -BeTrue
        Test-Path -LiteralPath $oldTwo | Should -BeTrue
    }
}

Describe 'Launch fixture state' {
    It 'initializes the shared fixture from a blank script scope' {
        $launchScriptPath = Join-Path $PSScriptRoot '..\scripts\launch.ps1'
        $previousState = Get-LaunchFixtureState
        $previousLaunchScopeValue = Get-Variable -Scope Script -Name previousLaunchScope -ErrorAction SilentlyContinue
        try {
            foreach ($name in @(
                'LogDir',
                'AggregateLog',
                'RunLogPath',
                'LogRetentionCount',
                'LogRetentionDays',
                'TaskLaunchStatePath',
                'RepoRoot',
                'CanonicalScript',
                'Provider',
                'Model',
                'OllamaHost',
                'SchedulerPolicy',
                'MaxLoopMinutes',
                'PerRunTimeoutMinutes',
                'NoAiEdit',
                'TaskName',
                'TaskPath',
                'ScheduledTaskAuthor',
                'TaskFixtureRoot',
                'ScheduleFrequency',
                'ScheduleTime',
                'previousLaunchScope'
            )) {
                Remove-Variable -Scope Script -Name $name -ErrorAction SilentlyContinue
            }

            Initialize-LaunchFixtureState -LaunchScriptPath $launchScriptPath

            $expectedLogDir = Join-Path (Join-Path $env:HOMEDRIVE 'myTech.Today') 'logs'
            $expectedAggregateLog = Join-Path $expectedLogDir 'autoresearch.jsonl'
            $expectedTaskLaunchStatePath = Join-Path $expectedLogDir 'autoresearch-task-launch.json'

            $script:LogDir | Should -Be $expectedLogDir
            $script:AggregateLog | Should -Be $expectedAggregateLog
            $script:RunLogPath | Should -BeNullOrEmpty
            $script:LogRetentionCount | Should -Be 25
            $script:LogRetentionDays | Should -Be 14
            $script:TaskLaunchStatePath | Should -Be $expectedTaskLaunchStatePath
            $script:Provider | Should -Be 'ollama'
            $script:SchedulerPolicy | Should -Be 'IdleOnly'
            $script:NoAiEdit | Should -BeFalse
            $script:previousLaunchScope.LogDir | Should -Be $expectedLogDir
            $script:previousLaunchScope.AggregateLog | Should -Be $expectedAggregateLog
            $script:previousLaunchScope.TaskLaunchStatePath | Should -Be $expectedTaskLaunchStatePath
        }
        finally {
            Set-LaunchFixtureState -State $previousState
            if ($null -ne $previousLaunchScopeValue) {
                $script:previousLaunchScope = $previousLaunchScopeValue.Value
            } else {
                Remove-Variable -Scope Script -Name previousLaunchScope -ErrorAction SilentlyContinue
            }
        }
    }
}

Describe 'Launcher defaults persistence' {
    BeforeEach {
        $defaultsPathVariable = Get-Variable -Scope Script -Name DefaultsPath -ErrorAction SilentlyContinue
        $legacyDefaultsPathVariable = Get-Variable -Scope Script -Name LegacyDefaultsPath -ErrorAction SilentlyContinue
        $script:previousDefaultsPath = $defaultsPathVariable
        $script:previousLegacyDefaultsPath = $legacyDefaultsPathVariable
        $root = New-TestRoot 'launch-defaults'
        $script:DefaultsPath = Join-Path $root 'local-app-data\myTech.Today\autoresearch-win-rtx-scheduled\launch.json'
        $script:LegacyDefaultsPath = Join-Path $root 'canonical\scripts\launch.json'
        $script:legacyAclStatus = 'Verified'
        $script:aclWarnings = @()
        Mock Ensure-LauncherDirectoryAcl {
            return [pscustomobject]@{ Path = $Path; IsHardened = $true; Status = 'Verified' }
        }
        Mock Test-LauncherDirectoryAcl {
            if ($Path -eq $script:LegacyDefaultsPath -and $script:legacyAclStatus -eq 'Degraded') {
                return [pscustomobject]@{
                    Path = $Path; IsHardened = $false; Status = 'Degraded'
                    FailureOperation = 'ACL policy verification'; Reason = 'Inherited broad access remains.'
                }
            }
            return [pscustomobject]@{
                Path = $Path; IsHardened = $true; Status = 'Verified'
                FailureOperation = $null; Reason = $null
            }
        }
        Mock Write-Warning { param([string]$Message) $script:aclWarnings += $Message }
    }

    AfterEach {
        if ($null -ne $script:previousDefaultsPath) {
            Set-Variable -Scope Script -Name DefaultsPath -Value $script:previousDefaultsPath.Value -Force
        } else {
            Remove-Variable -Scope Script -Name DefaultsPath -ErrorAction SilentlyContinue
        }
        if ($null -ne $script:previousLegacyDefaultsPath) {
            Set-Variable -Scope Script -Name LegacyDefaultsPath -Value $script:previousLegacyDefaultsPath.Value -Force
        } else {
            Remove-Variable -Scope Script -Name LegacyDefaultsPath -ErrorAction SilentlyContinue
        }
        Remove-Variable -Scope Script -Name previousDefaultsPath -ErrorAction SilentlyContinue
        Remove-Variable -Scope Script -Name previousLegacyDefaultsPath -ErrorAction SilentlyContinue
    }

    It 'round-trips only documented non-secret fields' {
        $expected = [ordered]@{
            Provider          = 'azure'
            Model             = 'gpt-4o'
            OllamaHost        = 'http://127.0.0.1:11434'
            AzureEndpoint     = 'https://example.openai.azure.com/'
            AzureDeployment   = 'research'
            LogDir            = 'C:\myTech.Today\logs'
            ScheduleFrequency = 'Weekly'
            ScheduleTime      = 'Wednesday'
            SchedulerPolicy   = 'Unattended'
        }
        $values = @{} + $expected
        $values.ApiKey = 'must-not-be-written'
        $values.EnableHistory = $true
        $values.Action = 'RunNow'

        Save-LaunchDefaults -Values $values

        $persisted = Get-Content -LiteralPath $script:DefaultsPath -Raw | ConvertFrom-Json
        @($persisted.PSObject.Properties.Name | Sort-Object) | Should -Be @($expected.Keys | Sort-Object)
        $persisted.PSObject.Properties['ApiKey'] | Should -BeNullOrEmpty
        $persisted.PSObject.Properties['EnableHistory'] | Should -BeNullOrEmpty
        $persisted.PSObject.Properties['Action'] | Should -BeNullOrEmpty

        $loaded = Read-LaunchDefaults
        foreach ($key in $expected.Keys) {
            $loaded.$key | Should -Be $expected[$key]
        }
    }

    It 'reads legacy adjacent defaults without writing them back' {
        $legacyValues = [ordered]@{
            Provider          = 'openai'
            Model             = 'gpt-4o-mini'
            OllamaHost        = 'http://localhost:11434'
            AzureEndpoint     = ''
            AzureDeployment   = ''
            LogDir            = 'C:\logs\autoresearch'
            ScheduleFrequency = 'Daily'
            ScheduleTime      = '18:00'
            SchedulerPolicy   = 'IdleOnly'
        }
        New-Dir -Path (Split-Path -Parent $script:LegacyDefaultsPath)
        ($legacyValues | ConvertTo-Json) | Set-Content -LiteralPath $script:LegacyDefaultsPath -Encoding UTF8

        $loaded = Read-LaunchDefaults

        $loaded.Provider | Should -Be 'openai'
        $loaded.Model | Should -Be 'gpt-4o-mini'
        Test-Path -LiteralPath $script:DefaultsPath | Should -BeFalse
    }

    It 'does not load a legacy file whose ACL is degraded' {
        $legacyValues = [ordered]@{
            Provider          = 'openai'
            Model             = 'gpt-4o-mini'
            AzureEndpoint     = 'https://example.invalid/'
            AzureDeployment   = 'fixture'
            LogDir            = 'C:\logs\autoresearch'
            ScheduleFrequency = 'Daily'
            ScheduleTime      = '18:00'
            SchedulerPolicy   = 'IdleOnly'
        }
        New-Dir -Path (Split-Path -Parent $script:LegacyDefaultsPath)
        ($legacyValues | ConvertTo-Json) | Set-Content -LiteralPath $script:LegacyDefaultsPath -Encoding UTF8
        $legacyContents = Get-Content -LiteralPath $script:LegacyDefaultsPath -Raw
        $script:legacyAclStatus = 'Degraded'

        $loaded = Read-LaunchDefaults

        $loaded | Should -BeNullOrEmpty
        $script:aclWarnings | Should -HaveCount 1
        $script:aclWarnings[0] | Should -Match 'Degraded: ignoring legacy launcher configuration'
        $script:aclWarnings[0] | Should -Match ([regex]::Escape($script:LegacyDefaultsPath))
        Get-Content -LiteralPath $script:LegacyDefaultsPath -Raw | Should -Be $legacyContents
    }
}

Describe 'Task launch supervisor' {
    BeforeEach {
        $script:previousLaunchScope = Get-LaunchFixtureState
        $root = New-TestRoot 'task-launch-supervisor'
        $script:LogDir = Join-Path $root 'logs'
        New-Item -ItemType Directory -Path $script:LogDir -Force | Out-Null
        $script:AggregateLog = Join-Path $script:LogDir 'autoresearch.jsonl'
        $script:TaskLaunchStatePath = Join-Path $script:LogDir 'autoresearch-task-launch.json'
        $script:RepoRoot = $root
        $script:CanonicalScript = Join-Path $root 'scripts\launch.ps1'
        $script:Provider = 'ollama'
        $script:Model = 'qwen2.5-coder:latest'
        $script:OllamaHost = 'http://127.0.0.1:11434'
        $script:SchedulerPolicy = 'IdleOnly'
        $script:MaxLoopMinutes = 0
        $script:MaxConsecutiveIterationFailures = 5
        $script:PerRunTimeoutMinutes = 10
        $script:NoAiEdit = $false
        Mock Ensure-LauncherDirectoryAcl {
            return [pscustomobject]@{ Path = $Path; IsHardened = $true; Status = 'Verified' }
        }
        Mock Write-Json { }
        Mock Get-PwshExePath { return 'C:\Program Files\PowerShell\7\pwsh.exe' }
        Mock Get-CurrentProcessCommandLine {
            return 'pwsh.exe -NoProfile -ExecutionPolicy Bypass -File launch.ps1 -NoGui -TaskSupervisor -ApiKey super-secret -AzureEndpoint https://example.openai.azure.com -AzureDeployment prod-deploy'
        }
    }

    AfterEach {
        Set-LaunchFixtureState -State $script:previousLaunchScope
    }

    It 'maps child exit classes to terminal reasons without scheduler retries' -TestCases @(
        @{ ExitCode = 0; ExitClass = 'success-or-policy-stop'; TerminalReason = 'child-exit-zero' },
        @{ ExitCode = 1; ExitClass = 'child-failure'; TerminalReason = 'child-exit-nonzero' },
        @{ ExitCode = 2; ExitClass = 'already-running'; TerminalReason = 'workload-lock-busy' },
        @{ ExitCode = 3; ExitClass = 'process-cleanup-failure'; TerminalReason = 'uncontained-process' },
        @{ ExitCode = 4; ExitClass = 'loop-terminal-failure'; TerminalReason = 'loop-failure-limit-or-no-success-deadline' },
        @{ ExitCode = 5; ExitClass = 'isolation-failure'; TerminalReason = 'isolation-failure' },
        @{ ExitCode = 17; ExitClass = 'unexpected-child-exit'; TerminalReason = 'unexpected-exit-code-17' }
    ) {
        param($ExitCode, $ExitClass, $TerminalReason)

        $disposition = Get-TaskLaunchExitDisposition -ExitCode $ExitCode

        $disposition.ExitClass | Should -BeExactly $ExitClass
        $disposition.TerminalReason | Should -BeExactly $TerminalReason
        $disposition.SchedulerRetryCount | Should -Be 0
    }

    It 'records the child pid and exit code when the child succeeds' {
        $script:startProcessArgs = $null
        Mock Start-Process {
            param(
                [string]$FilePath,
                [string[]]$ArgumentList,
                [string]$WorkingDirectory,
                [string]$WindowStyle,
                [switch]$PassThru,
                [switch]$Wait
            )
            $script:startProcessArgs = [pscustomobject]@{
                FilePath = $FilePath
                ArgumentList = @($ArgumentList)
                WorkingDirectory = $WorkingDirectory
                WindowStyle = $WindowStyle
                PassThru = [bool]$PassThru
                Wait = [bool]$Wait
            }
            return [pscustomobject]@{ Id = 4242; ExitCode = 0 }
        }

        $exitCode = Invoke-TaskLaunchSupervisor

        $exitCode | Should -Be 0
        Test-Path -LiteralPath $script:TaskLaunchStatePath | Should -BeTrue
        $state = Get-Content -LiteralPath $script:TaskLaunchStatePath -Raw | ConvertFrom-Json
        $state.status | Should -Be 'succeeded'
        $state.childPid | Should -Be 4242
        $state.childExitCode | Should -Be 0
        $state.attemptCount | Should -Be 1
        $state.terminalExitClass | Should -BeExactly 'success-or-policy-stop'
        $state.terminalReason | Should -BeExactly 'child-exit-zero'
        $state.schedulerRetryCount | Should -Be 0
        $state.parentPid | Should -Be $PID
        $state.parentCommandLine | Should -Match 'TaskSupervisor'
        $state.parentCommandLine | Should -Not -Match 'super-secret'
        $state.parentCommandLine | Should -Match 'ApiKey'
        $state.parentCommandLine | Should -Match 'AzureEndpoint'
        $state.parentCommandLine | Should -Match 'AzureDeployment'
        $state.childCommandLine | Should -Match '-RunLoop'
        $state.taskActionCommand | Should -Match '-TaskSupervisor'
        $script:startProcessArgs.FilePath | Should -Be 'C:\Program Files\PowerShell\7\pwsh.exe'
        $script:startProcessArgs.WindowStyle | Should -Be 'Hidden'
        $script:startProcessArgs.ArgumentList | Should -Contain '-RunLoop'
        $script:startProcessArgs.ArgumentList | Should -Contain '-NoGui'
        $stateFileContents = Get-Content -LiteralPath $script:TaskLaunchStatePath -Raw
        $stateFileContents | Should -Not -Match 'super-secret'
        $stateFileContents | Should -Not -Match 'https://example\.openai\.azure\.com'
        $stateFileContents | Should -Not -Match 'prod-deploy'
    }

    It 'records the failure when the child exits non-zero' {
        Mock Start-Process {
            return [pscustomobject]@{ Id = 4243; ExitCode = 7 }
        }

        $exitCode = Invoke-TaskLaunchSupervisor

        $exitCode | Should -Be 7
        $state = Get-Content -LiteralPath $script:TaskLaunchStatePath -Raw | ConvertFrom-Json
        $state.status | Should -Be 'failed'
        $state.childPid | Should -Be 4243
        $state.childExitCode | Should -Be 7
        $state.attemptCount | Should -Be 1
        $state.terminalExitClass | Should -BeExactly 'unexpected-child-exit'
        $state.terminalReason | Should -BeExactly 'unexpected-exit-code-7'
        $state.schedulerRetryCount | Should -Be 0
    }

    It 'records a safe terminal reason when child startup fails' {
        Mock Start-Process { throw 'simulated child startup failure' }

        $exitCode = Invoke-TaskLaunchSupervisor

        $exitCode | Should -Be 1
        $state = Get-Content -LiteralPath $script:TaskLaunchStatePath -Raw | ConvertFrom-Json
        $state.status | Should -BeExactly 'spawn-failed'
        $state.attemptCount | Should -Be 1
        $state.terminalExitClass | Should -BeExactly 'child-spawn-failure'
        $state.terminalReason | Should -BeExactly 'child-spawn-failure'
        $state.schedulerRetryCount | Should -Be 0
    }

    It 'hands the matching stored cloud key to a child only through the protected helper' -Tag 'Issue02' {
        $script:Provider = 'openai'
        $script:SchedulerPolicy = 'Interactive'
        $script:ApiKey = $null
        $script:supervisorLogs = @()
        $script:supervisorChildArguments = @()
        $script:supervisorChildCredential = $null
        $script:supervisorCredential = $null
        $script:supervisorChildHidden = $false
        $script:supervisorPassword = [System.Security.SecureString]::new()
        foreach ($character in 'synthetic-task-supervisor-key'.ToCharArray()) {
            $script:supervisorPassword.AppendChar($character)
        }
        $script:supervisorPassword.MakeReadOnly()
        Mock Get-ScheduledProviderCredential {
            $script:supervisorCredential = [pscustomobject]@{
                Target = 'myTech.Today/autoresearch-win-rtx-scheduled/openai'
                PrincipalSid = 'S-1-5-21-100-200-300-1001'
                Persistence = 2
                Credential = [System.Management.Automation.PSCredential]::new(
                    'S-1-5-21-100-200-300-1001',
                    $script:supervisorPassword
                )
            }
            return $script:supervisorCredential
        }
        Mock Start-ProtectedApiKeyChild {
            param(
                [string]$FilePath,
                [string[]]$ArgumentList,
                [string]$WorkingDirectory,
                [ref]$ApiKeyReference,
                [string]$PipeEnvironmentVariable,
                [switch]$Hidden,
                [scriptblock]$OnProcessStarted
            )
            $script:supervisorChildArguments = @($ArgumentList)
            $script:supervisorChildCredential = [string]$ApiKeyReference.Value
            $script:supervisorPipeNameVariable = $PipeEnvironmentVariable
            $script:supervisorChildHidden = [bool]$Hidden
            & $OnProcessStarted 4244
            $ApiKeyReference.Value = $null
            return [pscustomobject]@{ ProcessId = 4244; ExitCode = 0 }
        }
        Mock Start-Process { throw 'Cloud credentials must use the protected pipe helper.' }
        Mock Write-Json {
            param([string]$Level, [string]$Message, [hashtable]$Extra)
            $script:supervisorLogs += (ConvertTo-Json -InputObject @{ Level = $Level; Message = $Message; Extra = $Extra } -Depth 10 -Compress)
        }

        $exitCode = Invoke-TaskLaunchSupervisor

        $exitCode | Should -Be 0
        $script:supervisorChildCredential | Should -Be 'synthetic-task-supervisor-key'
        $script:supervisorCredential.Credential | Should -BeNullOrEmpty
        $script:supervisorChildArguments -join ' ' | Should -Not -Match 'synthetic-task-supervisor-key'
        $script:supervisorPipeNameVariable | Should -Be 'AUTORESEARCH_API_KEY_PIPE'
        $script:supervisorChildHidden | Should -BeTrue
        ($script:supervisorLogs -join "`n") | Should -Not -Match 'synthetic-task-supervisor-key'
        ($script:supervisorLogs -join "`n") | Should -Match '"attemptCount":1'
        ($script:supervisorLogs -join "`n") | Should -Match '"terminalReason":"child-exit-zero"'
        ($script:supervisorLogs -join "`n") | Should -Match '"schedulerRetryCount":0'
        $stateFileText = Get-Content -LiteralPath $script:TaskLaunchStatePath -Raw
        $stateFileText | Should -Not -Match 'synthetic-task-supervisor-key'
        $stateFileContents = $stateFileText | ConvertFrom-Json
        $stateFileContents.attemptCount | Should -Be 1
        $stateFileContents.schedulerRetryCount | Should -Be 0
        Should -Invoke Start-Process -Times 0 -Exactly -Scope It
    }

    It 'stops before child startup when the scheduled credential is no longer available' -Tag 'Issue02' {
        $script:Provider = 'anthropic'
        $script:SchedulerPolicy = 'IdleOnly'
        Mock Get-ScheduledProviderCredential {
            throw 'No matching persistent anthropic credential is available for this Windows SID. Add it in Credential Manager.'
        }
        Mock Start-ProtectedApiKeyChild { throw 'The workload child must not start without a credential.' }
        Mock Start-Process { throw 'The workload child must not start without a credential.' }

        $exitCode = Invoke-TaskLaunchSupervisor

        $exitCode | Should -Be 1
        $state = Get-Content -LiteralPath $script:TaskLaunchStatePath -Raw | ConvertFrom-Json
        $state.status | Should -Be 'credential-unavailable'
        $state.attemptCount | Should -Be 0
        $state.terminalExitClass | Should -BeExactly 'credential-unavailable'
        $state.terminalReason | Should -BeExactly 'scheduled-credential-unavailable'
        $state.schedulerRetryCount | Should -Be 0
        $state.failure | Should -Match 'Credential Manager'
        $state.failure | Should -Not -Match 'synthetic'
        Should -Invoke Start-ProtectedApiKeyChild -Times 0 -Exactly -Scope It
        Should -Invoke Start-Process -Times 0 -Exactly -Scope It
    }
}

Describe 'Task launch state persistence' {
    BeforeEach {
        $script:previousLaunchScope = Get-LaunchFixtureState
        $root = New-TestRoot 'task-launch-state-writer'
        $script:LogDir = Join-Path $root 'logs'
        New-Item -ItemType Directory -Path $script:LogDir -Force | Out-Null
        $script:AggregateLog = Join-Path $script:LogDir 'autoresearch.jsonl'
        $script:TaskLaunchStatePath = Join-Path $script:LogDir 'autoresearch-task-launch.json'
        Mock New-Dir { }
        Mock Ensure-LauncherDirectoryAcl { }
        Mock Write-Json { }
    }

    AfterEach {
        Set-LaunchFixtureState -State $script:previousLaunchScope
    }

    It 'warns and throws when the state file cannot be written' {
        Mock Set-Content {
            throw 'simulated state write failure'
        }

        { Write-TaskLaunchState -State @{ status = 'starting'; parentPid = 1234 } } |
            Should -Throw '*simulated state write failure*'

        Should -Invoke Write-Json -Times 1 -Exactly -Scope It -ParameterFilter {
            $Level -eq 'warn' -and
            $Message -like 'Task launch state write failed*'
        }
        Test-Path -LiteralPath $script:TaskLaunchStatePath | Should -BeFalse
    }
}

Describe 'Update compatibility' {
    It 'keeps uv on the current minor line' {
        Mock Get-ToolVersion { return '0.11.19' } -ParameterFilter { $Name -eq 'uv' }
        Mock Get-UvReleaseVersions { return @('0.12.10', '0.11.33', '0.11.32') }

        Get-UvCompatibleTargetVersion | Should -Be '0.11.33'
    }

    It 'keeps Ollama on the current minor line' {
        Mock Get-ToolVersion { return '0.32.1' } -ParameterFilter { $Name -eq 'ollama' }
        Mock Get-WingetPackageVersions { return @('0.33.3', '0.32.15', '0.32.1') }

        Get-OllamaCompatibleTargetVersion | Should -Be '0.32.15'
    }

    It 'reads the pinned ai-powered version from package-lock' {
        Get-PinnedAiPoweredVersion | Should -Be '0.3.2'
    }

    It 'rolls back a failed update before the workload can continue' {
        $script:installCalls = @()
        $script:rollbackCalls = @()
        $script:smokeCalls = @()
        $script:pathRefreshCount = 0
        Mock Write-Json { }
        Mock Update-SessionPath { $script:pathRefreshCount++ }
        $install = {
            param([string]$TargetVersion, [string]$CurrentVersion)
            $script:installCalls += "$CurrentVersion->$TargetVersion"
        }
        $smoke = {
            param([string]$TargetVersion, [string]$CurrentVersion)
            $script:smokeCalls += "$CurrentVersion->$TargetVersion"
            if ($TargetVersion -eq '0.11.33') {
                throw 'simulated smoke failure'
            }
            return $TargetVersion
        }
        $rollback = {
            param([string]$TargetVersion, [string]$CurrentVersion)
            $script:rollbackCalls += "$CurrentVersion->$TargetVersion"
        }

        { Invoke-CompatibilityCheckedUpdateStep -ToolName 'uv' -CurrentVersion '0.11.19' -TargetVersion '0.11.33' -InstallAction $install -SmokeAction $smoke -RollbackAction $rollback } |
            Should -Throw -ExpectedMessage '*simulated smoke failure*'

        $script:installCalls | Should -Be @('0.11.19->0.11.33')
        $script:rollbackCalls | Should -Be @('0.11.33->0.11.19')
        $script:smokeCalls | Should -Be @('0.11.19->0.11.33', '0.11.19->0.11.19')
        $script:pathRefreshCount | Should -Be 2
    }

    It 'returns a structured summary when the smoke check passes' {
        $script:installCalls = @()
        $script:smokeCalls = @()
        Mock Write-Json { }
        Mock Update-SessionPath { }
        $install = {
            param([string]$TargetVersion, [string]$CurrentVersion)
            $script:installCalls += "$CurrentVersion->$TargetVersion"
        }
        $smoke = {
            param([string]$TargetVersion, [string]$CurrentVersion)
            $script:smokeCalls += "$CurrentVersion->$TargetVersion"
            return $TargetVersion
        }
        $rollback = {
            param([string]$TargetVersion, [string]$CurrentVersion)
            throw 'rollback should not run on success'
        }

        $result = Invoke-CompatibilityCheckedUpdateStep -ToolName 'ai-powered' -CurrentVersion '0.3.1' -TargetVersion '0.3.2' -InstallAction $install -SmokeAction $smoke -RollbackAction $rollback

        $result.tool | Should -Be 'ai-powered'
        $result.before | Should -Be '0.3.1'
        $result.target | Should -Be '0.3.2'
        $result.after | Should -Be '0.3.2'
        $result.updated | Should -BeTrue
        $result.rolledBack | Should -BeFalse
        $script:installCalls | Should -Be @('0.3.1->0.3.2')
        $script:smokeCalls | Should -Be @('0.3.1->0.3.2')
    }
}

Describe 'Update orchestration' {
    BeforeEach {
        $script:steps = @()
        Mock Write-Json { }
    }

    It 'reports upgraded and left-alone steps and keeps Ollama post-update behavior intact' {
        $script:Provider = 'ollama'
        Mock Invoke-UvUpdate {
            $script:steps += 'uv'
            return [pscustomobject]@{
                tool = 'uv'
                before = '0.11.19'
                target = '0.11.33'
                after = '0.11.33'
                updated = $true
                rolledBack = $false
            }
        }
        Mock Invoke-OllamaUpdate {
            $script:steps += 'ollama'
            return [pscustomobject]@{
                tool = 'ollama'
                before = '0.32.1'
                target = '0.32.15'
                after = '0.32.15'
                updated = $true
                rolledBack = $false
            }
        }
        Mock Invoke-AiPoweredUpdate {
            $script:steps += 'ai-powered'
            return [pscustomobject]@{
                tool = 'ai-powered'
                before = '0.3.2'
                target = '0.3.2'
                after = '0.3.2'
                updated = $false
                rolledBack = $false
            }
        }
        Mock Start-OllamaServer { $script:steps += 'start-ollama' }
        Mock Sync-OllamaModel { $script:steps += 'sync-model' }

        $result = Invoke-Update

        $result.Summary | Should -Match 'uv 0.11.19 -> 0.11.33'
        $result.Summary | Should -Match 'ollama 0.32.1 -> 0.32.15'
        $result.Summary | Should -Match 'ai-powered left at 0.3.2'
        $script:steps | Should -Be @('uv', 'ollama', 'ai-powered', 'start-ollama', 'sync-model')
        Should -Invoke Start-OllamaServer -Times 1 -Exactly -Scope It
        Should -Invoke Sync-OllamaModel -Times 1 -Exactly -Scope It
    }

    It 'leaves Ollama alone when another provider is selected' {
        $script:Provider = 'openai'
        Mock Invoke-UvUpdate {
            $script:steps += 'uv'
            return [pscustomobject]@{
                tool = 'uv'
                before = '0.11.19'
                target = '0.11.33'
                after = '0.11.33'
                updated = $true
                rolledBack = $false
            }
        }
        Mock Invoke-AiPoweredUpdate {
            $script:steps += 'ai-powered'
            return [pscustomobject]@{
                tool = 'ai-powered'
                before = '0.3.2'
                target = '0.3.2'
                after = '0.3.2'
                updated = $false
                rolledBack = $false
            }
        }
        Mock Start-OllamaServer { throw 'should not be called for openai provider' }
        Mock Sync-OllamaModel { throw 'should not be called for openai provider' }

        $result = Invoke-Update

        $result.Steps[1].skipped | Should -BeTrue
        $result.Steps[1].reason | Should -Match 'does not use Ollama'
        $script:steps | Should -Be @('uv', 'ai-powered')
        Should -Invoke Start-OllamaServer -Times 0 -Scope It
        Should -Invoke Sync-OllamaModel -Times 0 -Scope It
    }
}

Describe 'Unregister-LauncherTask' {
    BeforeEach {
        $script:unregisterCount = 0
        Mock Write-Json { }
        Mock Unregister-ScheduledTask { $script:unregisterCount++ }
        Mock Get-RegisteredLauncherTask { return $null }
    }

    It 'is safe to call repeatedly when the task is already absent' {
        Unregister-LauncherTask
        Unregister-LauncherTask
        $script:unregisterCount | Should -Be 0
    }
}

Describe 'GUI policy surface' {
    It 'surfaces the scheduler policy choices and explanation text' {
        $xaml = Get-LaunchGuiXaml
        $xaml | Should -Match 'PolInteractive'
        $xaml | Should -Match 'PolIdleOnly'
        $xaml | Should -Match 'PolUnattended'
        $xaml | Should -Match 'TxtPolicySummary'
        $xaml | Should -Match 'Interactive - logged-on session only, no idle wait'
        $xaml | Should -Match 'Idle-only - waits for 5 minutes idle before starting; activity or unavailable idle state stops the loop'
        $xaml | Should -Match 'Unattended - S4U logon, no active desktop required'
    }
}

Describe 'Bootstrap boundary' {
    It 'loads functions in import-only mode without invoking bootstrap commands' {
        $root = New-TestRoot 'import-only'
        $fakeGitLog = Join-Path $root 'git-invocations.log'
        $fakeGitBin = New-FakeGitCommand -Root $root -LogPath $fakeGitLog
        $checkout = Join-Path $root 'checkout'
        New-Item -ItemType Directory -Path $checkout -Force | Out-Null
        $scriptCopy = Join-Path $checkout 'launch.ps1'
        Copy-Item -LiteralPath $scriptPath -Destination $scriptCopy
        $command = @"
`$ErrorActionPreference = 'Stop'
`$env:AUTORESEARCH_DOT_SOURCE_ONLY = '1'
`$env:PATH = $(ConvertTo-SingleQuotedLiteral $fakeGitBin) + ';' + `$env:PATH
. $(ConvertTo-SingleQuotedLiteral $scriptCopy)
if (-not (Get-Command Invoke-Bootstrap -ErrorAction SilentlyContinue)) {
    throw 'Invoke-Bootstrap was not loaded.'
}
"@
        $result = Invoke-PowershellCommandForTest -Command $command
        $result.ExitCode | Should -Be 0
        Test-Path -LiteralPath $fakeGitLog | Should -BeFalse
    }

    It 'refuses a dirty canonical install and preserves tracked, untracked, and ignored files when clone would fail' {
        $root = New-TestRoot 'dirty-bootstrap-refusal'
        $fakeGitLog = Join-Path $root 'git-invocations.log'
        $fakeGitBin = New-FakeGitCommand -Root $root -LogPath $fakeGitLog
        $canonicalRepo = Join-Path $root 'canonical repo'
        $repoUrl = 'https://example.invalid/autoresearch-win-rtx-scheduled.git'
        $repoFiles = New-TemporaryGitRepository -Root $canonicalRepo -OriginUrl $repoUrl -Dirty
        $checkout = Join-Path $root 'checkout'
        New-Item -ItemType Directory -Path $checkout -Force | Out-Null
        $scriptCopy = Join-Path $checkout 'launch.ps1'
        Copy-Item -LiteralPath $scriptPath -Destination $scriptCopy

        $trackedBefore = Get-Content -LiteralPath $repoFiles.TrackedPath -Raw
        $untrackedBefore = Get-Content -LiteralPath $repoFiles.UntrackedPath -Raw
        $ignoredBefore = Get-Content -LiteralPath $repoFiles.IgnoredPath -Raw
        $result = Invoke-BootstrapTestFixture -ScriptPath $scriptCopy -CanonicalRepo $canonicalRepo -GitBin $fakeGitBin -Root $root -RepoUrl $repoUrl
        $result.ExitCode | Should -Not -Be 0
        (Get-Content -LiteralPath $repoFiles.TrackedPath -Raw) | Should -BeExactly $trackedBefore
        (Get-Content -LiteralPath $repoFiles.UntrackedPath -Raw) | Should -BeExactly $untrackedBefore
        (Get-Content -LiteralPath $repoFiles.IgnoredPath -Raw) | Should -BeExactly $ignoredBefore
        $output = $result.Output -join "`n"
        $outputText = $output -join "`n"
        $outputText | Should -Match 'Refusing to bootstrap canonical install'
        $outputText | Should -Match 'because it has\s+local changes'
        $output | Should -Match 'tracked.txt'
        $output | Should -Match 'untracked.sentinel'
        $gitLog = Get-Content -LiteralPath $fakeGitLog -Raw
        $gitLog | Should -Match 'status --porcelain'
        $gitLog | Should -Not -Match '\b(fetch|merge|clone)\b'
        Test-Path -LiteralPath (Join-Path $root 'start-process.log') | Should -BeFalse
        Test-Path -LiteralPath (Join-Path $root 'remove-item.log') | Should -BeFalse
    }

    It 'refuses an unexpected origin and preserves the existing canonical tree' {
        $root = New-TestRoot 'origin-mismatch-bootstrap'
        $fakeGitLog = Join-Path $root 'git-invocations.log'
        $fakeGitBin = New-FakeGitCommand -Root $root -LogPath $fakeGitLog
        $canonicalRepo = Join-Path $root 'canonical'
        $repoFiles = New-TemporaryGitRepository -Root $canonicalRepo -OriginUrl 'https://wrong.invalid/other.git'
        $checkout = Join-Path $root 'checkout'
        New-Item -ItemType Directory -Path $checkout -Force | Out-Null
        $scriptCopy = Join-Path $checkout 'launch.ps1'
        Copy-Item -LiteralPath $scriptPath -Destination $scriptCopy

        $trackedBefore = Get-Content -LiteralPath $repoFiles.TrackedPath -Raw
        $ignoredBefore = Get-Content -LiteralPath $repoFiles.IgnoredPath -Raw
        $expectedRepoUrl = 'https://example.invalid/autoresearch-win-rtx-scheduled.git'
        $result = Invoke-BootstrapTestFixture -ScriptPath $scriptCopy -CanonicalRepo $canonicalRepo -GitBin $fakeGitBin -Root $root -RepoUrl $expectedRepoUrl

        $result.ExitCode | Should -Not -Be 0
        (Get-Content -LiteralPath $repoFiles.TrackedPath -Raw) | Should -BeExactly $trackedBefore
        (Get-Content -LiteralPath $repoFiles.IgnoredPath -Raw) | Should -BeExactly $ignoredBefore
        $originOutput = $result.Output -join "`n"
        $originOutput | Should -Match 'origin could not be verified'
        $originOutput | Should -Match 'observed\s+1:'
        $originOutput | Should -Match 'https://wrong.invalid/other.git'
        $gitLog = Get-Content -LiteralPath $fakeGitLog -Raw
        $gitLog | Should -Match 'remote get-url --all origin'
        @((Get-Content -LiteralPath $fakeGitLog) | Where-Object { $_ -match '\b(fetch|merge)\b' }).Count | Should -Be 0
        Test-Path -LiteralPath (Join-Path $root 'start-process.log') | Should -BeFalse
        Test-Path -LiteralPath (Join-Path $root 'remove-item.log') | Should -BeFalse
    }

    It 'refuses a canonical path whose Git top-level is a different repository root' {
        $root = New-TestRoot 'wrong-top-level-bootstrap-refusal'
        $fakeGitLog = Join-Path $root 'git-invocations.log'
        $fakeGitBin = New-FakeGitCommand -Root $root -LogPath $fakeGitLog
        $repositoryRoot = Join-Path $root 'repository'
        $canonicalRepo = Join-Path $repositoryRoot 'nested'
        $repoUrl = 'https://example.invalid/autoresearch-win-rtx-scheduled.git'
        New-TemporaryGitRepository -Root $repositoryRoot -OriginUrl $repoUrl | Out-Null
        New-Item -ItemType Directory -Path (Join-Path $canonicalRepo 'scripts') -Force | Out-Null
        Set-Content -LiteralPath (Join-Path $canonicalRepo 'scripts\launch.ps1') -Value '# nested launcher fixture' -Encoding ASCII
        & git.exe -C $repositoryRoot add -- nested/scripts/launch.ps1
        if ($LASTEXITCODE -ne 0) { throw 'Could not stage the nested canonical-path fixture.' }
        & git.exe -C $repositoryRoot -c user.name=BootstrapTest -c user.email=bootstrap@example.invalid commit --quiet -m nested-launcher
        if ($LASTEXITCODE -ne 0) { throw 'Could not commit the nested canonical-path fixture.' }
        $checkout = Join-Path $root 'checkout'
        New-Item -ItemType Directory -Path $checkout -Force | Out-Null
        $scriptCopy = Join-Path $checkout 'launch.ps1'
        Copy-Item -LiteralPath $scriptPath -Destination $scriptCopy

        $result = Invoke-BootstrapTestFixture -ScriptPath $scriptCopy -CanonicalRepo $canonicalRepo -GitBin $fakeGitBin -Root $root -RepoUrl $repoUrl

        $result.ExitCode | Should -Not -Be 0
        $output = $result.Output -join "`n"
        $output | Should -Match 'Git top-level'
        $normalizedOutput = ($output -replace '\s+', '').Replace('\', '/')
        $expectedPathText = ("Expected '$canonicalRepo'" -replace '\s+', '').Replace('\', '/')
        $observedPathText = ("observed '$repositoryRoot'" -replace '\s+', '').Replace('\', '/')
        $normalizedOutput | Should -Match ([regex]::Escape($expectedPathText))
        $normalizedOutput | Should -Match ([regex]::Escape($observedPathText))
        @((Get-Content -LiteralPath $fakeGitLog) | Where-Object { $_ -match '\b(fetch|merge)\b' }).Count | Should -Be 0
        Test-Path -LiteralPath (Join-Path $root 'start-process.log') | Should -BeFalse
    }

    It 'refuses an unexpected current branch before fetch and launch' {
        $root = New-TestRoot 'wrong-branch-bootstrap-refusal'
        $fakeGitLog = Join-Path $root 'git-invocations.log'
        $fakeGitBin = New-FakeGitCommand -Root $root -LogPath $fakeGitLog
        $canonicalRepo = Join-Path $root 'canonical'
        $repoUrl = 'https://example.invalid/autoresearch-win-rtx-scheduled.git'
        New-TemporaryGitRepository -Root $canonicalRepo -OriginUrl $repoUrl | Out-Null
        & git.exe -C $canonicalRepo branch -M feature/issue-10-test
        if ($LASTEXITCODE -ne 0) { throw 'Could not set the unexpected-branch fixture.' }
        $checkout = Join-Path $root 'checkout'
        New-Item -ItemType Directory -Path $checkout -Force | Out-Null
        $scriptCopy = Join-Path $checkout 'launch.ps1'
        Copy-Item -LiteralPath $scriptPath -Destination $scriptCopy

        $result = Invoke-BootstrapTestFixture -ScriptPath $scriptCopy -CanonicalRepo $canonicalRepo -GitBin $fakeGitBin -Root $root -RepoUrl $repoUrl

        $result.ExitCode | Should -Not -Be 0
        $output = $result.Output -join "`n"
        $output | Should -Match 'current\s+branch\s+does\s+not\s+match'
        $output | Should -Match "Expected 'main'"
        $output | Should -Match 'feature/issue-10-test'
        @((Get-Content -LiteralPath $fakeGitLog) | Where-Object { $_ -match '\b(fetch|merge)\b' }).Count | Should -Be 0
        Test-Path -LiteralPath (Join-Path $root 'start-process.log') | Should -BeFalse
    }

    It 'refuses a detached canonical checkout before fetch and launch' {
        $root = New-TestRoot 'detached-bootstrap-refusal'
        $fakeGitLog = Join-Path $root 'git-invocations.log'
        $fakeGitBin = New-FakeGitCommand -Root $root -LogPath $fakeGitLog
        $canonicalRepo = Join-Path $root 'canonical'
        $repoUrl = 'https://example.invalid/autoresearch-win-rtx-scheduled.git'
        New-TemporaryGitRepository -Root $canonicalRepo -OriginUrl $repoUrl | Out-Null
        & git.exe -C $canonicalRepo checkout --detach --quiet HEAD
        if ($LASTEXITCODE -ne 0) { throw 'Could not detach the canonical checkout fixture.' }
        $checkout = Join-Path $root 'checkout'
        New-Item -ItemType Directory -Path $checkout -Force | Out-Null
        $scriptCopy = Join-Path $checkout 'launch.ps1'
        Copy-Item -LiteralPath $scriptPath -Destination $scriptCopy

        $result = Invoke-BootstrapTestFixture -ScriptPath $scriptCopy -CanonicalRepo $canonicalRepo -GitBin $fakeGitBin -Root $root -RepoUrl $repoUrl

        $result.ExitCode | Should -Not -Be 0
        $output = $result.Output -join "`n"
        $output | Should -Match 'current\s+branch\s+does\s+not\s+match'
        $output | Should -Match "Expected 'main'"
        $output | Should -Match "'HEAD'"
        @((Get-Content -LiteralPath $fakeGitLog) | Where-Object { $_ -match '\b(fetch|merge)\b' }).Count | Should -Be 0
        Test-Path -LiteralPath (Join-Path $root 'start-process.log') | Should -BeFalse
    }

    It 'updates a clean expected checkout and forwards arguments and the child exit code once' {
        $root = New-TestRoot 'clean-bootstrap-update'
        $fakeGitLog = Join-Path $root 'git-invocations.log'
        $fakeGitBin = New-FakeGitCommand -Root $root -LogPath $fakeGitLog
        $canonicalRepo = Join-Path $root 'canonical'
        $repoUrl = 'https://example.invalid/autoresearch-win-rtx-scheduled.git'
        $repoFiles = New-TemporaryGitRepository -Root $canonicalRepo -OriginUrl $repoUrl
        $checkout = Join-Path $root 'checkout'
        New-Item -ItemType Directory -Path $checkout -Force | Out-Null
        $scriptCopy = Join-Path $checkout 'launch.ps1'
        Copy-Item -LiteralPath $scriptPath -Destination $scriptCopy

        $trackedBefore = Get-Content -LiteralPath $repoFiles.TrackedPath -Raw
        $ignoredBefore = Get-Content -LiteralPath $repoFiles.IgnoredPath -Raw
        $bootstrapRevision = (& git.exe -C $canonicalRepo rev-parse --verify 'HEAD^{commit}').Trim()
        $result = Invoke-BootstrapTestFixture -ScriptPath $scriptCopy -CanonicalRepo $canonicalRepo -GitBin $fakeGitBin -Root $root -RepoUrl $repoUrl `
            -BootstrapRevision $bootstrapRevision -ChildExitCode 37 -ForwardArgs @('-NoGui', '--custom', 'value with spaces')

        $result.ExitCode | Should -Be 37
        (Get-Content -LiteralPath $repoFiles.TrackedPath -Raw) | Should -BeExactly $trackedBefore
        (Get-Content -LiteralPath $repoFiles.IgnoredPath -Raw) | Should -BeExactly $ignoredBefore
        @((Get-Content -LiteralPath $fakeGitLog) | Where-Object { $_ -match '\bfetch --no-tags --no-recurse-submodules origin main$' }) | Should -HaveCount 1
        @((Get-Content -LiteralPath $fakeGitLog) | Where-Object { $_ -match 'rev-parse --show-toplevel$' }) | Should -HaveCount 1
        @((Get-Content -LiteralPath $fakeGitLog) | Where-Object { $_ -match 'rev-parse --abbrev-ref HEAD$' }) | Should -HaveCount 1
        (& git.exe -C $canonicalRepo rev-parse --verify refs/autoresearch/bootstrap/known-good).Trim() | Should -BeExactly $bootstrapRevision
        @((Get-Content -LiteralPath (Join-Path $root 'start-process.log'))).Count | Should -Be 1
        (Get-Content -LiteralPath (Join-Path $root 'start-process.log') -Raw) | Should -Match '-NoGui\|--custom\|value with spaces'
        Test-Path -LiteralPath (Join-Path $root 'remove-item.log') | Should -BeFalse
    }

    It 'keeps the clean canonical tree when the mocked fetch fails' {
        $root = New-TestRoot 'failed-clean-bootstrap-update'
        $fakeGitLog = Join-Path $root 'git-invocations.log'
        $fakeGitBin = New-FakeGitCommand -Root $root -LogPath $fakeGitLog
        $canonicalRepo = Join-Path $root 'canonical'
        $repoUrl = 'https://example.invalid/autoresearch-win-rtx-scheduled.git'
        $repoFiles = New-TemporaryGitRepository -Root $canonicalRepo -OriginUrl $repoUrl
        $checkout = Join-Path $root 'checkout'
        New-Item -ItemType Directory -Path $checkout -Force | Out-Null
        $scriptCopy = Join-Path $checkout 'launch.ps1'
        Copy-Item -LiteralPath $scriptPath -Destination $scriptCopy

        $trackedBefore = Get-Content -LiteralPath $repoFiles.TrackedPath -Raw
        $ignoredBefore = Get-Content -LiteralPath $repoFiles.IgnoredPath -Raw
        $result = Invoke-BootstrapTestFixture -ScriptPath $scriptCopy -CanonicalRepo $canonicalRepo -GitBin $fakeGitBin -Root $root -RepoUrl $repoUrl -FetchExitCode 82

        $result.ExitCode | Should -Not -Be 0
        $output = $result.Output -join [Environment]::NewLine
        $output | Should -Match 'git fetch origin main failed'
        $output | Should -Match 'exit 82'
        (Get-Content -LiteralPath $repoFiles.TrackedPath -Raw) | Should -BeExactly $trackedBefore
        (Get-Content -LiteralPath $repoFiles.IgnoredPath -Raw) | Should -BeExactly $ignoredBefore
        @((Get-Content -LiteralPath $fakeGitLog) | Where-Object { $_ -match '\bfetch --no-tags --no-recurse-submodules origin main$' }) | Should -HaveCount 1
        Test-Path -LiteralPath (Join-Path $root 'start-process.log') | Should -BeFalse
        Test-Path -LiteralPath (Join-Path $root 'remove-item.log') | Should -BeFalse
    }

    It 'blocks a moved origin main until its exact full SHA is pinned' {
        $root = New-TestRoot 'moved-main-bootstrap-pin'
        try {
            $fakeGitLog = Join-Path $root 'git-invocations.log'
            $fakeGitBin = New-FakeGitCommand -Root $root -LogPath $fakeGitLog
            $fixture = New-LocalBootstrapGitFixture -Root $root
            $checkout = Join-Path $root 'checkout'
            New-Item -ItemType Directory -Path $checkout -Force | Out-Null
            $scriptCopy = Join-Path $checkout 'launch.ps1'
            Copy-Item -LiteralPath $scriptPath -Destination $scriptCopy

            $unapproved = Invoke-BootstrapTestFixture -ScriptPath $scriptCopy -CanonicalRepo $fixture.Canonical `
                -GitBin $fakeGitBin -Root $root -RepoUrl $fixture.Remote -UseLocalGit `
                -BootstrapRevision $fixture.PriorRevision
            $unapproved.ExitCode | Should -Not -Be 0
            $unapprovedOutput = $unapproved.Output -join "`n"
            $unapprovedOutput | Should -Match ([regex]::Escape($fixture.PriorRevision))
            $unapprovedOutput | Should -Match ([regex]::Escape($fixture.TargetRevision))
            $unapprovedOutput | Should -Match 'does not match origin/main'
            (& git.exe -C $fixture.Canonical rev-parse --verify 'HEAD^{commit}').Trim() | Should -BeExactly $fixture.PriorRevision
            (Get-Content -LiteralPath $fixture.TrackedPath -Raw) | Should -Match 'tracked baseline'
            Test-Path -LiteralPath (Join-Path $root 'start-process.log') | Should -BeFalse
            @((Get-Content -LiteralPath $fakeGitLog) | Where-Object { $_ -match '\bmerge\b' }) | Should -HaveCount 0

            $approved = Invoke-BootstrapTestFixture -ScriptPath $scriptCopy -CanonicalRepo $fixture.Canonical `
                -GitBin $fakeGitBin -Root $root -RepoUrl $fixture.Remote -UseLocalGit `
                -BootstrapRevision $fixture.TargetRevision -ChildExitCode 23 `
                -ForwardArgs @('-NoGui', '--fixture', 'value with spaces')
            $approved.ExitCode | Should -Be 23
            (& git.exe -C $fixture.Canonical rev-parse --verify 'HEAD^{commit}').Trim() | Should -BeExactly $fixture.TargetRevision
            (& git.exe -C $fixture.Canonical rev-parse --verify refs/autoresearch/bootstrap/known-good).Trim() | Should -BeExactly $fixture.PriorRevision
            (Get-Content -LiteralPath $fixture.TrackedPath -Raw) | Should -Match 'target revision content'
            @((Get-Content -LiteralPath (Join-Path $root 'start-process.log'))).Count | Should -Be 1
            (Get-Content -LiteralPath (Join-Path $root 'start-process.log') -Raw) | Should -Match '-NoGui\|--fixture\|value with spaces'
        } finally {
            Remove-TestRoot -Path $root
        }
    }

    It 'retains the prior revision and rolls back an update that fails after applying' {
        $root = New-TestRoot 'bootstrap-update-rollback'
        try {
            $fakeGitLog = Join-Path $root 'git-invocations.log'
            $fakeGitBin = New-FakeGitCommand -Root $root -LogPath $fakeGitLog
            $fixture = New-LocalBootstrapGitFixture -Root $root
            $checkout = Join-Path $root 'checkout'
            New-Item -ItemType Directory -Path $checkout -Force | Out-Null
            $scriptCopy = Join-Path $checkout 'launch.ps1'
            Copy-Item -LiteralPath $scriptPath -Destination $scriptCopy

            $result = Invoke-BootstrapTestFixture -ScriptPath $scriptCopy -CanonicalRepo $fixture.Canonical `
                -GitBin $fakeGitBin -Root $root -RepoUrl $fixture.Remote -UseLocalGit `
                -BootstrapRevision $fixture.TargetRevision -FailMergeAfterApply

            $result.ExitCode | Should -Not -Be 0
            $output = $result.Output -join "`n"
            $output | Should -Match 'Restored prior\s+commit'
            $output | Should -Match ([regex]::Escape($fixture.PriorRevision))
            (& git.exe -C $fixture.Canonical rev-parse --verify 'HEAD^{commit}').Trim() | Should -BeExactly $fixture.PriorRevision
            (& git.exe -C $fixture.Canonical rev-parse --verify refs/autoresearch/bootstrap/known-good).Trim() | Should -BeExactly $fixture.PriorRevision
            (Get-Content -LiteralPath $fixture.TrackedPath -Raw) | Should -Match 'tracked baseline'
            Test-Path -LiteralPath (Join-Path $root 'start-process.log') | Should -BeFalse
            @((Get-Content -LiteralPath $fakeGitLog) | Where-Object { $_ -match '\breset --hard' }) | Should -HaveCount 1
        } finally {
            Remove-TestRoot -Path $root
        }
    }

    It 'clones without checking out an unpinned main revision' {
        $root = New-TestRoot 'bootstrap-first-clone-pin'
        try {
            $fakeGitLog = Join-Path $root 'git-invocations.log'
            $fakeGitBin = New-FakeGitCommand -Root $root -LogPath $fakeGitLog
            $fixture = New-LocalBootstrapGitFixture -Root $root
            $newCanonical = Join-Path $root 'first-install'
            $checkout = Join-Path $root 'checkout'
            New-Item -ItemType Directory -Path $checkout -Force | Out-Null
            $scriptCopy = Join-Path $checkout 'launch.ps1'
            Copy-Item -LiteralPath $scriptPath -Destination $scriptCopy

            $missingPin = Invoke-BootstrapTestFixture -ScriptPath $scriptCopy -CanonicalRepo $newCanonical `
                -GitBin $fakeGitBin -Root $root -RepoUrl $fixture.Remote -UseLocalGit -AllowClone `
                -BootstrapRevision ''
            $missingPin.ExitCode | Should -Not -Be 0
            ($missingPin.Output -join "`n") | Should -Match 'expected a full reviewed commit SHA'
            ($missingPin.Output -join "`n") | Should -Match ([regex]::Escape($fixture.TargetRevision))
            Test-Path -LiteralPath (Join-Path $newCanonical 'scripts\launch.ps1') | Should -BeFalse
            Test-Path -LiteralPath (Join-Path $root 'start-process.log') | Should -BeFalse

            $unapproved = Invoke-BootstrapTestFixture -ScriptPath $scriptCopy -CanonicalRepo $newCanonical `
                -GitBin $fakeGitBin -Root $root -RepoUrl $fixture.Remote -UseLocalGit -AllowClone `
                -BootstrapRevision $fixture.PriorRevision
            $unapproved.ExitCode | Should -Not -Be 0
            $unapprovedOutput = $unapproved.Output -join "`n"
            $unapprovedOutput | Should -Match ([regex]::Escape($fixture.TargetRevision))
            Test-Path -LiteralPath (Join-Path $newCanonical 'scripts\launch.ps1') | Should -BeFalse
            (& git.exe -C $newCanonical config --local --get autoresearch.bootstrapPendingRevisionApproval).Trim() | Should -BeExactly 'true'
            Test-Path -LiteralPath (Join-Path $root 'start-process.log') | Should -BeFalse

            $approved = Invoke-BootstrapTestFixture -ScriptPath $scriptCopy -CanonicalRepo $newCanonical `
                -GitBin $fakeGitBin -Root $root -RepoUrl $fixture.Remote -UseLocalGit -AllowClone `
                -BootstrapRevision $fixture.TargetRevision -ChildExitCode 19
            if ($approved.ExitCode -ne 19) {
                throw "Expected the approved initial clone to return child exit 19, got $($approved.ExitCode). Output: $($approved.Output -join "`n")"
            }
            Test-Path -LiteralPath (Join-Path $newCanonical 'scripts\launch.ps1') | Should -BeTrue
            (& git.exe -C $newCanonical rev-parse --verify 'HEAD^{commit}').Trim() | Should -BeExactly $fixture.TargetRevision
            (& git.exe -C $newCanonical config --local --get autoresearch.bootstrapPendingRevisionApproval 2>$null) | Should -BeNullOrEmpty
            @((Get-Content -LiteralPath (Join-Path $root 'start-process.log'))).Count | Should -Be 1
        } finally {
            Remove-TestRoot -Path $root
        }
    }

    It 'skips bootstrap when -NoBootstrap is used and still reaches local entry points' {
        $root = New-TestRoot 'no-bootstrap'
        $fakeGitLog = Join-Path $root 'git-invocations.log'
        $fakeGitBin = New-FakeGitCommand -Root $root -LogPath $fakeGitLog
        $checkout = Join-Path $root 'checkout'
        New-Item -ItemType Directory -Path $checkout -Force | Out-Null
        $scriptCopy = Join-Path $checkout 'launch.ps1'
        Copy-Item -LiteralPath $scriptPath -Destination $scriptCopy
        $logDir = Join-Path $root 'logs'
$command = @"
`$ErrorActionPreference = 'Stop'
function Get-ScheduledTask {
    [CmdletBinding()]
    param(
        [string]`$TaskPath,
        [string]`$TaskName
    )
    return $null
}
function Unregister-ScheduledTask {
    [CmdletBinding()]
    param(
        [string]`$TaskPath,
        [string]`$TaskName
    )
}
& $(ConvertTo-SingleQuotedLiteral $scriptCopy) -NoBootstrap -Debug -Unregister -LogDir $(ConvertTo-SingleQuotedLiteral $logDir)
"@
        $result = Invoke-PowershellCommandForTest -Command $command -Environment @{ HOMEDRIVE = $root; PATH = "$fakeGitBin;$env:PATH" }
        $result.ExitCode | Should -Be 0
        $output = $result.Output -join "`n"
        $output | Should -Match '(-NoBootstrap was supplied|Import-only mode enabled via AUTORESEARCH_DOT_SOURCE_ONLY)'
        Test-Path -LiteralPath $fakeGitLog | Should -BeFalse
    }
}

Describe 'Launcher quick-start guidance' {
    It 'defaults to a local checkout workflow instead of remote execution' {
        $source = Get-Content -LiteralPath $scriptPath -Raw
        $headerEnd = $source.IndexOf('<#')
        $headerEnd | Should -BeGreaterThan 0
        $header = $source.Substring(0, $headerEnd)

        $header | Should -Match '(?m)^# Local Quick Start\.'
        $header | Should -Match '(?m)^#\s+git clone https://github\.com/mytech-today-now/autoresearch-win-rtx-scheduled\.git\r?$'
        $header | Should -Match '(?m)^#\s+powershell -NoProfile -ExecutionPolicy Bypass -File \.\\scripts\\launch\.ps1\r?$'
        $header | Should -Not -Match '(?is)\biwr\b.*\biex\b'
        $source | Should -Not -Match '(?is)\biwr\b.*\biex\b'
    }
}

Describe 'Pester bootstrap' {
    It 'reports a clear setup error when only an older Pester version is visible' {
        $root = New-TestRoot 'pester-bootstrap'
        $moduleRoot = Join-Path $root 'modules'
        Write-FakePesterModule -Root $moduleRoot -Version '4.10.0' | Out-Null
        $installScript = (Resolve-Path -LiteralPath (Join-Path $PSScriptRoot '..\scripts\install-pester.ps1')).Path
        $command = @"
`$ErrorActionPreference = 'Stop'
function Install-Module {
    throw 'simulated install failure'
}
& $(ConvertTo-SingleQuotedLiteral $installScript) -RequiredVersion 5.0.0
"@
        $result = Invoke-PowershellCommandForTest -Command $command -Environment @{
            PSModulePath = $moduleRoot
        }
        $result.ExitCode | Should -Not -Be 0
        $output = $result.Output -join "`n"
        $output | Should -Match 'Pester 5\.0\.0'
        $output | Should -Match 'Available Pester versions before bootstrap: 4\.10\.0'
        $output | Should -Match 'Install-Module Pester -Scope CurrentUser -RequiredVersion 5\.0\.0 -Force -AllowClobber'
        $output | Should -Match 'simulated install failure'
    }
}

Describe 'Protected API-key bootstrap handoff' {
    It 'omits the API key while preserving non-secret relaunch argument order' {
        $syntheticCredential = 'synthetic-forwarding-credential-only'
        $boundArguments = [ordered]@{
            Provider = 'openai'
            Model = 'gpt-test-model'
            ApiKey = $syntheticCredential
            AzureDeployment = 'test-deployment'
            NoGui = [System.Management.Automation.SwitchParameter]::new($true)
        }

        $forwardArguments = ConvertTo-ForwardArgs -Bound $boundArguments

        ($forwardArguments -join [char]0) | Should -BeExactly (
            ('-Provider' + [char]0 + 'openai' + [char]0 + '-Model' + [char]0 + 'gpt-test-model' + [char]0 +
             '-AzureDeployment' + [char]0 + 'test-deployment' + [char]0 + '-NoGui')
        )
        (Format-CommandLineArgumentList -Arguments $forwardArguments) | Should -Not -Match ([regex]::Escape($syntheticCredential))
    }

    It 'quotes Windows child arguments without changing values that contain spaces' {
        $arguments = @('-Provider', 'openai', '-Model', 'test model', '-Description', 'a "quoted" value')

        $formatted = Format-WindowsProcessArguments -Arguments $arguments

        $formatted | Should -BeExactly '"-Provider" "openai" "-Model" "test model" "-Description" "a \"quoted\" value"'
    }

    It 'creates a named pipe ACL limited to the current Windows user' {
        $handoff = New-ProtectedApiKeyPipe
        try {
            $handoff.Name | Should -Match '^autoresearch-api-[0-9a-f]{32}$'
            $rules = @($handoff.Security.GetAccessRules(
                $true,
                $true,
                [System.Security.Principal.SecurityIdentifier]
            ))
            $rules | Should -HaveCount 1
            $rules[0].IdentityReference.Value | Should -BeExactly ([System.Security.Principal.WindowsIdentity]::GetCurrent().User.Value)
            $rules[0].AccessControlType | Should -Be ([System.Security.AccessControl.AccessControlType]::Allow)
        } finally {
            if ($null -ne $handoff.Stream) { $handoff.Stream.Dispose() }
        }
    }

    It 'rejects an oversized payload length before reading credential bytes' {
        $root = New-TestRoot 'protected-api-key-oversized-payload'
        $childPath = Join-Path $root 'oversized-payload-child.ps1'
        $launchAst = [System.Management.Automation.Language.Parser]::ParseFile($scriptPath, [ref]$null, [ref]$null)
        $receiveFunction = $launchAst.Find({
            param($node)
            $node -is [System.Management.Automation.Language.FunctionDefinitionAst] -and
                $node.Name -eq 'Receive-ProtectedApiKey'
        }, $true)
        $receiveFunction | Should -Not -BeNullOrEmpty

        $childContent = @'
param([Parameter(Mandatory)][string]$ResultPath)
'@
        $childContent += "`r`n" + $receiveFunction.Extent.Text + @'

$pipeVariable = 'AUTORESEARCH_API_KEY_PIPE'
$pipeName = [Environment]::GetEnvironmentVariable($pipeVariable, 'Process')
[Environment]::SetEnvironmentVariable($pipeVariable, $null, 'Process')
$message = $null
try {
    [void](Receive-ProtectedApiKey -PipeName $pipeName -ConnectTimeoutMilliseconds 5000)
    $message = 'The receiver unexpectedly accepted an oversized payload.'
} catch {
    $message = $_.Exception.Message
} finally {
    [System.IO.File]::WriteAllText($ResultPath, [string]$message)
}
exit 0
'@
        Set-Content -LiteralPath $childPath -Value $childContent -Encoding UTF8

        $handoff = New-ProtectedApiKeyPipe
        $childProcess = $null
        $writer = $null
        try {
            $shellPath = (Get-Process -Id $PID).Path
            $childProcess = Start-ProtectedApiKeyProcess -FilePath $shellPath -ArgumentList @(
                '-NoProfile', '-ExecutionPolicy', 'Bypass', '-File', $childPath,
                '-ResultPath', (Join-Path $root 'receiver-result.txt')
            ) -PipeName $handoff.Name -PipeEnvironmentVariable 'AUTORESEARCH_API_KEY_PIPE'

            $connectionTask = $handoff.Stream.WaitForConnectionAsync()
            $connectionTask.Wait(5000) | Should -BeTrue
            $writer = New-Object System.IO.BinaryWriter($handoff.Stream, (New-Object System.Text.UTF8Encoding($false)), $true)
            $writer.Write([int]65537)
            $writer.Flush()

            $childProcess.WaitForExit(5000) | Should -BeTrue
            $childProcess.ExitCode | Should -Be 0
            (Get-Content -LiteralPath (Join-Path $root 'receiver-result.txt') -Raw) |
                Should -BeExactly 'The protected API-key handoff could not be read or approved.'
        } finally {
            if ($null -ne $writer) { $writer.Dispose() }
            if ($null -ne $childProcess -and -not $childProcess.HasExited) {
                $childProcess.Kill()
                $childProcess.WaitForExit()
            }
            if ($null -ne $handoff.Stream) { $handoff.Stream.Dispose() }
        }
    }

    It 'delivers a synthetic key to a disposable child once without exposing it in either command line or logs' {
        $root = New-TestRoot 'protected-api-key-handoff'
        $childPath = Join-Path $root 'protected-child.ps1'
        $launchAst = [System.Management.Automation.Language.Parser]::ParseFile($scriptPath, [ref]$null, [ref]$null)
        $receiveFunction = $launchAst.Find({
            param($node)
            $node -is [System.Management.Automation.Language.FunctionDefinitionAst] -and
                $node.Name -eq 'Receive-ProtectedApiKey'
        }, $true)
        $receiveFunction | Should -Not -BeNullOrEmpty

        $childContent = @'
param(
    [Parameter(Mandatory)][string]$ExpectedHash,
    [Parameter(Mandatory)][string]$ResultPath,
    [Parameter(Mandatory)][string]$LogPath,
    [string]$NonSecretValue,
    [int]$ChildExitCode = 0
)
'@
        $childContent += "`r`n" + $receiveFunction.Extent.Text + @'

$pipeVariable = 'AUTORESEARCH_API_KEY_PIPE'
$pipeName = [Environment]::GetEnvironmentVariable($pipeVariable, 'Process')
[Environment]::SetEnvironmentVariable($pipeVariable, $null, 'Process')
$locatorClearedBeforeStartup = [string]::IsNullOrEmpty([Environment]::GetEnvironmentVariable($pipeVariable, 'Process'))
$credential = Receive-ProtectedApiKey -PipeName $pipeName
$providerStartCount = 0
function Start-ProviderFixture {
    param([string]$Value, [string]$Expected)
    $script:providerStartCount++
    $valueBytes = [Text.Encoding]::UTF8.GetBytes($Value)
    $sha = [Security.Cryptography.SHA256]::Create()
    try {
        $actual = [BitConverter]::ToString($sha.ComputeHash($valueBytes)).Replace('-', '').ToLowerInvariant()
        return $actual -ceq $Expected
    } finally {
        [Array]::Clear($valueBytes, 0, $valueBytes.Length)
        $sha.Dispose()
    }
}
$providerReceivedCredential = Start-ProviderFixture -Value $credential -Expected $ExpectedHash
$credential = $null
$credentialClearedAfterStartup = [string]::IsNullOrEmpty($credential)
$processInfo = Get-CimInstance -ClassName Win32_Process -Filter ('ProcessId = ' + $PID)
$state = [ordered]@{
    providerReceivedCredential = $providerReceivedCredential
    providerStartCount = $providerStartCount
    locatorClearedBeforeStartup = $locatorClearedBeforeStartup
    locatorClearedAfterStartup = [string]::IsNullOrEmpty([Environment]::GetEnvironmentVariable($pipeVariable, 'Process'))
    credentialClearedAfterStartup = $credentialClearedAfterStartup
    nonSecretValue = $NonSecretValue
    commandLine = $processInfo.CommandLine
}
[System.IO.File]::WriteAllText($ResultPath, ($state | ConvertTo-Json -Compress))
[System.IO.File]::WriteAllText($LogPath, '{"message":"provider startup complete"}')
exit $ChildExitCode
'@
        Set-Content -LiteralPath $childPath -Value $childContent -Encoding UTF8

        $syntheticCredential = 'synthetic-handoff-credential-only-5cb6a8'
        $keyBytes = [Text.Encoding]::UTF8.GetBytes($syntheticCredential)
        $sha = [Security.Cryptography.SHA256]::Create()
        try {
            $expectedHash = [BitConverter]::ToString($sha.ComputeHash($keyBytes)).Replace('-', '').ToLowerInvariant()
        } finally {
            [Array]::Clear($keyBytes, 0, $keyBytes.Length)
            $sha.Dispose()
        }

        $shellPath = (Get-Process -Id $PID).Path
        $originalPipeLocator = [Environment]::GetEnvironmentVariable('AUTORESEARCH_API_KEY_PIPE', 'Process')
        [Environment]::SetEnvironmentVariable('AUTORESEARCH_API_KEY_PIPE', 'existing-parent-value', 'Process')
        try {
            $parentCommandLine = Get-CurrentProcessCommandLine
            $parentCommandLine | Should -Not -Match ([regex]::Escape($syntheticCredential))

            foreach ($childExitCode in @(0, 19)) {
                $resultPath = Join-Path $root ("child-result-$childExitCode.json")
                $logPath = Join-Path $root ("child-log-$childExitCode.jsonl")
                $arguments = @(
                    '-NoProfile', '-ExecutionPolicy', 'Bypass', '-File', $childPath,
                    '-ExpectedHash', $expectedHash,
                    '-ResultPath', $resultPath,
                    '-LogPath', $logPath,
                    '-NonSecretValue', 'non-secret option with spaces',
                    '-ChildExitCode', [string]$childExitCode
                )

                $apiKeyForChild = $syntheticCredential
                $childResult = Start-ProtectedApiKeyChild -FilePath $shellPath -ArgumentList $arguments `
                    -ApiKeyReference ([ref]$apiKeyForChild) -PipeEnvironmentVariable 'AUTORESEARCH_API_KEY_PIPE' -Hidden
                $childResult.ExitCode | Should -Be $childExitCode
                $apiKeyForChild | Should -BeNullOrEmpty
                [Environment]::GetEnvironmentVariable('AUTORESEARCH_API_KEY_PIPE', 'Process') | Should -BeExactly 'existing-parent-value'
                $result = Get-Content -LiteralPath $resultPath -Raw | ConvertFrom-Json
                $result.providerReceivedCredential | Should -BeTrue
                $result.providerStartCount | Should -Be 1
                $result.locatorClearedBeforeStartup | Should -BeTrue
                $result.locatorClearedAfterStartup | Should -BeTrue
                $result.credentialClearedAfterStartup | Should -BeTrue
                $result.nonSecretValue | Should -BeExactly 'non-secret option with spaces'
                $result.commandLine | Should -Not -Match ([regex]::Escape($syntheticCredential))
                $result.commandLine | Should -Not -Match 'autoresearch-api-[0-9a-f]{32}'
                (Get-Content -LiteralPath $logPath -Raw) | Should -Not -Match ([regex]::Escape($syntheticCredential))
            }
        } finally {
            [Environment]::SetEnvironmentVariable('AUTORESEARCH_API_KEY_PIPE', $originalPipeLocator, 'Process')
        }
    }

    It 'fails closed when protected storage is unavailable and starts no child' {
        Mock New-ProtectedApiKeyPipe { throw 'simulated secure pipe creation failure' }
        Mock Start-ProtectedApiKeyProcess { throw 'A child process must not start when secure pipe creation fails.' }

        $message = $null
        $apiKeyForChild = 'synthetic-unavailable-storage-credential'
        try {
            Start-ProtectedApiKeyChild -FilePath 'powershell.exe' -ArgumentList @('-NoProfile') `
                -ApiKeyReference ([ref]$apiKeyForChild) -PipeEnvironmentVariable 'AUTORESEARCH_API_KEY_PIPE'
        } catch {
            $message = $_.Exception.Message
        }

        $message | Should -Match 'Protected API-key handoff failed before provider startup'
        $message | Should -Not -Match 'synthetic-unavailable-storage-credential'
        $apiKeyForChild | Should -BeNullOrEmpty
        Should -Invoke Start-ProtectedApiKeyProcess -Times 0 -Exactly -Scope It
    }

    It 'preserves the parent pipe locator and disposes the pipe if child startup fails' {
        $handoff = New-ProtectedApiKeyPipe
        $script:startupFailureHandoff = $handoff
        Mock New-ProtectedApiKeyPipe { return $script:startupFailureHandoff }
        Mock Start-ProtectedApiKeyProcess { throw 'simulated unexpected process-start failure' }
        $originalPipeLocator = [Environment]::GetEnvironmentVariable('AUTORESEARCH_API_KEY_PIPE', 'Process')
        [Environment]::SetEnvironmentVariable('AUTORESEARCH_API_KEY_PIPE', 'existing-parent-value', 'Process')
        try {
            $message = $null
            $apiKeyForChild = 'synthetic-start-failure-credential'
            try {
                Start-ProtectedApiKeyChild -FilePath 'powershell.exe' -ArgumentList @('-NoProfile') `
                    -ApiKeyReference ([ref]$apiKeyForChild) -PipeEnvironmentVariable 'AUTORESEARCH_API_KEY_PIPE'
            } catch {
                $message = $_.Exception.Message
            }

            $message | Should -Match 'Protected API-key handoff failed before provider startup'
            $message | Should -Not -Match 'synthetic-start-failure-credential'
            $apiKeyForChild | Should -BeNullOrEmpty
            [Environment]::GetEnvironmentVariable('AUTORESEARCH_API_KEY_PIPE', 'Process') | Should -BeExactly 'existing-parent-value'
            $disposeException = $null
            try { $handoff.Stream.WriteByte(0) } catch { $disposeException = $_.Exception.InnerException }
            $disposeException | Should -Not -BeNullOrEmpty
            $disposeException.GetType().FullName | Should -BeExactly 'System.ObjectDisposedException'
            Should -Invoke Start-ProtectedApiKeyProcess -Times 1 -Exactly -Scope It
        } finally {
            [Environment]::SetEnvironmentVariable('AUTORESEARCH_API_KEY_PIPE', $originalPipeLocator, 'Process')
            if ($null -ne $handoff.Stream) { $handoff.Stream.Dispose() }
            $script:startupFailureHandoff = $null
        }
    }

    It 'moves the key into provider startup state and clears the launcher parameter' {
        $syntheticCredential = 'synthetic-provider-startup-credential-only'
        $script:Provider = 'openai'
        $script:ApiKey = $syntheticCredential
        Clear-ProviderApiKeyEnvironment

        Set-WorkloadEnvironment

        $script:ApiKey | Should -BeNullOrEmpty
        $script:ProviderApiKeyForAi | Should -BeExactly $syntheticCredential
        [Environment]::GetEnvironmentVariable('OPENAI_API_KEY', 'Process') | Should -BeNullOrEmpty
    }
}

Describe 'Provider verification' {
    It 'allows launcher env forwarding' {
        $root = New-TestRoot 'provider-launcher'
        Write-ProviderVerificationFixture -Root $root
        Set-Content -LiteralPath (Join-Path $root 'scripts\launch.ps1') -Value @'
param([string]$ApiKey)
if ($ApiKey) {
    [Environment]::SetEnvironmentVariable('OPENAI_API_KEY', $ApiKey, 'Process')
    [Environment]::SetEnvironmentVariable('ANTHROPIC_API_KEY', $ApiKey, 'Process')
    [Environment]::SetEnvironmentVariable('AZURE_OPENAI_API_KEY', $ApiKey, 'Process')
}
'@ -Encoding ASCII
        $result = Invoke-ProviderVerificationForTest -Root $root
        $result.ExitCode | Should -Be 0
        ($result.Output -join "`n") | Should -Match 'Provider verification passed'
    }

    It 'fails on a direct provider SDK import' {
        $root = New-TestRoot 'provider-direct'
        Write-ProviderVerificationFixture -Root $root
        $providerPackage = 'open' + 'ai'
        Set-Content -LiteralPath (Join-Path $root 'src\sample.mjs') -Value @"
import OpenAI from "$providerPackage";
export const client = new OpenAI({ apiKey: process.env.OPENAI_API_KEY });
"@ -Encoding ASCII
        $result = Invoke-ProviderVerificationForTest -Root $root
        $result.ExitCode | Should -Not -Be 0
        ($result.Output -join "`n") | Should -Match 'disallowed direct provider usage'
    }

    It 'fails on a copied launcher with direct provider usage' {
        $root = New-TestRoot 'provider-launch-copy'
        Write-ProviderVerificationFixture -Root $root
        $providerPackage = 'open' + 'ai'
        Set-Content -LiteralPath (Join-Path $root 'scripts\launch copy 2.ps1') -Value @"
# import OpenAI from "$providerPackage";
"@ -Encoding ASCII
        $result = Invoke-ProviderVerificationForTest -Root $root
        $result.ExitCode | Should -Not -Be 0
        ($result.Output -join "`n") | Should -Match 'disallowed direct provider usage'
    }

    It 'fails on a Python provider literal' {
        $root = New-TestRoot 'provider-python'
        Write-ProviderVerificationFixture -Root $root
        Set-Content -LiteralPath (Join-Path $root 'train.py') -Value @'
provider_name = "openai"
'@ -Encoding ASCII
        $result = Invoke-ProviderVerificationForTest -Root $root
        $result.ExitCode | Should -Not -Be 0
        ($result.Output -join "`n") | Should -Match 'disallowed direct provider usage'
    }

    It 'fails on provider key names in checked-in source files' {
        $root = New-TestRoot 'provider-config'
        Write-ProviderVerificationFixture -Root $root
        Set-Content -LiteralPath (Join-Path $root 'src\sample.ps1') -Value @'
param([string]$ApiKey)
if ($ApiKey) {
    [Environment]::SetEnvironmentVariable('OPENAI_API_KEY', $ApiKey, 'Process')
}
'@ -Encoding ASCII
        $result = Invoke-ProviderVerificationForTest -Root $root
        $result.ExitCode | Should -Not -Be 0
        ($result.Output -join "`n") | Should -Match 'disallowed provider configuration'
    }

    It 'ignores local .env files' {
        $root = New-TestRoot 'provider-env'
        Write-ProviderVerificationFixture -Root $root
        Set-Content -LiteralPath (Join-Path $root '.env') -Value @'
OPENAI_API_KEY=local-secret
ANTHROPIC_API_KEY=local-secret
AZURE_OPENAI_API_KEY=local-secret
'@ -Encoding ASCII
        $result = Invoke-ProviderVerificationForTest -Root $root
        $result.ExitCode | Should -Be 0
        ($result.Output -join "`n") | Should -Match 'Provider verification passed'
    }
}

Describe 'Aggregate log rotation' {
    BeforeEach {
        $script:previousLaunchScope = Get-LaunchFixtureState
        $root = New-TestRoot 'aggregate-log-rotation'
        $script:LogDir = Join-Path $root 'logs'
        New-Item -ItemType Directory -Path $script:LogDir -Force | Out-Null
        $script:AggregateLog = Join-Path $script:LogDir 'autoresearch.jsonl'
        $script:RunLogPath = Join-Path $script:LogDir 'synthetic-run.jsonl'
        $script:AggregateLogMaxBytes = 2048
        $script:AggregateLogArchiveRetentionCount = 2
        $script:AggregateLogMutexWaitMilliseconds = 5000
        $script:DebugEnabled = $false
        $script:LauncherAclFailure = $null
        $script:LauncherAclStatus = @{}

        Mock Ensure-LauncherDirectoryAcl {
            return [pscustomobject]@{
                Path = $Path; IsHardened = $true; Status = 'Verified'
                FailureOperation = $null; Reason = $null
            }
        }
        Mock Write-Host { }
    }

    AfterEach {
        Set-LaunchFixtureState -State $script:previousLaunchScope
    }

    It 'bounds aggregate bytes, keeps newest records, and retains valid JSONL' {
        for ($sequence = 1; $sequence -le 40; $sequence++) {
            Write-Json -Level debug -Message ("synthetic rotation record $sequence " + ('x' * 180)) -Extra @{
                sequence = $sequence
            }
        }

        $archives = @(Get-AggregateLogArchivePaths -AggregateLogPath $script:AggregateLog)
        $segments = @((Get-Item -LiteralPath $script:AggregateLog)) + @($archives)
        $totalBytes = [long]0
        $parsed = @(
            foreach ($segment in $segments) {
                $totalBytes += [long]$segment.Length
                foreach ($line in (Get-Content -LiteralPath $segment.FullName)) {
                    if (-not [string]::IsNullOrWhiteSpace($line)) {
                        $line | ConvertFrom-Json -ErrorAction Stop
                    }
                }
            }
        )

        $archives.Count | Should -BeLessOrEqual $script:AggregateLogArchiveRetentionCount
        (Get-Item -LiteralPath $script:AggregateLog).Length | Should -BeLessOrEqual $script:AggregateLogMaxBytes
        $totalBytes | Should -BeLessOrEqual ($script:AggregateLogMaxBytes * ($script:AggregateLogArchiveRetentionCount + 1))
        $parsed | Where-Object {
            $sequenceProperty = $_.PSObject.Properties['sequence']
            $null -ne $sequenceProperty -and $sequenceProperty.Value -eq 40
        } | Should -Not -BeNullOrEmpty
        $lastActiveRecord = (Get-Content -LiteralPath $script:AggregateLog | Select-Object -Last 1) | ConvertFrom-Json
        $lastActiveRecord.sequence | Should -Be 40
        $parsed | Where-Object { $null -ne $_.PSObject.Properties['rotation'] } | Should -Not -BeNullOrEmpty
        $parsed | Where-Object {
            $retentionProperty = $_.PSObject.Properties['retention']
            $null -ne $retentionProperty -and $retentionProperty.Value.phase -eq 'completed'
        } | Should -Not -BeNullOrEmpty

        $runRecords = @(Get-Content -LiteralPath $script:RunLogPath | ForEach-Object { $_ | ConvertFrom-Json })
        $runRecords | Should -HaveCount 40
        $runRecords[0].sequence | Should -Be 1
        $runRecords[-1].sequence | Should -Be 40
    }

    It 'preserves the only existing aggregate copy when the handoff fails' {
        $script:AggregateLogMaxBytes = 2048
        $seedLines = New-Object System.Collections.Generic.List[string]
        $seedBytes = 0
        $seedSequence = 0
        while ($seedBytes -lt 1450) {
            $seedSequence++
            $seed = [ordered]@{
                ts = [datetime]::UtcNow.ToString('o')
                level = 'debug'
                msg = "synthetic prior record $seedSequence " + ('p' * 150)
            }
            $seedLine = $seed | ConvertTo-Json -Compress
            $seedLines.Add($seedLine) | Out-Null
            $seedBytes += [System.Text.Encoding]::UTF8.GetByteCount($seedLine + [Environment]::NewLine)
        }
        $triggerMessage = 'synthetic handoff trigger ' + ('t' * 700)
        $trigger = [ordered]@{ ts = [datetime]::UtcNow.ToString('o'); level = 'debug'; msg = $triggerMessage }
        $triggerBytes = [System.Text.Encoding]::UTF8.GetByteCount(($trigger | ConvertTo-Json -Compress) + [Environment]::NewLine)
        ($seedBytes + $triggerBytes) | Should -BeGreaterThan $script:AggregateLogMaxBytes
        [System.IO.File]::WriteAllText(
            $script:AggregateLog,
            (($seedLines -join [Environment]::NewLine) + [Environment]::NewLine),
            (New-Object System.Text.UTF8Encoding($false))
        )
        $original = [Convert]::ToBase64String([System.IO.File]::ReadAllBytes($script:AggregateLog))

        Mock Move-AggregateLogFile {
            param([string]$Source, [string]$Destination)
            if ($Source.EndsWith('.rotation.tmp', [System.StringComparison]::OrdinalIgnoreCase)) {
                throw 'synthetic atomic handoff failure'
            }
            [System.IO.File]::Move($Source, $Destination)
        }

        { Write-Json -Level debug -Message $triggerMessage } | Should -Throw '*Aggregate launcher log write or rotation failed*'

        [Convert]::ToBase64String([System.IO.File]::ReadAllBytes($script:AggregateLog)) | Should -BeExactly $original
        @(Get-AggregateLogArchivePaths -AggregateLogPath $script:AggregateLog) | Should -HaveCount 0
        Should -Invoke Move-AggregateLogFile -Times 3 -Exactly -Scope It
    }

    It 'keeps oversized event details in the per-run log and bounds the aggregate summary' {
        $largeMessage = 'synthetic oversized event ' + ('d' * 5000)

        Write-Json -Level error -Message $largeMessage -Extra @{ marker = 'synthetic-only' }

        (Get-Item -LiteralPath $script:AggregateLog).Length | Should -BeLessOrEqual $script:AggregateLogMaxBytes
        $aggregateRecord = (Get-Content -LiteralPath $script:AggregateLog -Raw).Trim() | ConvertFrom-Json
        $aggregateRecord.truncated | Should -BeTrue
        $aggregateRecord.msg | Should -Match 'exceeded the aggregate record limit'
        $runRecord = (Get-Content -LiteralPath $script:RunLogPath -Raw).Trim() | ConvertFrom-Json
        $runRecord.msg | Should -BeExactly $largeMessage
        $runRecord.marker | Should -BeExactly 'synthetic-only'
    }

    It 'compacts a legacy oversized aggregate while retaining newest records and failure context' {
        $legacyLines = New-Object System.Collections.Generic.List[string]
        for ($sequence = 1; $sequence -le 18; $sequence++) {
            $legacy = [ordered]@{
                ts = [datetime]::UtcNow.AddMinutes(-$sequence).ToString('o')
                level = if ($sequence -eq 1) { 'error' } else { 'info' }
                msg = "synthetic legacy record $sequence " + ('l' * 240)
                sequence = $sequence
            }
            $legacyLines.Add(($legacy | ConvertTo-Json -Compress)) | Out-Null
        }
        [System.IO.File]::WriteAllText(
            $script:AggregateLog,
            (($legacyLines -join [Environment]::NewLine) + [Environment]::NewLine),
            (New-Object System.Text.UTF8Encoding($false))
        )
        (Get-Item -LiteralPath $script:AggregateLog).Length | Should -BeGreaterThan $script:AggregateLogMaxBytes

        Write-Json -Level info -Message 'synthetic post-compaction event' -Extra @{ sequence = 99 }

        (Get-Item -LiteralPath $script:AggregateLog).Length | Should -BeLessOrEqual $script:AggregateLogMaxBytes
        $parsed = @(Get-Content -LiteralPath $script:AggregateLog | ForEach-Object { $_ | ConvertFrom-Json -ErrorAction Stop })
        $parsed | Where-Object {
            $sequenceProperty = $_.PSObject.Properties['sequence']
            $null -ne $sequenceProperty -and $sequenceProperty.Value -eq 99
        } | Should -Not -BeNullOrEmpty
        $compaction = $parsed | Where-Object {
            $rotationProperty = $_.PSObject.Properties['rotation']
            $null -ne $rotationProperty -and $rotationProperty.Value.kind -eq 'legacy-compaction'
        } | Select-Object -First 1
        $compaction | Should -Not -BeNullOrEmpty
        $compaction.rotation.latestFailure.level | Should -Be 'error'
    }

    It 'serializes concurrent writers without corrupting retained records' {
        $script:RunLogPath = $null
        $script:AggregateLogMaxBytes = 4096
        $script:AggregateLogArchiveRetentionCount = 2
        $launchScriptPath = (Resolve-Path -LiteralPath (Join-Path $PSScriptRoot '..\scripts\launch.ps1')).Path
        $previousDotSourceOnly = [System.Environment]::GetEnvironmentVariable('AUTORESEARCH_DOT_SOURCE_ONLY', 'Process')
        $workerScript = @'
param(
    [Parameter(Mandatory)][string]$LaunchScriptPath,
    [Parameter(Mandatory)][string]$LogDirectory,
    [Parameter(Mandatory)][string]$WriterId,
    [Parameter(Mandatory)][int]$RecordCount
)
$env:AUTORESEARCH_DOT_SOURCE_ONLY = '1'
. $LaunchScriptPath -LogDir $LogDirectory -NoGui
function Ensure-LauncherDirectoryAcl {
    param([string]$Path, [string]$Purpose)
    return [pscustomobject]@{
        Path = $Path; IsHardened = $true; Status = 'Verified'
        FailureOperation = $null; Reason = $null
    }
}
$script:RunLogPath = $null
$script:AggregateLogMaxBytes = 4096
$script:AggregateLogArchiveRetentionCount = 2
$script:AggregateLogMutexWaitMilliseconds = 10000
$script:DebugEnabled = $false
for ($sequence = 1; $sequence -le $RecordCount; $sequence++) {
    Write-Json -Level debug -Message "synthetic concurrent record $WriterId $sequence" -Extra @{
        writer = $WriterId
        sequence = $sequence
    }
    Start-Sleep -Milliseconds 2
}
'@
        $pool = [System.Management.Automation.Runspaces.RunspaceFactory]::CreateRunspacePool(2, 2)
        $jobs = New-Object System.Collections.Generic.List[object]
        try {
            $pool.Open()
            foreach ($writerId in @('writer-a', 'writer-b')) {
                $powershell = [System.Management.Automation.PowerShell]::Create()
                $powershell.RunspacePool = $pool
                [void]$powershell.AddScript($workerScript)
                [void]$powershell.AddArgument($launchScriptPath)
                [void]$powershell.AddArgument($script:LogDir)
                [void]$powershell.AddArgument($writerId)
                [void]$powershell.AddArgument(14)
                $jobs.Add([pscustomobject]@{ PowerShell = $powershell; Handle = $powershell.BeginInvoke() }) | Out-Null
            }
            foreach ($job in $jobs) {
                $null = $job.PowerShell.EndInvoke($job.Handle)
                $job.PowerShell.Streams.Error.Count | Should -Be 0
            }
        } finally {
            foreach ($job in $jobs) { $job.PowerShell.Dispose() }
            $pool.Close()
            $pool.Dispose()
            [System.Environment]::SetEnvironmentVariable('AUTORESEARCH_DOT_SOURCE_ONLY', $previousDotSourceOnly, 'Process')
        }

        $archives = @(Get-AggregateLogArchivePaths -AggregateLogPath $script:AggregateLog | Sort-Object -Property Name)
        $segments = @($archives) + @((Get-Item -LiteralPath $script:AggregateLog))
        $totalBytes = [long]0
        $parsed = @(
            foreach ($segment in $segments) {
                $totalBytes += [long]$segment.Length
                foreach ($line in (Get-Content -LiteralPath $segment.FullName)) {
                    if (-not [string]::IsNullOrWhiteSpace($line)) { $line | ConvertFrom-Json -ErrorAction Stop }
                }
            }
        )

        $archives.Count | Should -BeLessOrEqual $script:AggregateLogArchiveRetentionCount
        $totalBytes | Should -BeLessOrEqual ($script:AggregateLogMaxBytes * ($script:AggregateLogArchiveRetentionCount + 1))
        $events = @($parsed | Where-Object { $null -ne $_.PSObject.Properties['writer'] })
        $events | Should -HaveCount 28
        foreach ($writerId in @('writer-a', 'writer-b')) {
            $writerEvents = @($events | Where-Object { $_.writer -eq $writerId })
            $writerEvents | Should -HaveCount 14
            for ($index = 0; $index -lt 14; $index++) {
                $writerEvents[$index].sequence | Should -Be ($index + 1)
            }
        }
    }
}
