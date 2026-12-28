#Requires -Version 5.1
# Local Quick Start. Clone the repository, review this script, then run it
# from the checkout. The launcher will keep using its canonical install path
# for subsequent runs and forwards any CLI arguments verbatim.
#   PowerShell:
#     git clone https://github.com/mytech-today-now/autoresearch-win-rtx-scheduled.git
#     Set-Location autoresearch-win-rtx-scheduled
#     powershell -NoProfile -ExecutionPolicy Bypass -File .\scripts\launch.ps1
<#
.SYNOPSIS
    Runs `uv run train.py` via the `ai-powered` CLI against a selected AI
    provider, optionally executed by a Windows Scheduled Task. Self-installs
    to %HOMEDRIVE%\myTech.Today\autoresearch-win-rtx-scheduled\ when invoked
    from anywhere else. Presents a WPF GUI
    by default; pass -NoGui for unattended/headless invocations. The GUI and
    CLI now expose an explicit scheduler policy so the task can be registered
    as interactive, idle-only, or unattended.

.DESCRIPTION
    Performs preflight checks (PATH, dependencies, Ollama daemon, model),
    streams stdout/stderr as JSON lines to a per-invocation log, and manages
    a Scheduled Task named Autoresearch-Train. Pure non-interactive workflow.
    Compatible with Windows PowerShell 5.1 and PowerShell 7+. Examples use
    pwsh when available; replace it with powershell.exe when running under
    Windows PowerShell 5.1.

    Persisted launcher defaults are human-readable, non-secret convenience
    settings stored per user under %LOCALAPPDATA%\myTech.Today\autoresearch-
    win-rtx-scheduled\launch.json. The file contains provider, model, Ollama
    host, Azure endpoint/deployment, log directory, schedule, and scheduler
    policy values only. It is not encrypted; the API key is never written.
    A legacy launch.json beside the canonical script is read for compatibility
    but is never written by the current launcher.

    USAGE OVERVIEW
    --------------
    The script has five mutually independent ACTION switches. If none are
    supplied, the script only runs preflight and prints usage hints; it will
    NOT train and will NOT create a scheduled task.

      Switch          Effect
      --------------  ----------------------------------------------------------
      (none)          Preflight only. Prints next-step hints and exits 0.
      -RunNow         Runs `uv run train.py` once, in the foreground.
                      Does NOT register a scheduled task.
      -RunLoop        Runs the autoresearch experiment loop described in
                      program.md. Requires a clean source checkout and runs
                      each edit, commit, and training run in an isolated
                      experiment worktree, staging only train.py, until
                      -MaxLoopMinutes elapses or the consecutive failure
                      threshold is reached.
      -RegisterTask   Creates/replaces the `Autoresearch-Train` scheduled
                      task. Does NOT run training in this invocation. The
                      task's action drives -TaskSupervisor, which launches
                      the hidden -RunLoop child, not a single -RunNow.
      -Unregister     Removes the scheduled task if present and exits.
      -Update         Upgrades uv, Ollama, ai-powered, and re-pulls the model.

    Combine -RegisterTask with -RunNow or -RunLoop to both schedule the
    task AND run training (or the loop) immediately in the same invocation.

.PARAMETER Model
    Ollama model tag used by `ai-powered` for code/research mediation. Must
    either already exist locally or be pullable from the Ollama registry; the
    preflight step will `ollama pull` it if missing. Exported to the child
    process as AI_POWERED_MODEL and AI_MODEL.
    Default: 'qwen2.5-coder:latest'.

    Example:
        pwsh -File .\scripts\launch.ps1 -RunNow -Model 'qwen2.5-coder:7b'

.PARAMETER OllamaHost
    Base URL of the Ollama HTTP daemon. Used for health probes
    (`/api/tags`), exported as OLLAMA_HOST to child processes, and consulted
    when starting `ollama serve` if the daemon is not already listening.
    Default: 'http://127.0.0.1:11434'.

    Example (point at a remote Ollama box on the LAN):
        pwsh -File .\scripts\launch.ps1 -RunNow `
             -OllamaHost 'http://192.168.1.10:11434'

.PARAMETER RepoRoot
    Absolute path to the autoresearch repo root (the directory containing
    `train.py` and `pyproject.toml`). If omitted, it defaults to the parent
    of the `scripts\` directory containing this script. The path is
    normalized and any trailing slash is stripped. The repo's `.venv` will
    be created via `uv sync` during preflight if missing.

    Example:
        pwsh -File .\scripts\launch.ps1 -RunNow `
             -RepoRoot 'G:\_kyle\temp_documents\GitHub\autoresearch-win-rtx'

.PARAMETER LogDir
    Directory where logs are written. Created if missing. Two log surfaces
    are produced:
      * <LogDir>\autoresearch.jsonl                  (10 MiB active aggregate segment)
      * <LogDir>\autoresearch-archive-*.jsonl       (up to three rotated segments)
      * <LogDir>\autoresearch-run-<UTC-stamp>.jsonl  (one per invocation)
    Per-run files are retained with a hybrid policy: keep anything newer
    than `-LogRetentionDays`, keep up to `-LogRetentionCount` older files,
    and always preserve the most recent success and most recent failure when
    they exist. Before deleting any eligible files, the aggregate log receives
    a pruning plan; a completion summary is appended after the delete
    attempts. Aggregate rotation adds a continuation marker and a retention
    outcome record while keeping the active segment and newest archives.
    Default: "$env:HOMEDRIVE\myTech.Today\logs" (typically C:\myTech.Today\logs).

    Example:
        pwsh -File .\scripts\launch.ps1 -RunNow -LogDir 'D:\logs\autoresearch'

.PARAMETER LogRetentionCount
    Number of older per-run logs to keep after the age window has been
    honored. This still preserves the most recent success and most recent
    failure when present.
    Default: 25.

.PARAMETER LogRetentionDays
    Age window, in days, during which per-run logs are always retained.
    Default: 14.

.PARAMETER ScheduleTime
    Polymorphic schedule slot whose meaning depends on -ScheduleFrequency:
      * Hourly  - minute-of-hour offset: ':00', ':10', ':20', ':30', ':40',
                  ':50'. Default ':00'.
      * Daily   - local 24-hour time-of-day '00:00'..'23:45' in 15-minute
                  steps (96 values). Default '18:00'.
      * Weekly  - weekday name 'Sunday'..'Saturday'. Default 'Sunday'.
    Only consulted when -RegisterTask is supplied. Validated at runtime by
    Test-ScheduleTime; invalid values raise an error listing the allowed
    set for the active frequency.

    Example (every hour at HH:30 local):
        pwsh -File .\scripts\launch.ps1 -RegisterTask `
             -ScheduleFrequency Hourly -ScheduleTime ':30'

.PARAMETER ScheduleFrequency
    Trigger cadence for the scheduled task. Only consulted when
    -RegisterTask is supplied. Allowed values:
      * Hourly  - Fires at HH:<minute> every hour (minute from -ScheduleTime).
      * Daily   - Fires once a day at -ScheduleTime ('HH:mm').
      * Weekly  - Fires on -ScheduleTime (weekday name) at 03:00 local.
    Default: 'Daily'.

    Example (every hour at the top of the hour):
        pwsh -File .\scripts\launch.ps1 -RegisterTask `
             -ScheduleFrequency Hourly -ScheduleTime ':00'

.PARAMETER SchedulerPolicy
    Task policy for scheduled launches. The selected policy is shown in the
    GUI and recorded in the task description and logs before registration.
    Allowed values:
      * Interactive - Current user, interactive logon, no idle wait.
      * IdleOnly    - Current user, interactive logon, launcher waits up to
                      1 hour for 5 minutes of idle time before starting. It
                      rechecks before each iteration and during training;
                      activity or unavailable idle state stops the loop.
      * Unattended  - Current user, S4U logon, no active desktop session
                      required.
    Default: 'IdleOnly'.

    AI-generated training code requires an interactive review before execution.
    IdleOnly and Unattended loops that use AI edits fail closed; use -NoAiEdit
    for an unattended run of the checked-in training code.

    Example (register an unattended overnight task):
        pwsh -File .\scripts\launch.ps1 -NoGui -RegisterTask `
             -SchedulerPolicy Unattended

.PARAMETER RegisterTask
    Switch. When set, creates (or replaces) a Windows scheduled task named
    `Autoresearch-Train` that uses a first-class `-TaskSupervisor`
    invocation on the configured trigger. The selected scheduler policy
    controls whether the task is interactive, idle-only, or unattended. The
    registered task action launches the hidden `-RunLoop` child, records its
    PID, redacted command line, attempt count, terminal reason, and exit code,
    then mirrors the child exit status back to Task Scheduler. An existing
    task with the same name is unregistered first.

    Example (schedule daily at 03:00 - the defaults):
        pwsh -File .\scripts\launch.ps1 -RegisterTask

.PARAMETER RunNow
    Switch. When set, runs `uv run train.py` once in the foreground after
    preflight. Stdout and stderr are streamed line-by-line into the JSONL
    log files. The script's exit code matches `uv run train.py`'s exit code.
    This switch does NOT register a scheduled task.

    Example (run a single training experiment now):
        pwsh -File .\scripts\launch.ps1 -RunNow

.PARAMETER Unregister
    Switch. When set, removes the `Autoresearch-Train` scheduled task if it
    exists and exits immediately. Preflight is skipped. Safe to run when no
    task is present (logs an info line and exits 0).

    Example:
        pwsh -File .\scripts\launch.ps1 -Unregister

.PARAMETER Update
    Switch. When set, upgrades the toolchain in place:
      * `uv self update <compatible patch on the current minor line>`
      * `winget upgrade --id Ollama.Ollama --version <compatible patch>` (silent)
      * `npm install -g ai-powered@<pinned package-lock version>`
    The launcher records exact before/after versions, runs a smoke check after
    each step, and rolls back a failed step before continuing. Then it restarts
    the Ollama daemon if needed and re-pulls -Model. Can be combined with
    -RegisterTask and/or -RunNow.

    Example (update everything, then run training once):
        pwsh -File .\scripts\launch.ps1 -Update -RunNow

.PARAMETER Debug
    Switch. When set, writes verbose 'debug'-level JSON records into the
    aggregate and per-run log files capturing:
      * Each preflight step (tool resolution, install attempts and outcomes,
        Ollama probe results, model catalog inspection, repo layout checks).
      * Every GUI state transition (XAML load, control resolution, frequency
        selection, time list rebuilds, default application, snapshot collection).
      * Any exception raised inside a WPF event handler (which WPF would
        otherwise silently swallow), including stack trace.
    Debug records are also echoed to the console in DarkCyan. Has no other
    effect on script behaviour.

    Example:
        pwsh -File .\scripts\launch.ps1 -Debug

.PARAMETER NoBootstrap
    Switch. When set, skips the canonical self-install/bootstrap handoff and
    keeps running from the current checkout without cloning or relaunching.
    The `AUTORESEARCH_DOT_SOURCE_ONLY=1` environment variable enables
    import-only mode for test harnesses and returns immediately after loading
    helper functions.

.PARAMETER BootstrapRevision
    Full commit SHA expected from origin/main when the launcher bootstraps its
    canonical checkout. The exact target must match before checkout, update,
    or relaunch. Set AUTORESEARCH_BOOTSTRAP_REVISION as a policy default.
    Review the target commit before supplying its 40- or 64-character SHA.

.PARAMETER TaskSupervisor
    Internal switch used by the scheduled task action. Launches the hidden
    `-RunLoop` child process, records the child PID, a redacted command line,
    attempt count, terminal class/reason, and exit code in the task launch
    state file, then exits with the child's status so Task Scheduler sees the
    real result.

.PARAMETER MaxConsecutiveIterationFailures
    Maximum number of consecutive failed loop iterations before the loop
    stops with exit code 4. A successful `keep` or valid `discard` resets the
    consecutive-failure count. Failed retries wait 5 seconds, doubling up to
    a 60 second cap. Valid range: 1..1000. Default: 5.

    Example:
        pwsh -File .\scripts\launch.ps1 -NoGui -RunLoop `
            -MaxConsecutiveIterationFailures 3

.EXAMPLE
    pwsh -File .\scripts\launch.ps1
    # Preflight only. Verifies uv, ollama, ai-powered, the model, and the
    # repo layout, then prints next-step hints. Does not train, does not
    # schedule anything.

.EXAMPLE
    pwsh -File .\scripts\launch.ps1 -RunNow
    # Run a single `uv run train.py` experiment right now using the
    # defaults (qwen2.5-coder:latest against http://127.0.0.1:11434).

.EXAMPLE
    pwsh -File .\scripts\launch.ps1 -RegisterTask
    # Register the Autoresearch-Train scheduled task to fire daily at
    # 03:00 local time with the default idle-only launcher policy.

.EXAMPLE
    pwsh -File .\scripts\launch.ps1 -RegisterTask -RunNow
    # Schedule the daily task AND run one training experiment immediately.

.EXAMPLE
    pwsh -File .\scripts\launch.ps1 -RegisterTask `
         -ScheduleFrequency Hourly -ScheduleTime ':30'
    # Run every hour at HH:30 local.

.EXAMPLE
    pwsh -File .\scripts\launch.ps1 -RegisterTask `
         -ScheduleFrequency Weekly -ScheduleTime 'Wednesday' `
         -SchedulerPolicy Unattended
    # Run weekly on Wednesdays at 03:00 local without requiring an active
    # desktop session.

.EXAMPLE
    pwsh -File .\scripts\launch.ps1 -RunNow `
         -Model 'qwen2.5-coder:7b' `
         -OllamaHost 'http://192.168.1.10:11434' `
         -LogDir 'D:\logs\autoresearch'
    # Run once against a remote Ollama instance with a smaller model and
    # a custom log directory.

.EXAMPLE
    pwsh -File .\scripts\launch.ps1 -Update
    # Upgrade uv, Ollama, and ai-powered, and re-pull the default model.
    # Does not train and does not modify the scheduled task.

.EXAMPLE
    pwsh -File .\scripts\launch.ps1 -Unregister
    # Remove the Autoresearch-Train scheduled task and exit.

.NOTES
    Exit codes:
      0  Success (preflight OK, or workload exited 0, or task registered).
      Non-zero  Either preflight failed or `uv run train.py` exited non-zero;
                in -RunNow mode the script propagates the workload's exit code;
                in -TaskSupervisor mode the script propagates the hidden
                child exit code. A loop returns 4 when its consecutive
                iteration-failure threshold is reached or a finite loop ends
                without a completed experiment. Git verification failures
                return 1; uncontained process failures return 3.

    Logs:
      Aggregate JSONL: <LogDir>\autoresearch.jsonl
      Aggregate rotation: 10 MiB active segment, three rotated segments,
                          same-directory atomic moves and retention summaries
      Per-run JSONL:   <LogDir>\autoresearch-run-<UTC-stamp>.jsonl
      Per-run files are pruned with a hybrid age/count policy that always
      keeps the newest success and newest failure when present.

    Scheduled task:
      Name:        Autoresearch-Train
      Action:      pwsh.exe when available, otherwise powershell.exe
                   -NoProfile -ExecutionPolicy Bypass -File launch.ps1
                   -NoGui -TaskSupervisor ...
                   The supervisor launches the hidden `-RunLoop` child and
                   writes `%HOMEDRIVE%\myTech.Today\logs\autoresearch-task-launch.json`
                   using the same selected PowerShell executable.
                   with the child PID, redacted command line, attempt count,
                   terminal class/reason, and exit code
                   before exiting with the child's status so Task Scheduler
                   sees the real result.
      Workload:    The hidden child drives the autoresearch loop from
                   program.md: it requires a clean source checkout, edits and
                   trains in temporary experiment worktrees, stages only
                   train.py, parses val_bpb/peak_vram_mb, and appends a row to
                   results.tsv. Improved commits stay on the experiment
                   branch; a discard rewinds only that branch. The source
                   checkout is not committed or reset. The loop continues until
                   -MaxLoopMinutes elapses (default 0 = forever) or the
                   process is killed. It also stops with exit code 4 after
                   -MaxConsecutiveIterationFailures consecutive failed
                   iterations (default 5). Failed retries use 5, 10, 20, 40,
                   then 60 second delays, capped at 60 seconds.
      Policy:      Interactive, IdleOnly, or Unattended
                   - Interactive = current user, logged-on session only.
                   - IdleOnly = current user, launcher waits up to 1 hour for
                     5 minutes of idle time before starting, then rechecks
                     before each iteration and during training. Activity or
                     unavailable idle state stops the loop.
                   - Unattended = current user, S4U logon, no active desktop
                     session required.
      Principal:   current user, highest run level, with the selected
                   logon mode reflected in the task XML.
      Settings:    StartWhenAvailable, AllowStartIfOnBatteries,
                   DontStopIfGoingOnBatteries, MultipleInstances=IgnoreNew.
                   RestartOnFailure is omitted; transient iteration failures
                   retry only inside the bounded RunLoop policy.
      Idle policy: IdleOnly logs why the initial wait window expires. If
                   activity resumes or idle detection becomes unavailable
                   during a run, the launcher stops that iteration and starts
                   no further iterations.

    Requirements:
      Windows PowerShell 5.1 or PowerShell 7+, internet access for the
      first preflight (to install missing tools and pull the model).
#>
param(
    [ValidateSet('ollama', 'openai', 'anthropic', 'azure')]
    [string]$Provider = 'ollama',
    [string]$Model = 'qwen2.5-coder:latest',
    [string]$OllamaHost = 'http://127.0.0.1:11434',
    [string]$ApiKey,
    [string]$AzureEndpoint,
    [string]$AzureDeployment,
    [string]$RepoRoot,
    [string]$LogDir = "$env:HOMEDRIVE\myTech.Today\logs",
    [Alias('LogRetention')]
    [ValidateRange(0, 2147483647)]
    [int]$LogRetentionCount = 25,
    [ValidateRange(0, 36500)]
    [int]$LogRetentionDays = 14,
    [string]$ScheduleTime,
    [ValidateSet('Hourly', 'Daily', 'Weekly')]
    [string]$ScheduleFrequency = 'Daily',
    [ValidateSet('Interactive', 'IdleOnly', 'Unattended')]
    [string]$SchedulerPolicy = 'IdleOnly',
    [switch]$RegisterTask,
    [switch]$RunNow,
    [switch]$RunLoop,
    [ValidateRange(0, 2147483647)]
    [int]$MaxLoopMinutes = 0,
    [ValidateRange(1, 1000)]
    [int]$MaxConsecutiveIterationFailures = 5,
    [int]$PerRunTimeoutMinutes = 10,
    [switch]$NoAiEdit,
    [switch]$Unregister,
    [switch]$Update,
    [switch]$NoBootstrap,
    [string]$BootstrapRevision = $env:AUTORESEARCH_BOOTSTRAP_REVISION,
    [switch]$TaskSupervisor,
    [switch]$NoGui,
    [switch]$Debug
)

Set-StrictMode -Version Latest
$ErrorActionPreference = 'Stop'
$ProgressPreference = 'SilentlyContinue'
$ConfirmPreference = 'None'

$Script:TaskName = 'Autoresearch-Train'
$Script:TaskPath = '\myTech.Today\'
$Script:ScheduledTaskAuthor = 'myTech.Today (sales@mytech.today)'
$Script:InstallRoot = Join-Path $env:HOMEDRIVE 'myTech.Today'
$Script:CanonicalRepo = Join-Path $Script:InstallRoot 'autoresearch-win-rtx-scheduled'
$Script:CanonicalScript = Join-Path $Script:CanonicalRepo 'scripts\launch.ps1'
$Script:ApiKeyPipeEnvironmentVariable = 'AUTORESEARCH_API_KEY_PIPE'
$Script:ScheduledCredentialTargetPrefix = 'myTech.Today/autoresearch-win-rtx-scheduled'
$Script:LegacyDefaultsPath = Join-Path (Split-Path -Parent $Script:CanonicalScript) 'launch.json'
$Script:DefaultsPath = if (-not [string]::IsNullOrWhiteSpace($env:LOCALAPPDATA)) {
    Join-Path $env:LOCALAPPDATA 'myTech.Today\autoresearch-win-rtx-scheduled\launch.json'
} else {
    $Script:LegacyDefaultsPath
}
$Script:RepoUrl = 'https://github.com/mytech-today-now/autoresearch-win-rtx-scheduled.git'
# scripts/bump-and-push.ps1 defines main as the release branch and pushes to origin/main.
$Script:BootstrapBranch = 'main'
$Script:AggregateLog = Join-Path $LogDir 'autoresearch.jsonl'
$Script:AggregateLogMaxBytes = 10MB
$Script:AggregateLogArchiveRetentionCount = 3
$Script:AggregateLogMutexWaitMilliseconds = 30000
$Script:RunLogPath = $null
$Script:AutoresearchLoopLock = $null
$Script:AutoresearchIsolationSession = $null
$Script:AutoresearchIsolationPoisoned = $false
$Script:TaskLaunchStatePath = Join-Path $LogDir 'autoresearch-task-launch.json'
$Script:LauncherAclStatus = @{}
$Script:LauncherAclFailure = $null
$Script:LogRetentionCount = $LogRetentionCount
$Script:LogRetentionDays = $LogRetentionDays
$Script:DebugEnabled = [bool]$Debug

function ConvertTo-ForwardArgs {
    param([System.Collections.IDictionary]$Bound)
    $out = @()
    foreach ($k in $Bound.Keys) {
        if ([string]$k -ieq 'ApiKey') { continue }
        $v = $Bound[$k]
        if ($v -is [System.Management.Automation.SwitchParameter]) {
            if ($v.IsPresent) { $out += "-$k" }
        } elseif ($null -ne $v -and "$v" -ne '') {
            $out += "-$k"; $out += "$v"
        }
    }
    return ,$out
}

function New-ProtectedApiKeyPipe {
    $identity = [System.Security.Principal.WindowsIdentity]::GetCurrent()
    if ($null -eq $identity.User) {
        throw 'The current Windows user could not be identified.'
    }

    $pipeSecurity = [System.IO.Pipes.PipeSecurity]::new()
    $pipeSecurity.SetAccessRuleProtection($true, $false)
    $pipeRule = [System.IO.Pipes.PipeAccessRule]::new(
        $identity.User,
        [System.IO.Pipes.PipeAccessRights]::ReadWrite,
        [System.Security.AccessControl.AccessControlType]::Allow
    )
    [void]$pipeSecurity.AddAccessRule($pipeRule)

    $pipeName = 'autoresearch-api-' + [guid]::NewGuid().ToString('N')
    $pipeOptions = [System.IO.Pipes.PipeOptions]::Asynchronous
    $pipeRights = [System.IO.Pipes.PipeAccessRights]0
    $pipeAclType = 'System.IO.Pipes.NamedPipeServerStreamAcl' -as [type]
    if ($null -ne $pipeAclType) {
        $pipeFactory = $pipeAclType.GetMethods() | Where-Object {
            $_.Name -eq 'Create' -and $_.GetParameters().Count -eq 10
        } | Select-Object -First 1
        if ($null -eq $pipeFactory) {
            throw 'The protected named-pipe factory is unavailable.'
        }
        $pipeStream = $pipeFactory.Invoke($null, [object[]]@(
            $pipeName,
            [System.IO.Pipes.PipeDirection]::InOut,
            1,
            [System.IO.Pipes.PipeTransmissionMode]::Byte,
            $pipeOptions,
            0,
            0,
            $pipeSecurity,
            [System.IO.HandleInheritability]::None,
            $pipeRights
        ))
    } else {
        $pipeConstructor = [System.IO.Pipes.NamedPipeServerStream].GetConstructors() | Where-Object {
            $_.GetParameters().Count -eq 8 -and $_.GetParameters()[7].ParameterType -eq [System.IO.Pipes.PipeSecurity]
        } | Select-Object -First 1
        if ($null -eq $pipeConstructor) {
            throw 'The protected named-pipe constructor is unavailable.'
        }
        $pipeStream = $pipeConstructor.Invoke([object[]]@(
            $pipeName,
            [System.IO.Pipes.PipeDirection]::InOut,
            1,
            [System.IO.Pipes.PipeTransmissionMode]::Byte,
            $pipeOptions,
            0,
            0,
            $pipeSecurity
        ))
    }

    return [pscustomobject]@{
        Name = $pipeName
        Stream = $pipeStream
        Security = $pipeSecurity
    }
}

function Receive-ProtectedApiKey {
    param(
        [Parameter(Mandatory)]
        [ValidatePattern('^autoresearch-api-[0-9a-f]{32}$')]
        [string]$PipeName,
        [ValidateRange(1, 300000)]
        [int]$ConnectTimeoutMilliseconds = 30000
    )

    $client = $null
    $reader = $null
    $writer = $null
    $credentialBytes = $null
    $credential = $null
    $utf8 = New-Object System.Text.UTF8Encoding($false)
    try {
        $client = New-Object System.IO.Pipes.NamedPipeClientStream(
            '.',
            $PipeName,
            [System.IO.Pipes.PipeDirection]::InOut,
            [System.IO.Pipes.PipeOptions]::None
        )
        $client.Connect($ConnectTimeoutMilliseconds)
        $reader = New-Object System.IO.BinaryReader($client, $utf8, $true)
        $credentialLength = $reader.ReadInt32()
        if ($credentialLength -lt 1 -or $credentialLength -gt 65536) {
            throw 'The protected credential payload length is invalid.'
        }

        $credentialBytes = $reader.ReadBytes($credentialLength)
        if ($credentialBytes.Length -ne $credentialLength) {
            throw 'The protected credential payload was incomplete.'
        }
        $credential = $utf8.GetString($credentialBytes)

        $writer = New-Object System.IO.BinaryWriter($client, $utf8, $true)
        $writer.Write([byte]0xA1)
        $writer.Flush()
        if ($client.ReadByte() -ne 0xA2) {
            throw 'The protected credential handoff was not approved by the launcher.'
        }

        return $credential
    } catch {
        throw [System.InvalidOperationException]::new('The protected API-key handoff could not be read or approved.')
    } finally {
        $credential = $null
        if ($null -ne $credentialBytes) {
            [Array]::Clear($credentialBytes, 0, $credentialBytes.Length)
        }
        if ($null -ne $writer) { $writer.Dispose() }
        if ($null -ne $reader) { $reader.Dispose() }
        if ($null -ne $client) { $client.Dispose() }
    }
}

function Format-WindowsProcessArguments {
    param([Parameter(Mandatory)][string[]]$Arguments)

    $formattedArguments = foreach ($argument in $Arguments) {
        if ($null -eq $argument) { $argument = '' }
        $builder = New-Object System.Text.StringBuilder
        [void]$builder.Append([char]34)
        $backslashCount = 0
        foreach ($character in $argument.ToCharArray()) {
            if ($character -eq [char]92) {
                $backslashCount++
                continue
            }
            if ($character -eq [char]34) {
                if ($backslashCount -gt 0) {
                    [void]$builder.Append([char]92, ($backslashCount * 2) + 1)
                } else {
                    [void]$builder.Append([char]92)
                }
                [void]$builder.Append([char]34)
                $backslashCount = 0
                continue
            }
            if ($backslashCount -gt 0) {
                [void]$builder.Append([char]92, $backslashCount)
                $backslashCount = 0
            }
            [void]$builder.Append($character)
        }
        if ($backslashCount -gt 0) {
            [void]$builder.Append([char]92, $backslashCount * 2)
        }
        [void]$builder.Append([char]34)
        $builder.ToString()
    }
    return ($formattedArguments -join ' ')
}

function Start-ProtectedApiKeyProcess {
    param(
        [Parameter(Mandatory)][string]$FilePath,
        [Parameter(Mandatory)][string[]]$ArgumentList,
        [Parameter(Mandatory)][string]$PipeName,
        [Parameter(Mandatory)][string]$PipeEnvironmentVariable,
        [string]$WorkingDirectory,
        [switch]$Hidden
    )

    $processStartInfo = [System.Diagnostics.ProcessStartInfo]::new()
    $processStartInfo.FileName = $FilePath
    $processStartInfo.Arguments = Format-WindowsProcessArguments -Arguments $ArgumentList
    $processStartInfo.UseShellExecute = $false
    $processStartInfo.EnvironmentVariables[$PipeEnvironmentVariable] = $PipeName
    if (-not [string]::IsNullOrWhiteSpace($WorkingDirectory)) {
        $processStartInfo.WorkingDirectory = $WorkingDirectory
    }
    if ($Hidden) {
        $processStartInfo.CreateNoWindow = $true
        $processStartInfo.WindowStyle = [System.Diagnostics.ProcessWindowStyle]::Hidden
    }
    return [System.Diagnostics.Process]::Start($processStartInfo)
}

function Start-ProtectedApiKeyChild {
    param(
        [Parameter(Mandatory)][string]$FilePath,
        [Parameter(Mandatory)][string[]]$ArgumentList,
        [Parameter(Mandatory)][ref]$ApiKeyReference,
        [Parameter(Mandatory)][string]$PipeEnvironmentVariable,
        [string]$WorkingDirectory,
        [switch]$Hidden,
        [scriptblock]$OnProcessStarted
    )

    if ([string]::IsNullOrWhiteSpace([string]$ApiKeyReference.Value)) {
        throw [System.InvalidOperationException]::new('A non-empty API key is required for the protected handoff.')
    }

    $handoff = $null
    $process = $null
    $writer = $null
    $credentialBytes = $null
    $credential = [string]$ApiKeyReference.Value
    $utf8 = New-Object System.Text.UTF8Encoding($false)
    try {
        $handoff = New-ProtectedApiKeyPipe
        if ($null -eq $handoff -or [string]::IsNullOrWhiteSpace($handoff.Name) -or $null -eq $handoff.Stream) {
            throw 'The protected named-pipe server was not created.'
        }

        $startParameters = @{
            FilePath = $FilePath
            ArgumentList = $ArgumentList
            PipeName = $handoff.Name
            PipeEnvironmentVariable = $PipeEnvironmentVariable
        }
        if (-not [string]::IsNullOrWhiteSpace($WorkingDirectory)) {
            $startParameters.WorkingDirectory = $WorkingDirectory
        }
        if ($Hidden) {
            $startParameters.Hidden = $true
        }
        $process = Start-ProtectedApiKeyProcess @startParameters
        if ($null -eq $process) {
            throw 'The canonical child process was not created.'
        }
        if ($null -ne $OnProcessStarted) {
            & $OnProcessStarted ([int]$process.Id)
        }

        $connectionTask = $handoff.Stream.WaitForConnectionAsync()
        if (-not $connectionTask.Wait(30000)) {
            throw 'The canonical child did not connect to the protected handoff in time.'
        }

        $credentialBytes = $utf8.GetBytes($credential)
        if ($credentialBytes.Length -lt 1 -or $credentialBytes.Length -gt 65536) {
            throw 'The API-key payload exceeds the protected handoff limit.'
        }
        $writer = New-Object System.IO.BinaryWriter($handoff.Stream, $utf8, $true)
        $writer.Write([int]$credentialBytes.Length)
        $writer.Write($credentialBytes)
        $writer.Flush()

        $acknowledgement = New-Object byte[] 1
        $acknowledgementTask = $handoff.Stream.ReadAsync($acknowledgement, 0, 1)
        if (-not $acknowledgementTask.Wait(30000) -or $acknowledgementTask.Result -ne 1 -or $acknowledgement[0] -ne 0xA1) {
            throw 'The canonical child did not confirm protected credential retrieval.'
        }
        [Array]::Clear($acknowledgement, 0, $acknowledgement.Length)
        $handoff.Stream.WriteByte(0xA2)
        $handoff.Stream.Flush()
        $writer.Dispose()
        $writer = $null
        $handoff.Stream.Dispose()
        $handoff.Stream = $null
        $ApiKeyReference.Value = $null
        $script:ApiKey = $null
        $credential = $null

        $process.WaitForExit()
        $process.Refresh()
        if ($null -eq $process.ExitCode) {
            throw 'The canonical child exit code could not be read.'
        }
        return [pscustomobject]@{
            ProcessId = $process.Id
            ExitCode = [int]$process.ExitCode
        }
    } catch {
        if ($null -ne $process) {
            try {
                if (-not $process.HasExited) {
                    $process.Kill()
                    $process.WaitForExit()
                }
            } catch { }
        }
        throw [System.InvalidOperationException]::new(
            'Protected API-key handoff failed before provider startup. Check local named-pipe access and retry.'
        )
    } finally {
        if ($null -ne $writer) { $writer.Dispose() }
        if ($null -ne $handoff -and $null -ne $handoff.Stream) { $handoff.Stream.Dispose() }
        if ($null -ne $credentialBytes) {
            [Array]::Clear($credentialBytes, 0, $credentialBytes.Length)
        }
        $credential = $null
        $ApiKeyReference.Value = $null
        $script:ApiKey = $null
    }
}

function ConvertTo-SingleQuotedLiteral {
    param([Parameter(Mandatory)][string]$Value)
    return "'" + ($Value -replace "'", "''") + "'"
}

function Format-CommandLineArgumentList {
    param([Parameter(Mandatory)][string[]]$Arguments)
    $parts = foreach ($arg in $Arguments) {
        if ($arg -match '^-{1,2}[A-Za-z]') {
            $arg
        } else {
            ConvertTo-SingleQuotedLiteral $arg
        }
    }
    return ($parts -join ' ')
}

function Format-CommandLine {
    param(
        [Parameter(Mandatory)][string]$FilePath,
        [Parameter(Mandatory)][string[]]$Arguments
    )
    $quotedFilePath = ConvertTo-SingleQuotedLiteral $FilePath
    $argText = Format-CommandLineArgumentList -Arguments $Arguments
    if ([string]::IsNullOrWhiteSpace($argText)) { return $quotedFilePath }
    return "$quotedFilePath $argText"
}

function Test-TruthyEnvValue {
    param([string]$Value)
    return (-not [string]::IsNullOrWhiteSpace($Value) -and $Value -match '^(?i:1|true|yes|on)$')
}

function Test-RunningFromCanonical {
    $self = $PSCommandPath
    if ([string]::IsNullOrEmpty($self)) { return $false }
    if (-not (Test-Path -LiteralPath $Script:CanonicalScript)) { return $false }
    $a = (Resolve-Path -LiteralPath $self).Path
    $b = (Resolve-Path -LiteralPath $Script:CanonicalScript).Path
    return ($a -ieq $b)
}

function Write-BootstrapMessage {
    param([Parameter(Mandatory)][string]$Message)
    Write-Output "[info] $Message"
}

function Get-BootstrapGitResult {
    param(
        [Parameter(Mandatory)][string]$RepositoryPath,
        [Parameter(Mandatory)][string[]]$GitArguments
    )

    $ErrorActionPreference = 'Continue'
    $commandOutput = & git -C $RepositoryPath @GitArguments 2>$null | Out-String
    $commandExitCode = $LASTEXITCODE
    return [pscustomobject]@{
        ExitCode = [int]$commandExitCode
        Output   = $commandOutput.Trim()
    }
}

function Invoke-BootstrapGit {
    param(
        [Parameter(Mandatory)][string]$RepositoryPath,
        [Parameter(Mandatory)][string[]]$GitArguments
    )

    $ErrorActionPreference = 'Continue'
    & git -C $RepositoryPath @GitArguments 2>$null | Out-Null
    return [int]$LASTEXITCODE
}

function Test-BootstrapFullCommitId {
    param([AllowEmptyString()][string]$Value)
    return ($Value -match '^(?i:[0-9a-f]{40}|[0-9a-f]{64})$')
}

function Restore-BootstrapRevision {
    param(
        [Parameter(Mandatory)][string]$RepositoryPath,
        [Parameter(Mandatory)][string]$PriorRevision,
        [Parameter(Mandatory)][string]$TargetRevision
    )

    $head = Get-BootstrapGitResult -RepositoryPath $RepositoryPath -GitArguments @('rev-parse', '--verify', 'HEAD^{commit}')
    $status = Get-BootstrapGitResult -RepositoryPath $RepositoryPath -GitArguments @('status', '--porcelain')
    if ($head.ExitCode -ne 0 -or $status.ExitCode -ne 0) {
        return [pscustomobject]@{ Succeeded = $false; Reason = 'Git could not verify the current revision and working tree.' }
    }
    if (-not [string]::IsNullOrWhiteSpace($status.Output)) {
        return [pscustomobject]@{ Succeeded = $false; Reason = 'The working tree changed during bootstrap, so automatic reset was withheld to preserve those files.' }
    }
    if ($head.Output -ieq $PriorRevision) {
        return [pscustomobject]@{ Succeeded = $true; Reason = 'The prior revision remained checked out.' }
    }
    if ($head.Output -ine $TargetRevision) {
        return [pscustomobject]@{ Succeeded = $false; Reason = 'HEAD moved to an unexpected revision, so automatic reset was withheld.' }
    }

    $resetExitCode = Invoke-BootstrapGit -RepositoryPath $RepositoryPath -GitArguments @('reset', '--hard', $PriorRevision)
    $restoredHead = Get-BootstrapGitResult -RepositoryPath $RepositoryPath -GitArguments @('rev-parse', '--verify', 'HEAD^{commit}')
    $restoredStatus = Get-BootstrapGitResult -RepositoryPath $RepositoryPath -GitArguments @('status', '--porcelain')
    $succeeded = ($resetExitCode -eq 0 -and $restoredHead.ExitCode -eq 0 -and
        $restoredHead.Output -ieq $PriorRevision -and $restoredStatus.ExitCode -eq 0 -and
        [string]::IsNullOrWhiteSpace($restoredStatus.Output))
    $reason = if ($succeeded) { 'The prior revision was restored and verified.' } else { 'Git could not verify a clean restoration.' }
    return [pscustomobject]@{ Succeeded = $succeeded; Reason = $reason }
}

function Invoke-Bootstrap {
    param(
        [string[]]$ForwardArgs,
        [AllowEmptyString()][string]$ApiKey,
        [AllowEmptyString()][string]$BootstrapRevision
    )
    if (-not (Get-Command git -ErrorAction SilentlyContinue)) {
        if (Get-Command winget -ErrorAction SilentlyContinue) {
            & winget install --id Git.Git -e --silent `
                --accept-package-agreements --accept-source-agreements | Out-Null
            $m = [Environment]::GetEnvironmentVariable('Path','Machine')
            $u = [Environment]::GetEnvironmentVariable('Path','User')
            $env:Path = "$m;$u;$env:Path"
        }
        if (-not (Get-Command git -ErrorAction SilentlyContinue)) {
            Write-Error 'git is required to bootstrap. Install Git for Windows and re-run.'
            exit 2
        }
    }
    if (-not (Test-Path -LiteralPath $Script:InstallRoot)) {
        New-Item -ItemType Directory -Path $Script:InstallRoot -Force | Out-Null
    }
    $canonicalRepoAlreadyExisted = Test-Path -LiteralPath $Script:CanonicalRepo
    if (-not $canonicalRepoAlreadyExisted) {
        $previousErrorActionPreference = $ErrorActionPreference
        $ErrorActionPreference = 'Continue'
        try {
            & git clone --no-checkout --no-tags --single-branch --branch $Script:BootstrapBranch `
                $Script:RepoUrl $Script:CanonicalRepo 2>$null | Out-Null
            $cloneExitCode = $LASTEXITCODE
        } finally {
            $ErrorActionPreference = $previousErrorActionPreference
        }
        if ($cloneExitCode -ne 0) { Write-Error 'git clone failed' -ErrorAction Continue; exit 3 }
        $pendingMarkerExitCode = Invoke-BootstrapGit -RepositoryPath $Script:CanonicalRepo -GitArguments @(
            'config', '--local', 'autoresearch.bootstrapPendingRevisionApproval', 'true'
        )
        if ($pendingMarkerExitCode -ne 0) {
            Write-Error "The new canonical clone could not be marked as awaiting revision approval. No checkout or relaunch was started." -ErrorAction Continue
            exit 3
        }
    }
    $pendingMarkerResult = Get-BootstrapGitResult -RepositoryPath $Script:CanonicalRepo -GitArguments @(
        'config', '--local', '--get', 'autoresearch.bootstrapPendingRevisionApproval'
    )
    if ($pendingMarkerResult.ExitCode -notin @(0, 1)) {
        Write-Error "Refusing to bootstrap canonical install at '$Script:CanonicalRepo' because its pending-clone state could not be verified." -ErrorAction Continue
        exit 4
    }
    $hasPendingBootstrapClone = ($pendingMarkerResult.ExitCode -eq 0 -and $pendingMarkerResult.Output -ceq 'true')
    if ($canonicalRepoAlreadyExisted) {
        $statusResult = Get-BootstrapGitResult -RepositoryPath $Script:CanonicalRepo -GitArguments @('status', '--porcelain')
        if ($statusResult.ExitCode -ne 0) {
            Write-Error "Unable to inspect canonical install at '$Script:CanonicalRepo' before bootstrap (git status --porcelain failed with exit $($statusResult.ExitCode))." -ErrorAction Continue
            exit 4
        }
        $status = $statusResult.Output
        if (-not [string]::IsNullOrWhiteSpace($status)) {
            $dirtyEntries = @(
                $status -split "\r?\n" | Where-Object { -not [string]::IsNullOrWhiteSpace($_) }
            )
            $isPendingNoCheckout = ($hasPendingBootstrapClone -and
                -not (Test-Path -LiteralPath $Script:CanonicalScript -PathType Leaf) -and
                @($dirtyEntries | Where-Object { $_ -notmatch '^( D |D  )' }).Count -eq 0)
            if (-not $isPendingNoCheckout) {
                Write-Error "Refusing to bootstrap canonical install at '$Script:CanonicalRepo' because it has local changes. Commit, stash, or clean the tree before re-running." -ErrorAction Continue
                foreach ($entry in $dirtyEntries) {
                    Write-BootstrapMessage "  $entry"
                }
                exit 4
            }
        }
    }
    $expectedCanonicalRepo = [System.IO.Path]::GetFullPath($Script:CanonicalRepo).TrimEnd([char[]]@([char]92, [char]47))
    $topLevelResult = Get-BootstrapGitResult -RepositoryPath $Script:CanonicalRepo -GitArguments @('rev-parse', '--show-toplevel')
    $topLevelExitCode = $topLevelResult.ExitCode
    $observedTopLevel = $topLevelResult.Output
    $normalizedTopLevel = $null
    if (-not [string]::IsNullOrWhiteSpace($observedTopLevel)) {
        try {
            $normalizedTopLevel = [System.IO.Path]::GetFullPath($observedTopLevel).TrimEnd([char[]]@([char]92, [char]47))
        } catch {
            $normalizedTopLevel = $null
        }
    }
    if ($topLevelExitCode -ne 0 -or $normalizedTopLevel -ine $expectedCanonicalRepo) {
        $displayTopLevel = if ([string]::IsNullOrWhiteSpace($observedTopLevel)) { '<empty>' } else { $observedTopLevel }
        Write-Error "Refusing to bootstrap canonical install at '$Script:CanonicalRepo' because its Git top-level does not match the expected canonical repository. Expected '$expectedCanonicalRepo'; observed '$displayTopLevel' (git exit $topLevelExitCode)." -ErrorAction Continue
        exit 4
    }

    $branchResult = Get-BootstrapGitResult -RepositoryPath $Script:CanonicalRepo -GitArguments @('rev-parse', '--abbrev-ref', 'HEAD')
    $branchExitCode = $branchResult.ExitCode
    $observedBranch = $branchResult.Output
    if ($branchExitCode -ne 0 -or $observedBranch -cne $Script:BootstrapBranch) {
        $displayBranch = if ([string]::IsNullOrWhiteSpace($observedBranch)) { '<empty>' } else { $observedBranch }
        Write-Error "Refusing to bootstrap canonical install at '$Script:CanonicalRepo' because its current branch does not match the approved release branch. Expected '$Script:BootstrapBranch'; observed '$displayBranch' (git exit $branchExitCode)." -ErrorAction Continue
        exit 4
    }

    $originResult = Get-BootstrapGitResult -RepositoryPath $Script:CanonicalRepo -GitArguments @('remote', 'get-url', '--all', 'origin')
    $originOutput = $originResult.Output
    $originExitCode = $originResult.ExitCode
    $origins = @(
        $originOutput -split "\r?\n" | Where-Object { -not [string]::IsNullOrWhiteSpace($_) }
    )
    if ($originExitCode -ne 0 -or $origins.Count -ne 1 -or $origins[0] -cne $Script:RepoUrl) {
        $observedOrigins = if ($origins.Count -eq 0) { '<none>' } else { $origins -join ', ' }
        Write-Error "Refusing to bootstrap canonical install at '$Script:CanonicalRepo' because its origin could not be verified. Expected exactly one origin '$Script:RepoUrl'; observed $($origins.Count): $observedOrigins (git exit $originExitCode)." -ErrorAction Continue
        exit 4
    }

    $headResult = Get-BootstrapGitResult -RepositoryPath $Script:CanonicalRepo -GitArguments @('rev-parse', '--verify', 'HEAD^{commit}')
    $currentHead = $headResult.Output.ToLowerInvariant()
    $hasPriorRevision = ($headResult.ExitCode -eq 0 -and (Test-BootstrapFullCommitId -Value $currentHead))
    $canonicalScriptExists = Test-Path -LiteralPath $Script:CanonicalScript -PathType Leaf
    if ($hasPendingBootstrapClone -and -not $canonicalScriptExists) { $hasPriorRevision = $false }
    if ($canonicalRepoAlreadyExisted -and -not $hasPriorRevision -and
        -not ($hasPendingBootstrapClone -and -not $canonicalScriptExists)) {
        Write-Error "Refusing to bootstrap canonical install at '$Script:CanonicalRepo' because its current full commit ID could not be verified." -ErrorAction Continue
        exit 4
    }
    if (-not $hasPriorRevision) { $currentHead = '' }

    $fetchExitCode = Invoke-BootstrapGit -RepositoryPath $Script:CanonicalRepo -GitArguments @(
        'fetch', '--no-tags', '--no-recurse-submodules', 'origin', $Script:BootstrapBranch
    )
    if ($fetchExitCode -ne 0) {
        Write-Error "git fetch origin $Script:BootstrapBranch failed for '$Script:CanonicalRepo' (exit $fetchExitCode). Current commit remains '$currentHead'; no relaunch was started." -ErrorAction Continue
        exit 3
    }

    $targetResult = Get-BootstrapGitResult -RepositoryPath $Script:CanonicalRepo -GitArguments @('rev-parse', '--verify', 'FETCH_HEAD^{commit}')
    $targetHead = $targetResult.Output.ToLowerInvariant()
    if ($targetResult.ExitCode -ne 0 -or -not (Test-BootstrapFullCommitId -Value $targetHead)) {
        Write-Error "Refusing to bootstrap canonical install at '$Script:CanonicalRepo' because the fetched origin/$Script:BootstrapBranch commit could not be verified. Current commit is '$currentHead'; no relaunch was started." -ErrorAction Continue
        exit 4
    }

    if (-not (Test-BootstrapFullCommitId -Value $BootstrapRevision)) {
        Write-Error "Refusing to bootstrap canonical install at '$Script:CanonicalRepo': expected a full reviewed commit SHA. Current commit is '$currentHead'; fetched target is '$targetHead'. Review that target and retry with -BootstrapRevision '$targetHead' or set AUTORESEARCH_BOOTSTRAP_REVISION. No relaunch was started." -ErrorAction Continue
        exit 4
    }
    $approvedRevision = $BootstrapRevision.ToLowerInvariant()
    if ($approvedRevision -cne $targetHead) {
        Write-Error "Refusing to bootstrap canonical install at '$Script:CanonicalRepo': the supplied full revision does not match origin/$Script:BootstrapBranch. Current commit is '$currentHead'; fetched target is '$targetHead'. Review the target and update the pin before retrying. No relaunch was started." -ErrorAction Continue
        exit 4
    }

    $needsCheckout = -not (Test-Path -LiteralPath $Script:CanonicalScript -PathType Leaf)
    if ($canonicalRepoAlreadyExisted -and $hasPriorRevision -and $currentHead -cne $targetHead) {
        $ancestorExitCode = Invoke-BootstrapGit -RepositoryPath $Script:CanonicalRepo -GitArguments @(
            'merge-base', '--is-ancestor', $currentHead, $targetHead
        )
        if ($ancestorExitCode -ne 0) {
            Write-Error "Refusing to update canonical install at '$Script:CanonicalRepo': target '$targetHead' is not a fast-forward from current commit '$currentHead'. No relaunch was started." -ErrorAction Continue
            exit 4
        }
    }

    $knownGoodRef = 'refs/autoresearch/bootstrap/known-good'
    $recordedRevision = if ($hasPriorRevision) { $currentHead } else { $targetHead }
    $recordExitCode = Invoke-BootstrapGit -RepositoryPath $Script:CanonicalRepo -GitArguments @(
        'update-ref', $knownGoodRef, $recordedRevision
    )
    if ($recordExitCode -ne 0) {
        Write-Error "Could not record the known-good canonical commit '$recordedRevision' at '$knownGoodRef'. No update or relaunch was started." -ErrorAction Continue
        exit 3
    }

    if ($needsCheckout) {
        $checkoutExitCode = Invoke-BootstrapGit -RepositoryPath $Script:CanonicalRepo -GitArguments @('checkout', $Script:BootstrapBranch)
        if ($checkoutExitCode -ne 0) {
            Write-Error "The approved commit '$targetHead' is retained at '$knownGoodRef', but its initial checkout failed. Run git -C `"$Script:CanonicalRepo`" checkout $Script:BootstrapBranch after reviewing the working tree. No relaunch was started." -ErrorAction Continue
            exit 3
        }
    } elseif ($currentHead -cne $targetHead) {
        $mergeExitCode = Invoke-BootstrapGit -RepositoryPath $Script:CanonicalRepo -GitArguments @(
            'merge', '--ff-only', '--no-edit', $targetHead
        )
        if ($mergeExitCode -ne 0) {
            $rollback = Restore-BootstrapRevision -RepositoryPath $Script:CanonicalRepo `
                -PriorRevision $recordedRevision -TargetRevision $targetHead
            if ($rollback.Succeeded) {
                Write-Error "Bootstrap update to '$targetHead' failed (git exit $mergeExitCode). Restored prior commit '$recordedRevision'; recovery ref '$knownGoodRef' remains available. No relaunch was started." -ErrorAction Continue
                exit 3
            }
            Write-Error "Bootstrap update to '$targetHead' failed (git exit $mergeExitCode), and automatic rollback was not completed: $($rollback.Reason) Prior commit '$recordedRevision' remains at '$knownGoodRef'. After reviewing the working tree, recover with: git -C `"$Script:CanonicalRepo`" reset --hard $recordedRevision. No relaunch was started." -ErrorAction Continue
            exit 6
        }
    }

    $updatedHead = Get-BootstrapGitResult -RepositoryPath $Script:CanonicalRepo -GitArguments @('rev-parse', '--verify', 'HEAD^{commit}')
    $updatedStatus = Get-BootstrapGitResult -RepositoryPath $Script:CanonicalRepo -GitArguments @('status', '--porcelain')
    if ($updatedHead.ExitCode -ne 0 -or $updatedHead.Output -ine $targetHead -or
        $updatedStatus.ExitCode -ne 0 -or -not [string]::IsNullOrWhiteSpace($updatedStatus.Output)) {
        $rollback = Restore-BootstrapRevision -RepositoryPath $Script:CanonicalRepo `
            -PriorRevision $recordedRevision -TargetRevision $targetHead
        if ($rollback.Succeeded) {
            Write-Error "Bootstrap verification failed for target '$targetHead'. Restored prior commit '$recordedRevision'; recovery ref '$knownGoodRef' remains available. No relaunch was started." -ErrorAction Continue
            exit 3
        }
        Write-Error "Bootstrap verification failed for target '$targetHead', and automatic rollback was not completed: $($rollback.Reason) Prior commit '$recordedRevision' remains at '$knownGoodRef'. After reviewing the working tree, recover with: git -C `"$Script:CanonicalRepo`" reset --hard $recordedRevision. No relaunch was started." -ErrorAction Continue
        exit 6
    }
    if ($hasPendingBootstrapClone) {
        $clearPendingMarkerExitCode = Invoke-BootstrapGit -RepositoryPath $Script:CanonicalRepo -GitArguments @(
            'config', '--local', '--unset', 'autoresearch.bootstrapPendingRevisionApproval'
        )
        if ($clearPendingMarkerExitCode -ne 0) {
            Write-Error "The approved revision '$targetHead' is checked out and verified, but its pending-clone marker could not be cleared. No relaunch was started." -ErrorAction Continue
            exit 3
        }
    }
    if ($hasPriorRevision) {
        Write-BootstrapMessage "Verified bootstrap target '$targetHead'; prior commit '$recordedRevision' is recoverable at '$knownGoodRef'."
    } else {
        Write-BootstrapMessage "Verified initial bootstrap target '$targetHead'; it is recoverable at '$knownGoodRef'."
    }
    $pwshCmd = Get-Command pwsh.exe -ErrorAction SilentlyContinue
    if (-not $pwshCmd) { $pwshCmd = Get-Command powershell.exe -ErrorAction Stop }
    $argList = @('-NoProfile','-ExecutionPolicy','Bypass','-File', $Script:CanonicalScript) + $ForwardArgs
    if (-not [string]::IsNullOrWhiteSpace($ApiKey)) {
        try {
            $p = Start-ProtectedApiKeyChild -FilePath $pwshCmd.Source -ArgumentList $argList `
                -ApiKeyReference ([ref]$ApiKey) -PipeEnvironmentVariable $Script:ApiKeyPipeEnvironmentVariable
            $ApiKey = $null
            $script:ApiKey = $null
        } catch {
            Write-Error $_.Exception.Message -ErrorAction Continue
            exit 5
        } finally {
            $ApiKey = $null
            $script:ApiKey = $null
        }
    } else {
        $p = Start-Process -FilePath $pwshCmd.Source -ArgumentList $argList -NoNewWindow -PassThru -Wait
    }
    exit $p.ExitCode
}

if (-not [string]::IsNullOrWhiteSpace([Environment]::GetEnvironmentVariable($Script:ApiKeyPipeEnvironmentVariable, 'Process'))) {
    $pendingApiKeyPipe = [Environment]::GetEnvironmentVariable($Script:ApiKeyPipeEnvironmentVariable, 'Process')
    [Environment]::SetEnvironmentVariable($Script:ApiKeyPipeEnvironmentVariable, $null, 'Process')
    try {
        $ApiKey = Receive-ProtectedApiKey -PipeName $pendingApiKeyPipe
    } catch {
        Write-Error 'The protected API-key handoff could not be completed. Provider startup was blocked. Verify local named-pipe access and retry.' -ErrorAction Continue
        exit 5
    } finally {
        $pendingApiKeyPipe = $null
    }
}

if (-not (Test-TruthyEnvValue $env:AUTORESEARCH_DOT_SOURCE_ONLY)) {
    if (-not (Test-RunningFromCanonical)) {
        if ($NoBootstrap) {
            Write-BootstrapMessage "-NoBootstrap was supplied; skipping canonical bootstrap and relaunch for target '$Script:CanonicalRepo'."
        } else {
            Invoke-Bootstrap -ForwardArgs (ConvertTo-ForwardArgs $PSBoundParameters) -ApiKey $ApiKey `
                -BootstrapRevision $BootstrapRevision
        }
    }
}

if ([string]::IsNullOrWhiteSpace($RepoRoot)) {
    if ($PSCommandPath) {
        $RepoRoot = Split-Path -Parent (Split-Path -Parent $PSCommandPath)
    } else {
        $RepoRoot = $Script:CanonicalRepo
    }
}
$RepoRoot = [System.IO.Path]::GetFullPath($RepoRoot).TrimEnd('\', '/')

function New-Dir {
    param([string]$Path)
    if (-not (Test-Path -LiteralPath $Path)) {
        New-Item -ItemType Directory -Path $Path -Force | Out-Null
    }
}

function Test-WindowsHost {
    return [System.Environment]::OSVersion.Platform -eq [System.PlatformID]::Win32NT
}

function Get-LauncherAclPrincipals {
    if (-not (Test-WindowsHost)) {
        throw 'Windows ACLs are only available on Windows hosts.'
    }

    $currentUser = [System.Security.Principal.WindowsIdentity]::GetCurrent().User
    $principals = @(
        $currentUser
        [System.Security.Principal.SecurityIdentifier]::new('S-1-5-18')     # LocalSystem
        [System.Security.Principal.SecurityIdentifier]::new('S-1-5-32-544')  # Built-in Administrators
    )

    $seen = @{}
    return @($principals | Where-Object {
        if ($seen.ContainsKey($_.Value)) { return $false }
        $seen[$_.Value] = $true
        return $true
    })
}

function ConvertTo-LauncherSidValue {
    param([Parameter(Mandatory)]$IdentityReference)
    if ($IdentityReference -is [System.Security.Principal.SecurityIdentifier]) {
        return $IdentityReference.Value
    }
    try {
        return $IdentityReference.Translate([System.Security.Principal.SecurityIdentifier]).Value
    } catch {
        return [string]$IdentityReference
    }
}

function Test-LauncherDirectoryAcl {
    param(
        [Parameter(Mandatory)][string]$Path
    )

    $result = [ordered]@{
        Path              = $Path
        IsHardened        = $false
        Status            = 'Degraded'
        Owner             = $null
        ExpectedOwner    = $null
        MissingPrincipals = @()
        UnexpectedRules   = @()
        InheritanceLocked = $false
        FailureOperation  = $null
        Reason            = $null
    }

    if (-not (Test-WindowsHost)) {
        $result.FailureOperation = 'Windows ACL verification'
        $result.Reason = 'Windows ACL verification is unavailable on this host.'
        return [pscustomobject]$result
    }

    $operation = 'read directory ACL'
    try {
        $acl = Get-Acl -LiteralPath $Path -ErrorAction Stop
        $operation = 'compare directory ACL with launcher policy'
        $principals = @(Get-LauncherAclPrincipals)
        $allowedSids = @($principals | ForEach-Object { $_.Value })
        $result.ExpectedOwner = $principals[0].Value
        $result.Owner = $acl.GetOwner([System.Security.Principal.SecurityIdentifier]).Value

        $readRight = [int][System.Security.AccessControl.FileSystemRights]::Read
        $missing = New-Object System.Collections.Generic.List[string]
        foreach ($principal in $principals) {
            $rules = @($acl.Access | Where-Object {
                $sid = ConvertTo-LauncherSidValue -IdentityReference $_.IdentityReference
                $hasRead = (([int]$_.FileSystemRights -band $readRight) -eq $readRight)
                $sid -eq $principal.Value -and
                    $_.AccessControlType -eq [System.Security.AccessControl.AccessControlType]::Allow -and
                    $hasRead
            })
            $denyRules = @($acl.Access | Where-Object {
                (ConvertTo-LauncherSidValue -IdentityReference $_.IdentityReference) -eq $principal.Value -and
                    $_.AccessControlType -eq [System.Security.AccessControl.AccessControlType]::Deny
            })
            if ($rules.Count -eq 0 -or $denyRules.Count -gt 0) {
                $missing.Add($principal.Value) | Out-Null
            }
        }

        $unexpected = @($acl.Access | Where-Object {
            $sid = ConvertTo-LauncherSidValue -IdentityReference $_.IdentityReference
            $sid -notin $allowedSids
        } | ForEach-Object {
            '{0}:{1}:{2}' -f (ConvertTo-LauncherSidValue -IdentityReference $_.IdentityReference),
                $_.AccessControlType, $_.FileSystemRights
        })

        $result.MissingPrincipals = @($missing)
        $result.UnexpectedRules = @($unexpected)
        $result.InheritanceLocked = [bool]$acl.AreAccessRulesProtected
        $ownerMatches = $result.Owner -eq $result.ExpectedOwner
        $result.IsHardened = $ownerMatches -and
            $result.InheritanceLocked -and
            $result.MissingPrincipals.Count -eq 0 -and
            $result.UnexpectedRules.Count -eq 0

        if ($result.IsHardened) {
            $result.Status = 'Verified'
        } else {
            $result.FailureOperation = 'ACL policy verification'
            $result.Reason = 'The owner, protected inheritance, or explicit allow rules did not match the launcher ACL policy.'
        }
    } catch {
        $result.FailureOperation = $operation
        $result.Reason = $_.Exception.Message
    }

    return [pscustomobject]$result
}

function Set-LauncherDirectoryAcl {
    param(
        [Parameter(Mandatory)][string]$Path,
        [Parameter(Mandatory)][string]$Purpose
    )

    $operation = 'Windows ACL verification'
    try {
        if (-not (Test-WindowsHost)) {
            throw 'Windows ACL hardening is unavailable on this host.'
        }
        $operation = 'create required storage directory'
        if (-not (Test-Path -LiteralPath $Path -PathType Container)) {
            New-Dir -Path $Path
        }

        $operation = 'read directory ACL before repair'
        $principals = @(Get-LauncherAclPrincipals)
        $acl = Get-Acl -LiteralPath $Path -ErrorAction Stop
        $operation = 'prepare restrictive directory ACL'
        $acl.SetOwner($principals[0])
        $acl.SetAccessRuleProtection($true, $false)
        foreach ($existingRule in @($acl.Access)) {
            [void]$acl.RemoveAccessRule($existingRule)
        }

        $inheritance = [System.Security.AccessControl.InheritanceFlags]::ContainerInherit -bor
            [System.Security.AccessControl.InheritanceFlags]::ObjectInherit
        foreach ($principal in $principals) {
            $rule = [System.Security.AccessControl.FileSystemAccessRule]::new(
                $principal,
                [System.Security.AccessControl.FileSystemRights]::FullControl,
                $inheritance,
                [System.Security.AccessControl.PropagationFlags]::None,
                [System.Security.AccessControl.AccessControlType]::Allow
            )
            $acl.AddAccessRule($rule)
        }

        $operation = 'Set-Acl'
        Set-Acl -LiteralPath $Path -AclObject $acl -ErrorAction Stop
        $operation = 'ACL readback verification'
        $verification = Test-LauncherDirectoryAcl -Path $Path
        if (-not $verification.IsHardened) {
            $readbackOperation = if ($verification.FailureOperation) {
                $verification.FailureOperation
            } else {
                'ACL policy verification'
            }
            throw "ACL readback failed during $readbackOperation`: $($verification.Reason)"
        }
        $verification.Status = 'Repaired'
        $verification.FailureOperation = $null
        return $verification
    } catch {
        $reason = $_.Exception.Message
        $failureOperation = $operation
        $repairStep = if ($failureOperation -eq 'Windows ACL verification') {
            'Run the launcher on Windows so the required ACL can be verified.'
        } elseif ($failureOperation -eq 'Set-Acl') {
            "Run the launcher as the account that owns '$Path' with permission to change that directory ACL, then rerun so the launcher can apply and verify its restrictive ACL."
        } elseif ($failureOperation -eq 'ACL readback verification') {
            "Inspect '$Path', set its owner to the current user, disable inheritance, and remove access for principals outside the current user, Administrators, and SYSTEM; then rerun so the launcher can verify the repaired ACL."
        } else {
            "Restore the owning account's ability to read and change the ACL on '$Path', then rerun so the launcher can apply and verify its restrictive ACL."
        }
        $warning = "Refusing launcher storage for $Purpose '$Path': operation '$failureOperation' failed: $reason Repair step: $repairStep Existing files are preserved."
        Write-Warning $warning
        return [pscustomobject]@{
            Path             = $Path
            IsHardened       = $false
            Status           = 'Refused'
            FailureOperation = $failureOperation
            Reason           = $reason
            RepairStep       = $repairStep
            Warning          = $warning
        }
    }
}

function Ensure-LauncherDirectoryAcl {
    param(
        [Parameter(Mandatory)][string]$Path,
        [Parameter(Mandatory)][string]$Purpose
    )

    if ($null -eq (Get-Variable -Scope Script -Name LauncherAclStatus -ErrorAction SilentlyContinue)) {
        $Script:LauncherAclStatus = @{}
    }
    $priorFailure = Get-Variable -Scope Script -Name LauncherAclFailure -ValueOnly -ErrorAction SilentlyContinue
    if ($null -ne $priorFailure) {
        throw $priorFailure
    }
    try {
        $key = [System.IO.Path]::GetFullPath($Path).TrimEnd('\', '/')
    } catch {
        $key = $Path
    }
    $verification = Test-LauncherDirectoryAcl -Path $Path
    if ($verification.IsHardened) {
        if ($Script:LauncherAclStatus.ContainsKey($key) -and
            $Script:LauncherAclStatus[$key].Status -eq 'Repaired') {
            $verification.Status = 'Repaired'
        }
        $Script:LauncherAclStatus[$key] = $verification
        return $verification
    }

    $result = Set-LauncherDirectoryAcl -Path $Path -Purpose $Purpose
    if (-not $result.IsHardened) {
        $message = $result.Warning
        $failure = [System.InvalidOperationException]::new($message)
        $failure.Data['LauncherAclStatus'] = 'Refused'
        $failure.Data['Path'] = $Path
        $failure.Data['Purpose'] = $Purpose
        $failure.Data['FailureOperation'] = $result.FailureOperation
        $Script:LauncherAclFailure = $failure
        throw $failure
    }

    $Script:LauncherAclStatus[$key] = $result
    return $result
}

function Initialize-LauncherStorage {
    $Script:LauncherAclFailure = $null
    New-Dir -Path $LogDir
    $statePath = Get-TaskLaunchStatePath
    $stateDirectory = Split-Path -Parent $statePath
    if ([string]::IsNullOrWhiteSpace($stateDirectory)) {
        $stateDirectory = $LogDir
    }
    New-Dir -Path $stateDirectory

    # Logs include host-local paths and run metadata; task state includes process
    # details and redacted command lines; per-user defaults include provider
    # endpoints, deployment names, log paths, and schedule choices. Require a
    # restrictive readback for each storage directory before allowing writes.
    # The legacy beside-launcher launch.json is import-only: verify its file
    # ACL before reading it, and never change ACLs on its application directory.
    $requiredDirectories = @(
        [pscustomobject]@{ Path = $LogDir; Purpose = 'launcher log directory' },
        [pscustomobject]@{ Path = $stateDirectory; Purpose = 'task launch state directory' }
    )
    if (-not [string]::IsNullOrWhiteSpace($Script:DefaultsPath) -and
        -not [string]::IsNullOrWhiteSpace($Script:LegacyDefaultsPath) -and
        -not [string]::Equals(
            [System.IO.Path]::GetFullPath($Script:DefaultsPath),
            [System.IO.Path]::GetFullPath($Script:LegacyDefaultsPath),
            [System.StringComparison]::OrdinalIgnoreCase)) {
        $defaultsDirectory = Split-Path -Parent $Script:DefaultsPath
        if (-not [string]::IsNullOrWhiteSpace($defaultsDirectory)) {
            New-Dir -Path $defaultsDirectory
            $requiredDirectories += [pscustomobject]@{
                Path = $defaultsDirectory
                Purpose = 'per-user launcher configuration directory'
            }
        }
    }

    $checkedDirectories = @{}
    foreach ($directory in $requiredDirectories) {
        $directoryKey = [System.IO.Path]::GetFullPath($directory.Path).TrimEnd('\', '/')
        if ($checkedDirectories.ContainsKey($directoryKey)) {
            continue
        }
        $checkedDirectories[$directoryKey] = $true
        Ensure-LauncherDirectoryAcl -Path $directory.Path -Purpose $directory.Purpose | Out-Null
    }
}

function Get-AggregateLogArchivePaths {
    param([string]$AggregateLogPath = $Script:AggregateLog)

    $directory = Split-Path -Parent $AggregateLogPath
    if (-not (Test-Path -LiteralPath $directory -PathType Container)) { return @() }
    $stem = [System.IO.Path]::GetFileNameWithoutExtension($AggregateLogPath)
    return @(Get-ChildItem -LiteralPath $directory -Filter "$stem-archive-*.jsonl" -File -ErrorAction Stop |
        Sort-Object -Property Name -Descending)
}

function Get-AggregateLogMutexName {
    param([string]$AggregateLogPath = $Script:AggregateLog)

    $canonicalPath = [System.IO.Path]::GetFullPath($AggregateLogPath).TrimEnd('\', '/').ToUpperInvariant()
    $pathBytes = [System.Text.Encoding]::UTF8.GetBytes($canonicalPath)
    $algorithm = [System.Security.Cryptography.SHA256]::Create()
    try {
        $hash = [System.BitConverter]::ToString($algorithm.ComputeHash($pathBytes)).Replace('-', '').ToLowerInvariant()
    } finally {
        [System.Array]::Clear($pathBytes, 0, $pathBytes.Length)
        $algorithm.Dispose()
    }

    return "Global\myTechToday.Autoresearch.AggregateLog.$hash"
}

function Move-AggregateLogFile {
    param(
        [Parameter(Mandatory)][string]$Source,
        [Parameter(Mandatory)][string]$Destination
    )

    [System.IO.File]::Move($Source, $Destination)
}

function Replace-AggregateLogFile {
    param(
        [Parameter(Mandatory)][string]$Source,
        [Parameter(Mandatory)][string]$Destination
    )

    $backupPath = "$Destination.compact-backup.tmp"
    if (Test-Path -LiteralPath $backupPath) {
        throw 'A previous aggregate compaction recovery copy is still present.'
    }
    [System.IO.File]::Replace($Source, $Destination, $backupPath)
    try {
        [System.IO.File]::Delete($backupPath)
    } catch {
        throw 'Aggregate compaction installed the bounded file but could not remove its recovery copy.'
    }
}

function Write-AggregateLogLineToFile {
    param(
        [Parameter(Mandatory)][string]$Path,
        [Parameter(Mandatory)][string]$Line,
        [switch]$CreateOrReplace
    )

    $mode = if ($CreateOrReplace) { [System.IO.FileMode]::Create } else { [System.IO.FileMode]::Append }
    $payload = [System.Text.Encoding]::UTF8.GetBytes($Line + [System.Environment]::NewLine)
    $stream = [System.IO.FileStream]::new(
        $Path,
        $mode,
        [System.IO.FileAccess]::Write,
        [System.IO.FileShare]::Read
    )
    try {
        $stream.Write($payload, 0, $payload.Length)
        $stream.Flush()
    } finally {
        $stream.Dispose()
    }
}

function Get-AggregateLogRetentionPlan {
    param(
        [object[]]$ArchivePaths = @(),
        [string]$NewArchivePath,
        [int]$RetentionCount = $Script:AggregateLogArchiveRetentionCount
    )

    $paths = @($ArchivePaths | ForEach-Object {
        if ($_ -is [System.IO.FileInfo]) { $_.FullName } else { [string]$_ }
    })
    if (-not [string]::IsNullOrWhiteSpace($NewArchivePath)) { $paths += $NewArchivePath }
    $orderedPaths = @($paths | Sort-Object -Descending)
    $plannedPrunePaths = @($orderedPaths | Select-Object -Skip $RetentionCount)

    return [pscustomobject]@{
        ArchivePaths       = $orderedPaths
        PlannedPrunePaths  = $plannedPrunePaths
        RetentionCount     = $RetentionCount
    }
}

function New-AggregateLogArchivePath {
    param([string]$AggregateLogPath = $Script:AggregateLog)

    $directory = Split-Path -Parent $AggregateLogPath
    $stem = [System.IO.Path]::GetFileNameWithoutExtension($AggregateLogPath)
    $stamp = [System.DateTime]::UtcNow.ToString('yyyyMMddTHHmmssfffffffZ')
    $suffix = [System.Guid]::NewGuid().ToString('N')
    return Join-Path $directory "$stem-archive-$stamp-$suffix.jsonl"
}

function New-AggregateContinuationLine {
    param(
        [Parameter(Mandatory)][string]$SourceArchiveName,
        [long]$SourceBytes = 0,
        [string[]]$PlannedPrunePaths = @(),
        [string]$Kind = 'size-rotation'
    )

    $plannedNames = @($PlannedPrunePaths | ForEach-Object { [System.IO.Path]::GetFileName($_) })
    $record = [ordered]@{
        ts       = [System.DateTime]::UtcNow.ToString('o')
        level    = 'info'
        msg      = 'Aggregate log continued after size-based rotation.'
        rotation = [ordered]@{
            kind           = $Kind
            continuedFrom  = $SourceArchiveName
            archivedBytes  = $SourceBytes
            retention      = [ordered]@{
                phase         = 'planned'
                retentionCount = $Script:AggregateLogArchiveRetentionCount
                plannedDelete = $plannedNames
            }
        }
    }
    return $record | ConvertTo-Json -Compress -Depth 8
}

function New-AggregateRetentionOutcomeLine {
    param(
        [string[]]$PlannedPrunePaths = @(),
        [string[]]$DeletedNames = @(),
        [string[]]$FailedNames = @(),
        [string]$Reason = 'size-rotation'
    )

    $record = [ordered]@{
        ts        = [System.DateTime]::UtcNow.ToString('o')
        level     = if ($FailedNames.Count -gt 0) { 'warn' } else { 'info' }
        msg       = 'Aggregate log archive retention completed.'
        retention = [ordered]@{
            phase         = 'completed'
            reason        = $Reason
            retentionCount = $Script:AggregateLogArchiveRetentionCount
            plannedDelete = @($PlannedPrunePaths | ForEach-Object { [System.IO.Path]::GetFileName($_) })
            deleted       = @($DeletedNames)
            failed        = @($FailedNames)
        }
    }
    return $record | ConvertTo-Json -Compress -Depth 8
}

function Complete-AggregateLogRetention {
    param(
        [string[]]$PlannedPrunePaths = @(),
        [string]$Reason = 'size-rotation'
    )

    $deleted = New-Object System.Collections.Generic.List[string]
    $failed = New-Object System.Collections.Generic.List[string]
    foreach ($path in $PlannedPrunePaths) {
        $name = [System.IO.Path]::GetFileName($path)
        try {
            if (Test-Path -LiteralPath $path) {
                Remove-Item -LiteralPath $path -Force -ErrorAction Stop
                $deleted.Add($name) | Out-Null
            }
        } catch {
            $failed.Add($name) | Out-Null
        }
    }

    $summaryLine = New-AggregateRetentionOutcomeLine -PlannedPrunePaths $PlannedPrunePaths `
        -DeletedNames @($deleted) -FailedNames @($failed) -Reason $Reason
    Write-AggregateLogLineToFile -Path $Script:AggregateLog -Line $summaryLine

    if ($failed.Count -gt 0) {
        throw 'Aggregate log archive retention failed; extra diagnostics were retained. Check log-directory permissions and retry.'
    }
    return [pscustomobject]@{
        Planned = @($PlannedPrunePaths | ForEach-Object { [System.IO.Path]::GetFileName($_) })
        Deleted = @($deleted)
        Failed  = @($failed)
    }
}

function Get-AggregateLogBoundedLine {
    param(
        [Parameter(Mandatory)][string]$Line,
        [Parameter(Mandatory)][long]$MaxBytes,
        [bool]$HasPerRunLog = $false
    )

    $newlineBytes = [System.Text.Encoding]::UTF8.GetByteCount([System.Environment]::NewLine)
    $lineBytes = [System.Text.Encoding]::UTF8.GetByteCount($Line) + $newlineBytes
    $controlReserve = [System.Math]::Min([long]2048, [long][System.Math]::Max(256, [System.Math]::Floor($MaxBytes / 2)))
    if ($lineBytes -le ($MaxBytes - $controlReserve)) { return $Line }

    $timestamp = [System.DateTime]::UtcNow.ToString('o')
    $level = 'warn'
    try {
        $sourceRecord = ConvertFrom-Json -InputObject $Line -ErrorAction Stop
        if (-not [string]::IsNullOrWhiteSpace([string]$sourceRecord.ts)) { $timestamp = [string]$sourceRecord.ts }
        if ($sourceRecord.level -in @('info', 'warn', 'error', 'stdout', 'stderr', 'debug')) { $level = [string]$sourceRecord.level }
    } catch {
        # Keep the bounded fallback independent of malformed source data.
    }

    $summary = [ordered]@{
        ts             = $timestamp
        level          = $level
        msg            = 'Aggregate event exceeded the aggregate record limit.'
        truncated      = $true
        detailsInPerRun = $HasPerRunLog
    }
    $summaryLine = $summary | ConvertTo-Json -Compress -Depth 4
    if (([System.Text.Encoding]::UTF8.GetByteCount($summaryLine) + $newlineBytes) -gt $MaxBytes) {
        throw 'The aggregate log size limit is too small for a valid summary record.'
    }
    return $summaryLine
}

function Compact-AggregateLogIfNeeded {
    param(
        [string]$AggregateLogPath = $Script:AggregateLog,
        [long]$MaxBytes = $Script:AggregateLogMaxBytes
    )

    $backupPath = "$AggregateLogPath.compact-backup.tmp"
    if (Test-Path -LiteralPath $backupPath -PathType Leaf) {
        try {
            [System.IO.File]::Delete($backupPath)
        } catch {
            throw 'Aggregate compaction recovery copy could not be removed; no new aggregate record was written.'
        }
    }
    if (-not (Test-Path -LiteralPath $AggregateLogPath -PathType Leaf)) { return }
    $originalBytes = [long](Get-Item -LiteralPath $AggregateLogPath -ErrorAction Stop).Length
    if ($originalBytes -le $MaxBytes) { return }

    $newlineBytes = [System.Text.Encoding]::UTF8.GetByteCount([System.Environment]::NewLine)
    $tailBudget = [long][System.Math]::Floor($MaxBytes * 0.45)
    if ($tailBudget -lt 1) { throw 'The aggregate log size limit is too small to compact safely.' }
    $tail = New-Object 'System.Collections.Generic.List[object]'
    $tailBytes = [long]0
    $droppedRecords = [long]0
    $invalidRecords = [long]0
    $latestFailureTs = $null
    $reader = [System.IO.StreamReader]::new($AggregateLogPath, [System.Text.Encoding]::UTF8, $true)
    try {
        while ($null -ne ($line = $reader.ReadLine())) {
            $lineBytes = [System.Text.Encoding]::UTF8.GetByteCount($line) + $newlineBytes
            try {
                $parsed = ConvertFrom-Json -InputObject $line -ErrorAction Stop
            } catch {
                $invalidRecords++
                continue
            }
            if ([string]$parsed.level -eq 'error') { $latestFailureTs = [string]$parsed.ts }
            if ($lineBytes -gt $tailBudget) {
                $droppedRecords++
                continue
            }
            $tail.Add([pscustomobject]@{ Line = $line; Bytes = $lineBytes }) | Out-Null
            $tailBytes += $lineBytes
            while ($tailBytes -gt $tailBudget -and $tail.Count -gt 0) {
                $tailBytes -= [long]$tail[0].Bytes
                $tail.RemoveAt(0)
                $droppedRecords++
            }
        }
    } finally {
        $reader.Dispose()
    }

    $latestFailure = if ($latestFailureTs) {
        [ordered]@{ ts = $latestFailureTs; level = 'error'; msg = 'See the retained per-run failure log for full details.' }
    } else { $null }
    $markerTs = if ($tail.Count -gt 0) {
        try { [string]((ConvertFrom-Json -InputObject $tail[0].Line -ErrorAction Stop).ts) } catch { [System.DateTime]::UtcNow.ToString('o') }
    } else { [System.DateTime]::UtcNow.ToString('o') }

    while ($true) {
        $marker = [ordered]@{
            ts       = $markerTs
            level    = 'warn'
            msg      = 'Earlier aggregate history was compacted to the configured size limit.'
            rotation = [ordered]@{
                kind                = 'legacy-compaction'
                previousBytes       = $originalBytes
                droppedRecords      = $droppedRecords
                invalidRecords      = $invalidRecords
                latestFailure       = $latestFailure
            }
        }
        $markerLine = $marker | ConvertTo-Json -Compress -Depth 8
        $totalBytes = [System.Text.Encoding]::UTF8.GetByteCount($markerLine) + $newlineBytes + $tailBytes
        if ($totalBytes -le $MaxBytes -or $tail.Count -eq 0) { break }
        $tailBytes -= [long]$tail[0].Bytes
        $tail.RemoveAt(0)
        $droppedRecords++
        $markerTs = if ($tail.Count -gt 0) {
            try { [string]((ConvertFrom-Json -InputObject $tail[0].Line -ErrorAction Stop).ts) } catch { [System.DateTime]::UtcNow.ToString('o') }
        } else { [System.DateTime]::UtcNow.ToString('o') }
    }

    $lines = New-Object System.Collections.Generic.List[string]
    $lines.Add($markerLine) | Out-Null
    foreach ($entry in $tail) { $lines.Add([string]$entry.Line) | Out-Null }
    $content = [string]::Join([System.Environment]::NewLine, $lines) + [System.Environment]::NewLine
    $temporaryPath = "$AggregateLogPath.compact.tmp"
    try {
        [System.IO.File]::WriteAllText($temporaryPath, $content, [System.Text.UTF8Encoding]::new($false))
        Replace-AggregateLogFile -Source $temporaryPath -Destination $AggregateLogPath
    } catch {
        try { if (Test-Path -LiteralPath $temporaryPath) { [System.IO.File]::Delete($temporaryPath) } } catch { }
        throw 'Aggregate log compaction failed; the active file or a recoverable copy remains. Check log-directory permissions and free space.'
    }
}

function Restore-AggregateLogHandoff {
    param([string]$AggregateLogPath = $Script:AggregateLog)

    if (Test-Path -LiteralPath $AggregateLogPath -PathType Leaf) { return }
    $temporaryPath = "$AggregateLogPath.rotation.tmp"
    if (Test-Path -LiteralPath $temporaryPath -PathType Leaf) {
        Move-AggregateLogFile -Source $temporaryPath -Destination $AggregateLogPath
        return
    }

    $archives = @(Get-AggregateLogArchivePaths -AggregateLogPath $AggregateLogPath)
    if ($archives.Count -eq 0) { return }
    $archive = $archives[0]
    $marker = New-AggregateContinuationLine -SourceArchiveName $archive.Name -SourceBytes $archive.Length `
        -PlannedPrunePaths @() -Kind 'recovered-handoff'
    Write-AggregateLogLineToFile -Path $AggregateLogPath -Line $marker -CreateOrReplace
}

function Invoke-AggregateLogRotation {
    param(
        [Parameter(Mandatory)][string]$NextLine,
        [string]$AggregateLogPath = $Script:AggregateLog
    )

    $archives = @(Get-AggregateLogArchivePaths -AggregateLogPath $AggregateLogPath)
    if ($archives.Count -gt $Script:AggregateLogArchiveRetentionCount) {
        throw 'Aggregate log retention cleanup is pending; no new rotation was started.'
    }

    $archivePath = New-AggregateLogArchivePath -AggregateLogPath $AggregateLogPath
    $retentionPlan = Get-AggregateLogRetentionPlan -ArchivePaths $archives -NewArchivePath $archivePath `
        -RetentionCount $Script:AggregateLogArchiveRetentionCount
    $sourceBytes = [long](Get-Item -LiteralPath $AggregateLogPath -ErrorAction Stop).Length
    $markerLine = New-AggregateContinuationLine -SourceArchiveName (Split-Path -Leaf $archivePath) `
        -SourceBytes $sourceBytes -PlannedPrunePaths $retentionPlan.PlannedPrunePaths
    $newlineBytes = [System.Text.Encoding]::UTF8.GetByteCount([System.Environment]::NewLine)
    $handoffBytes = [System.Text.Encoding]::UTF8.GetByteCount($markerLine) + $newlineBytes +
        [System.Text.Encoding]::UTF8.GetByteCount($NextLine) + $newlineBytes
    if ($handoffBytes -gt $Script:AggregateLogMaxBytes) {
        throw 'Aggregate rotation marker and pending record exceed the configured segment limit.'
    }

    $temporaryPath = "$AggregateLogPath.rotation.tmp"
    Write-AggregateLogLineToFile -Path $temporaryPath -Line $markerLine -CreateOrReplace
    $sourceMoved = $false
    try {
        Move-AggregateLogFile -Source $AggregateLogPath -Destination $archivePath
        $sourceMoved = $true
        Move-AggregateLogFile -Source $temporaryPath -Destination $AggregateLogPath
    } catch {
        $restored = -not $sourceMoved
        if ($sourceMoved -and -not (Test-Path -LiteralPath $AggregateLogPath)) {
            try {
                Move-AggregateLogFile -Source $archivePath -Destination $AggregateLogPath
                $restored = $true
            } catch {
                $restored = $false
            }
        }
        if ($restored) {
            try { if (Test-Path -LiteralPath $temporaryPath) { [System.IO.File]::Delete($temporaryPath) } } catch { }
            throw 'Aggregate rotation handoff failed; the prior aggregate file remains available.'
        }
        throw "Aggregate rotation handoff failed; the prior diagnostics remain in recoverable archive '$([System.IO.Path]::GetFileName($archivePath))'."
    }

    Complete-AggregateLogRetention -PlannedPrunePaths $retentionPlan.PlannedPrunePaths -Reason 'size-rotation' | Out-Null
}

function Add-AggregateLogEntry {
    param(
        [Parameter(Mandatory)][string]$Line,
        [bool]$HasPerRunLog = $false
    )

    $mutex = $null
    $ownsMutex = $false
    try {
        $maxBytes = [long]$Script:AggregateLogMaxBytes
        if ($maxBytes -lt 512) { throw 'Aggregate log size limit must be at least 512 bytes.' }
        if ($Script:AggregateLogArchiveRetentionCount -lt 0) { throw 'Aggregate log archive retention cannot be negative.' }

        $mutexName = Get-AggregateLogMutexName -AggregateLogPath $Script:AggregateLog
        $mutex = [System.Threading.Mutex]::new($false, $mutexName)
        try {
            $ownsMutex = $mutex.WaitOne([int]$Script:AggregateLogMutexWaitMilliseconds)
        } catch [System.Threading.AbandonedMutexException] {
            $ownsMutex = $true
        }
        if (-not $ownsMutex) { throw 'Aggregate log writer coordination timed out.' }

        Restore-AggregateLogHandoff -AggregateLogPath $Script:AggregateLog
        $archives = @(Get-AggregateLogArchivePaths -AggregateLogPath $Script:AggregateLog)
        if ($archives.Count -gt $Script:AggregateLogArchiveRetentionCount) {
            $pendingPlan = Get-AggregateLogRetentionPlan -ArchivePaths $archives `
                -RetentionCount $Script:AggregateLogArchiveRetentionCount
            Complete-AggregateLogRetention -PlannedPrunePaths $pendingPlan.PlannedPrunePaths `
                -Reason 'retry-pending-retention' | Out-Null
            $archives = @(Get-AggregateLogArchivePaths -AggregateLogPath $Script:AggregateLog)
            if ($archives.Count -gt $Script:AggregateLogArchiveRetentionCount) {
                throw 'Aggregate log retention remains above its configured limit.'
            }
        }

        Compact-AggregateLogIfNeeded -AggregateLogPath $Script:AggregateLog -MaxBytes $maxBytes
        $boundedLine = Get-AggregateLogBoundedLine -Line $Line -MaxBytes $maxBytes -HasPerRunLog $HasPerRunLog
        $newlineBytes = [System.Text.Encoding]::UTF8.GetByteCount([System.Environment]::NewLine)
        $lineBytes = [System.Text.Encoding]::UTF8.GetByteCount($boundedLine) + $newlineBytes
        $currentBytes = if (Test-Path -LiteralPath $Script:AggregateLog -PathType Leaf) {
            [long](Get-Item -LiteralPath $Script:AggregateLog -ErrorAction Stop).Length
        } else { [long]0 }

        if ($currentBytes -gt 0 -and ($currentBytes + $lineBytes) -gt $maxBytes) {
            Invoke-AggregateLogRotation -NextLine $boundedLine -AggregateLogPath $Script:AggregateLog
            $currentBytes = [long](Get-Item -LiteralPath $Script:AggregateLog -ErrorAction Stop).Length
        }
        if (($currentBytes + $lineBytes) -gt $maxBytes) {
            throw 'Aggregate log record cannot fit within the configured segment limit.'
        }
        Write-AggregateLogLineToFile -Path $Script:AggregateLog -Line $boundedLine
    } catch {
        $safeMessage = 'Aggregate launcher log write or rotation failed. Existing diagnostics remain in the active file or a recoverable archive. Check log permissions and free space, then retry.'
        Write-Host "[error] $safeMessage" -ForegroundColor Red
        throw [System.IO.IOException]::new($safeMessage)
    } finally {
        if ($ownsMutex -and $null -ne $mutex) { $mutex.ReleaseMutex() }
        if ($null -ne $mutex) { $mutex.Dispose() }
    }
}

function Write-Json {
    param(
        [ValidateSet('info', 'warn', 'error', 'stdout', 'stderr', 'debug')][string]$Level,
        [string]$Message,
        [hashtable]$Extra = $null
    )
    $aclFailure = Get-Variable -Scope Script -Name LauncherAclFailure -ValueOnly -ErrorAction SilentlyContinue
    if ($null -ne $aclFailure) {
        throw $aclFailure.Message
    }
    $record = [ordered]@{
        ts    = (Get-Date).ToUniversalTime().ToString('o')
        level = $Level
        msg   = $Message
    }
    if ($null -ne $Extra) {
        foreach ($k in $Extra.Keys) { $record[$k] = $Extra[$k] }
    }
    $line = $record | ConvertTo-Json -Compress -Depth 6
    $aggregateDirectory = Split-Path -Parent $Script:AggregateLog
    New-Dir -Path $aggregateDirectory
    Ensure-LauncherDirectoryAcl -Path $aggregateDirectory -Purpose 'launcher log root' | Out-Null
    if ($Script:RunLogPath) {
        $runLogDirectory = Split-Path -Parent $Script:RunLogPath
        if (-not [string]::IsNullOrWhiteSpace($runLogDirectory)) {
            New-Dir -Path $runLogDirectory
            $aggregateFullPath = [System.IO.Path]::GetFullPath($aggregateDirectory).TrimEnd('\', '/')
            $runLogFullPath = [System.IO.Path]::GetFullPath($runLogDirectory).TrimEnd('\', '/')
            if (-not [string]::Equals($aggregateFullPath, $runLogFullPath, [System.StringComparison]::OrdinalIgnoreCase)) {
                Ensure-LauncherDirectoryAcl -Path $runLogDirectory -Purpose 'per-run launcher log directory' | Out-Null
            }
        }
    }
    Add-AggregateLogEntry -Line $line -HasPerRunLog ([bool]$Script:RunLogPath)
    if ($Script:RunLogPath) {
        Add-Content -LiteralPath $Script:RunLogPath -Value $line -Encoding UTF8
    }
    if ($Level -in @('info', 'warn', 'error')) {
        $color = switch ($Level) { 'info' { 'Gray' } 'warn' { 'Yellow' } 'error' { 'Red' } }
        Write-Host "[$Level] $Message" -ForegroundColor $color
    } elseif ($Level -eq 'debug' -and $Script:DebugEnabled) {
        Write-Host "[debug] $Message" -ForegroundColor DarkCyan
    }
}

function Write-DebugLog {
    param(
        [Parameter(Mandatory)][string]$Message,
        [hashtable]$Extra = $null
    )
    if (-not $Script:DebugEnabled) { return }
    try {
        Write-Json -Level debug -Message $Message -Extra $Extra
    } catch {
        # Never let debug logging derail the script.
    }
}

function Get-CurrentProcessCommandLine {
    if (-not (Test-WindowsHost)) { return $null }
    try {
        $process = Get-CimInstance -ClassName Win32_Process -Filter "ProcessId = $PID" -ErrorAction Stop
        return $process.CommandLine
    } catch {
        return $null
    }
}

function Get-RedactedTaskLaunchCommandLine {
    param([AllowNull()][string]$CommandLine)
    if ([string]::IsNullOrWhiteSpace($CommandLine)) { return $CommandLine }

    $redacted = $CommandLine
    foreach ($parameterName in @('ApiKey', 'AzureEndpoint', 'AzureDeployment')) {
        $pattern = "(?i)(^|\s+)(-$([regex]::Escape($parameterName)))(\s+|=|:)(?:'[^']*'|""[^""]*""|\S+)"
        $redacted = [regex]::Replace($redacted, $pattern, '$1$2$3[REDACTED]')
    }
    return $redacted
}

function Get-RedactedTaskLaunchState {
    param([Parameter(Mandatory)][hashtable]$State)

    $redactedState = [ordered]@{}
    foreach ($key in $State.Keys) {
        $value = $State[$key]
        if (($value -is [string]) -and ($key -match '(?i)Command(Line)?$')) {
            $value = Get-RedactedTaskLaunchCommandLine -CommandLine $value
        }
        $redactedState[$key] = $value
    }
    return $redactedState
}

function Get-TaskLaunchStatePath {
    if (-not [string]::IsNullOrWhiteSpace($Script:TaskLaunchStatePath)) {
        return $Script:TaskLaunchStatePath
    }
    $logRoot = $LogDir
    if ([string]::IsNullOrWhiteSpace($logRoot)) {
        $logRoot = Join-Path (Join-Path $env:TEMP 'myTech.Today') 'logs'
    }
    return Join-Path $logRoot 'autoresearch-task-launch.json'
}

function Write-TaskLaunchState {
    param([Parameter(Mandatory)][hashtable]$State)
    try {
        $statePath = Get-TaskLaunchStatePath
        $stateDirectory = Split-Path -Parent $statePath
        New-Dir -Path $stateDirectory
        Ensure-LauncherDirectoryAcl -Path $stateDirectory -Purpose 'task launch state directory' | Out-Null
        $redactedState = Get-RedactedTaskLaunchState -State $State
        ($redactedState | ConvertTo-Json -Depth 8) | Set-Content -LiteralPath $statePath -Encoding UTF8
    } catch {
        $stateWriteError = $_
        $message = "Task launch state write failed at '$(Get-TaskLaunchStatePath)': $($stateWriteError.Exception.Message)"
        $aclFailure = Get-Variable -Scope Script -Name LauncherAclFailure -ValueOnly -ErrorAction SilentlyContinue
        if ($null -ne $aclFailure -or $stateWriteError.Exception.Data['LauncherAclStatus'] -eq 'Refused') {
            Write-Warning $message
        } else {
            try {
                Write-Json -Level warn -Message $message -Extra @{
                    statePath = (Get-TaskLaunchStatePath)
                }
            } catch {
                Write-Warning $message
            }
        }
        throw $stateWriteError.Exception
    }
}

function Test-CommandOnPath {
    param([string]$Name)
    return [bool](Get-Command -Name $Name -ErrorAction SilentlyContinue)
}

function Update-SessionPath {
    $machine = [Environment]::GetEnvironmentVariable('Path', 'Machine')
    $user = [Environment]::GetEnvironmentVariable('Path', 'User')
    $combined = @($machine, $user, $env:Path) -join ';'
    $segments = $combined -split ';' | Where-Object { $_ -and -not [string]::IsNullOrWhiteSpace($_) } | Select-Object -Unique
    $env:Path = ($segments -join ';')
}

function Invoke-Winget {
    param([string[]]$Arguments)
    if (-not (Test-CommandOnPath 'winget')) { return $false }
    & winget @Arguments | Out-Null
    return ($LASTEXITCODE -eq 0)
}

function Install-Tool {
    param(
        [Parameter(Mandatory)][string]$Name,
        [string]$WingetId,
        [string]$PipxPackage,
        [string]$PipPackage,
        [string]$NpmPackage
    )
    if (Test-CommandOnPath $Name) {
        $resolved = (Get-Command $Name -ErrorAction SilentlyContinue).Source
        Write-DebugLog "Install-Tool: '$Name' already on PATH at '$resolved'"
        return
    }
    Write-Json -Level info -Message "$Name not on PATH; attempting install"
    Write-DebugLog "Install-Tool: trying providers for '$Name'" -Extra @{
        winget = $WingetId; pipx = $PipxPackage; pip = $PipPackage; npm = $NpmPackage
    }
    $ok = $false
    if ($WingetId) {
        $ok = Invoke-Winget @('install', '--id', $WingetId, '--source', 'winget',
            '--accept-package-agreements', '--accept-source-agreements',
            '--silent', '--disable-interactivity')
        Write-DebugLog "Install-Tool: winget install '$WingetId' ok=$ok exit=$LASTEXITCODE"
    }
    if (-not $ok -and $PipxPackage -and (Test-CommandOnPath 'pipx')) {
        & pipx install $PipxPackage | Out-Null
        $ok = ($LASTEXITCODE -eq 0)
        Write-DebugLog "Install-Tool: pipx install '$PipxPackage' ok=$ok exit=$LASTEXITCODE"
    }
    if (-not $ok -and $PipPackage -and (Test-CommandOnPath 'pip')) {
        & pip install --user $PipPackage | Out-Null
        $ok = ($LASTEXITCODE -eq 0)
        Write-DebugLog "Install-Tool: pip install '$PipPackage' ok=$ok exit=$LASTEXITCODE"
    }
    if (-not $ok -and $NpmPackage -and (Test-CommandOnPath 'npm')) {
        & npm install -g $NpmPackage | Out-Null
        $ok = ($LASTEXITCODE -eq 0)
        Write-DebugLog "Install-Tool: npm install -g '$NpmPackage' ok=$ok exit=$LASTEXITCODE"
    }
    Update-SessionPath
    if (-not (Test-CommandOnPath $Name)) {
        throw "$Name is required but could not be installed automatically. Install $Name manually and re-run."
    }
    $resolved = (Get-Command $Name -ErrorAction SilentlyContinue).Source
    Write-DebugLog "Install-Tool: '$Name' now resolvable at '$resolved'"
}

function Test-OllamaListening {
    try {
        Invoke-RestMethod -Uri ("$OllamaHost/api/tags") -Method Get -TimeoutSec 2 | Out-Null
        Write-DebugLog "Test-OllamaListening: reachable at $OllamaHost"
        return $true
    } catch {
        Write-DebugLog "Test-OllamaListening: not reachable at $OllamaHost ($($_.Exception.Message))"
        return $false
    }
}


function Start-OllamaServer {
    if (Test-OllamaListening) { return }
    Write-Json -Level info -Message "Starting ollama serve detached at $OllamaHost"
    $ollamaCmd = Get-Command ollama -ErrorAction Stop
    $hostPort = $OllamaHost -replace '^https?://', ''
    [Environment]::SetEnvironmentVariable('OLLAMA_HOST', $hostPort, 'Process')
    Write-DebugLog "Start-OllamaServer: launching '$($ollamaCmd.Source) serve' (OLLAMA_HOST=$hostPort)"
    Start-Process -FilePath $ollamaCmd.Source -ArgumentList 'serve' -WindowStyle Hidden | Out-Null
    $deadline = (Get-Date).AddSeconds(60)
    while ((Get-Date) -lt $deadline) {
        if (Test-OllamaListening) {
            Write-DebugLog "Start-OllamaServer: ready at $OllamaHost"
            return
        }
        Start-Sleep -Seconds 2
    }
    throw "ollama did not become ready at $OllamaHost within 60 seconds. Run 'ollama serve' manually to diagnose."
}

function Test-OllamaModelPresent {
    try {
        $tags = Invoke-RestMethod -Uri ("$OllamaHost/api/tags") -Method Get -TimeoutSec 5
        if ($null -eq $tags -or -not (Get-Member -InputObject $tags -Name 'models' -MemberType NoteProperty)) {
            Write-DebugLog "Test-OllamaModelPresent: no 'models' in /api/tags response"
            return $false
        }
        $present = [bool]($tags.models | Where-Object { $_.name -eq $Model })
        Write-DebugLog "Test-OllamaModelPresent: model '$Model' present=$present (catalog size=$($tags.models.Count))"
        return $present
    } catch {
        Write-DebugLog "Test-OllamaModelPresent: error querying /api/tags ($($_.Exception.Message))"
        return $false
    }
}

function Sync-OllamaModel {
    if (Test-OllamaModelPresent) { return }
    Write-Json -Level info -Message "Pulling ollama model $Model"
    & ollama pull $Model
    if ($LASTEXITCODE -ne 0) {
        throw "ollama pull $Model failed (exit $LASTEXITCODE)"
    }
    Write-DebugLog "Sync-OllamaModel: pulled '$Model' (exit $LASTEXITCODE)"
}

function Assert-RepoLayout {
    Write-DebugLog "Assert-RepoLayout: RepoRoot=$RepoRoot"
    if (-not (Test-Path -LiteralPath $RepoRoot)) {
        throw "Repo root not found: $RepoRoot"
    }
    $trainPy = Join-Path $RepoRoot 'train.py'
    if (-not (Test-Path -LiteralPath $trainPy)) {
        throw "train.py not found at $trainPy"
    }
    $venv = Join-Path $RepoRoot '.venv'
    Write-DebugLog "Assert-RepoLayout: train.py=$trainPy venv=$venv venvExists=$([bool](Test-Path -LiteralPath $venv))"
    if (-not (Test-Path -LiteralPath $venv)) {
        Write-Json -Level info -Message "Project virtualenv missing; running 'uv sync'"
        Push-Location $RepoRoot
        try {
            & uv sync
            if ($LASTEXITCODE -ne 0) {
                throw "uv sync failed (exit $LASTEXITCODE)"
            }
            Write-DebugLog "Assert-RepoLayout: 'uv sync' completed exit=$LASTEXITCODE"
        } finally {
            Pop-Location
        }
    }
}

function Invoke-Preflight {
    Write-DebugLog "Invoke-Preflight: begin (Provider=$Provider Model=$Model LogDir=$LogDir)"
    Initialize-LauncherStorage
    Write-DebugLog "Invoke-Preflight: ensuring 'uv' present"
    Install-Tool -Name 'uv' -WingetId 'astral-sh.uv' -PipxPackage 'uv' -PipPackage 'uv'
    Write-DebugLog "Invoke-Preflight: ensuring 'ai-powered' present"
    Install-Tool -Name 'ai-powered' -NpmPackage 'ai-powered'
    Write-DebugLog "Invoke-Preflight: asserting repo layout"
    Assert-RepoLayout
    if ($Provider -eq 'ollama') {
        Write-DebugLog "Invoke-Preflight: ensuring 'ollama' present"
        Install-Tool -Name 'ollama' -WingetId 'Ollama.Ollama'
        Write-DebugLog "Invoke-Preflight: starting/verifying ollama server"
        Start-OllamaServer
        Write-DebugLog "Invoke-Preflight: ensuring model '$Model' is present"
        Sync-OllamaModel
    }
    Write-DebugLog "Invoke-Preflight: complete"
}

function Get-VersionToken {
    param(
        [Parameter(Mandatory)][string]$Text,
        [Parameter(Mandatory)][string]$Source
    )
    $match = [regex]::Match($Text, '(?<!\d)(?<version>\d+(?:\.\d+){1,3})(?:-[0-9A-Za-z.-]+)?')
    if (-not $match.Success) {
        throw "Unable to determine $Source version from output: $Text"
    }
    return $match.Groups['version'].Value
}

function ConvertTo-VersionObject {
    param([Parameter(Mandatory)][string]$Version)
    try {
        return [version]$Version
    } catch {
        throw "Invalid semantic version '$Version'."
    }
}

function Get-ToolVersion {
    param([Parameter(Mandatory)][string]$Name)
    if (-not (Test-CommandOnPath $Name)) {
        throw "$Name is required but could not be found on PATH."
    }
    $cmd = Get-Command $Name -ErrorAction Stop
    $output = & $cmd.Source --version 2>&1 | Out-String
    return Get-VersionToken -Text $output.Trim() -Source $Name
}

function Get-CompatibleVersionFromList {
    param(
        [Parameter(Mandatory)][version]$CurrentVersion,
        [Parameter(Mandatory)][string[]]$Candidates
    )
    $compatible = foreach ($candidate in $Candidates) {
        if ([string]::IsNullOrWhiteSpace($candidate)) { continue }
        $versionText = $null
        try {
            $versionText = Get-VersionToken -Text $candidate.Trim() -Source 'candidate'
        } catch {
            continue
        }
        $version = ConvertTo-VersionObject -Version $versionText
        if ($version.Major -eq $CurrentVersion.Major -and $version.Minor -eq $CurrentVersion.Minor) {
            [pscustomobject]@{
                Text  = $version.ToString()
                Value = $version
            }
        }
    }
    if (-not $compatible) { return $null }
    return ($compatible | Sort-Object Value -Descending | Select-Object -First 1).Text
}

function Get-UvReleaseVersions {
    $headers = @{ 'User-Agent' = 'autoresearch-win-rtx-scheduled' }
    $releases = Invoke-RestMethod -Uri 'https://api.github.com/repos/astral-sh/uv/releases?per_page=100' -Headers $headers
    $versions = @()
    foreach ($release in $releases) {
        if ($release.draft -or $release.prerelease) { continue }
        if ([string]::IsNullOrWhiteSpace($release.tag_name)) { continue }
        $versions += $release.tag_name
    }
    return $versions
}

function Get-UvCompatibleTargetVersion {
    $current = ConvertTo-VersionObject -Version (Get-ToolVersion -Name 'uv')
    $target = Get-CompatibleVersionFromList -CurrentVersion $current -Candidates (Get-UvReleaseVersions)
    if ($null -eq $target) { return $current.ToString() }
    return $target
}

function Get-WingetPackageVersions {
    $output = & winget show --id Ollama.Ollama --versions --accept-source-agreements 2>&1 | Out-String
    if ($LASTEXITCODE -ne 0) {
        throw "winget show --id Ollama.Ollama --versions failed (exit $LASTEXITCODE)"
    }
    $versions = @()
    foreach ($line in ($output -split "\r?\n")) {
        $trimmed = $line.Trim()
        if ($trimmed -match '^\d+(?:\.\d+){1,3}$') {
            $versions += $trimmed
        }
    }
    return $versions
}

function Get-OllamaCompatibleTargetVersion {
    $current = ConvertTo-VersionObject -Version (Get-ToolVersion -Name 'ollama')
    $target = Get-CompatibleVersionFromList -CurrentVersion $current -Candidates (Get-WingetPackageVersions)
    if ($null -eq $target) { return $current.ToString() }
    return $target
}

function Get-NpmGlobalPackageVersion {
    param([Parameter(Mandatory)][string]$PackageName)
    if (-not (Test-CommandOnPath 'npm')) {
        throw 'npm is required but could not be found on PATH.'
    }
    $json = & npm list -g $PackageName --depth=0 --json 2>$null | Out-String
    if ([string]::IsNullOrWhiteSpace($json)) {
        throw "Unable to determine installed npm package version for '$PackageName'."
    }
    $parsed = $json | ConvertFrom-Json
    $dependencies = $parsed.dependencies
    if ($null -eq $dependencies) {
        throw "Unable to determine installed npm package version for '$PackageName'."
    }
    $entry = $dependencies.PSObject.Properties[$PackageName]
    if ($null -eq $entry -or $null -eq $entry.Value -or [string]::IsNullOrWhiteSpace($entry.Value.version)) {
        throw "Unable to determine installed npm package version for '$PackageName'."
    }
    return $entry.Value.version
}

function Get-PinnedAiPoweredVersion {
    $lockPath = Join-Path $RepoRoot 'package-lock.json'
    if (-not (Test-Path -LiteralPath $lockPath)) {
        throw "package-lock.json not found at $lockPath"
    }
    $text = Get-Content -LiteralPath $lockPath -Raw
    $match = [regex]::Match($text, '"node_modules/ai-powered"\s*:\s*\{\s*"version"\s*:\s*"(?<version>[^"]+)"', [System.Text.RegularExpressions.RegexOptions]::Singleline)
    if (-not $match.Success) {
        throw "Unable to determine pinned ai-powered version from $lockPath"
    }
    return $match.Groups['version'].Value
}

function Invoke-UvSelfUpdate {
    param([Parameter(Mandatory)][string]$TargetVersion)
    Write-DebugLog "Invoke-UvSelfUpdate: target=$TargetVersion"
    & uv self update $TargetVersion
    if ($LASTEXITCODE -ne 0) {
        throw "uv self update $TargetVersion failed (exit $LASTEXITCODE)"
    }
}

function Test-UvSmoke {
    param([Parameter(Mandatory)][string]$ExpectedVersion)
    $actual = Get-ToolVersion -Name 'uv'
    if ($actual -ne $ExpectedVersion) {
        throw "uv smoke validation found version $actual, expected $ExpectedVersion"
    }
    & uv run --help 2>&1 | Out-Null
    if ($LASTEXITCODE -ne 0) {
        throw "uv run --help failed (exit $LASTEXITCODE)"
    }
    return $actual
}

function Invoke-OllamaUpgrade {
    param([Parameter(Mandatory)][string]$TargetVersion)
    Write-DebugLog "Invoke-OllamaUpgrade: target=$TargetVersion"
    $ok = Invoke-Winget @('upgrade', '--id', 'Ollama.Ollama', '--version', $TargetVersion,
        '--source', 'winget',
        '--silent', '--accept-package-agreements', '--accept-source-agreements',
        '--disable-interactivity')
    if (-not $ok) {
        throw "winget upgrade --id Ollama.Ollama --version $TargetVersion failed"
    }
}

function Test-OllamaSmoke {
    param([Parameter(Mandatory)][string]$ExpectedVersion)
    $actual = Get-ToolVersion -Name 'ollama'
    if ($actual -ne $ExpectedVersion) {
        throw "ollama smoke validation found version $actual, expected $ExpectedVersion"
    }
    Start-OllamaServer
    return $actual
}

function Invoke-AiPoweredInstall {
    param([Parameter(Mandatory)][string]$TargetVersion)
    Write-DebugLog "Invoke-AiPoweredInstall: target=$TargetVersion"
    & npm install -g "ai-powered@$TargetVersion" 2>&1 | Out-Null
    if ($LASTEXITCODE -ne 0) {
        throw "npm install -g ai-powered@$TargetVersion failed (exit $LASTEXITCODE)"
    }
}

function Test-AiPoweredSmoke {
    param([Parameter(Mandatory)][string]$ExpectedVersion)
    $actual = Get-NpmGlobalPackageVersion -PackageName 'ai-powered'
    if ($actual -ne $ExpectedVersion) {
        throw "ai-powered smoke validation found version $actual, expected $ExpectedVersion"
    }
    & ai-powered text --mock --quiet 'launcher update smoke' 2>&1 | Out-Null
    if ($LASTEXITCODE -ne 0) {
        throw "ai-powered text --mock smoke failed (exit $LASTEXITCODE)"
    }
    return $actual
}

function Invoke-CompatibilityCheckedUpdateStep {
    param(
        [Parameter(Mandatory)][string]$ToolName,
        [Parameter(Mandatory)][string]$CurrentVersion,
        [Parameter(Mandatory)][string]$TargetVersion,
        [Parameter(Mandatory)][scriptblock]$InstallAction,
        [Parameter(Mandatory)][scriptblock]$SmokeAction,
        [Parameter(Mandatory)][scriptblock]$RollbackAction
    )

    $currentInfo = ConvertTo-VersionObject -Version $CurrentVersion
    $changed = ($CurrentVersion -ne $TargetVersion)
    $actionText = if ($changed) { "updating to $TargetVersion" } else { "already at compatible version $TargetVersion" }
    Write-Json -Level info -Message "$ToolName $actionText" -Extra @{
        tool = $ToolName
        before = $CurrentVersion
        target = $TargetVersion
        compatibilityLine = "$($currentInfo.Major).$($currentInfo.Minor).x"
    }

    try {
        if ($changed) {
            & $InstallAction $TargetVersion $CurrentVersion
            Update-SessionPath
        }
        $afterVersion = & $SmokeAction $TargetVersion $CurrentVersion
        if ([string]::IsNullOrWhiteSpace($afterVersion)) {
            $afterVersion = $TargetVersion
        }
        if ($afterVersion -ne $TargetVersion) {
            throw "$ToolName smoke validation reported version $afterVersion, expected $TargetVersion"
        }
        $result = [pscustomobject]@{
            tool = $ToolName
            before = $CurrentVersion
            target = $TargetVersion
            after = $afterVersion
            updated = $changed
            rolledBack = $false
        }
        Write-Json -Level info -Message "$ToolName update step validated" -Extra @{
            tool = $ToolName
            before = $CurrentVersion
            target = $TargetVersion
            after = $afterVersion
            updated = $changed
            rolledBack = $false
        }
        return $result
    } catch {
        if ($changed) {
            Write-Json -Level warn -Message "$ToolName update failed; rolling back to $CurrentVersion" -Extra @{
                tool = $ToolName
                before = $CurrentVersion
                target = $TargetVersion
                error = $_.Exception.Message
            }
            try {
                & $RollbackAction $CurrentVersion $TargetVersion
                Update-SessionPath
                $rolledBackVersion = & $SmokeAction $CurrentVersion $CurrentVersion
                if ([string]::IsNullOrWhiteSpace($rolledBackVersion)) {
                    $rolledBackVersion = $CurrentVersion
                }
                if ($rolledBackVersion -ne $CurrentVersion) {
                    throw "$ToolName rollback smoke validation reported version $rolledBackVersion, expected $CurrentVersion"
                }
                Write-Json -Level warn -Message "$ToolName rolled back to $CurrentVersion after failed update" -Extra @{
                    tool = $ToolName
                    before = $CurrentVersion
                    target = $TargetVersion
                    after = $rolledBackVersion
                    rolledBack = $true
                }
            } catch {
                throw "$ToolName update to $TargetVersion failed and rollback to $CurrentVersion was not clean: $($_.Exception.Message)"
            }
        }
        throw
    }
}

function Invoke-UvUpdate {
    $current = Get-ToolVersion -Name 'uv'
    $target = Get-UvCompatibleTargetVersion
    return Invoke-CompatibilityCheckedUpdateStep -ToolName 'uv' -CurrentVersion $current -TargetVersion $target `
        -InstallAction {
            param([string]$TargetVersion, [string]$CurrentVersion)
            Invoke-UvSelfUpdate -TargetVersion $TargetVersion
        } `
        -SmokeAction {
            param([string]$TargetVersion, [string]$CurrentVersion)
            Test-UvSmoke -ExpectedVersion $TargetVersion
        } `
        -RollbackAction {
            param([string]$TargetVersion, [string]$CurrentVersion)
            Invoke-UvSelfUpdate -TargetVersion $CurrentVersion
        }
}

function Invoke-OllamaUpdate {
    $current = Get-ToolVersion -Name 'ollama'
    $target = Get-OllamaCompatibleTargetVersion
    return Invoke-CompatibilityCheckedUpdateStep -ToolName 'ollama' -CurrentVersion $current -TargetVersion $target `
        -InstallAction {
            param([string]$TargetVersion, [string]$CurrentVersion)
            Invoke-OllamaUpgrade -TargetVersion $TargetVersion
        } `
        -SmokeAction {
            param([string]$TargetVersion, [string]$CurrentVersion)
            Test-OllamaSmoke -ExpectedVersion $TargetVersion
        } `
        -RollbackAction {
            param([string]$TargetVersion, [string]$CurrentVersion)
            Invoke-OllamaUpgrade -TargetVersion $CurrentVersion
        }
}

function Invoke-AiPoweredUpdate {
    $current = Get-NpmGlobalPackageVersion -PackageName 'ai-powered'
    $target = Get-PinnedAiPoweredVersion
    return Invoke-CompatibilityCheckedUpdateStep -ToolName 'ai-powered' -CurrentVersion $current -TargetVersion $target `
        -InstallAction {
            param([string]$TargetVersion, [string]$CurrentVersion)
            Invoke-AiPoweredInstall -TargetVersion $TargetVersion
        } `
        -SmokeAction {
            param([string]$TargetVersion, [string]$CurrentVersion)
            Test-AiPoweredSmoke -ExpectedVersion $TargetVersion
        } `
        -RollbackAction {
            param([string]$TargetVersion, [string]$CurrentVersion)
            Invoke-AiPoweredInstall -TargetVersion $CurrentVersion
        }
}

function Invoke-Update {
    $results = @()

    Write-Json -Level info -Message 'Updating uv on its current compatibility line'
    $results += Invoke-UvUpdate

    if ($Provider -eq 'ollama') {
        Write-Json -Level info -Message 'Updating Ollama on its current compatibility line'
        $results += Invoke-OllamaUpdate
    } else {
        $results += [pscustomobject]@{
            tool = 'ollama'
            before = $null
            target = $null
            after = $null
            updated = $false
            rolledBack = $false
            skipped = $true
            reason = "Provider '$Provider' does not use Ollama"
        }
        Write-Json -Level info -Message "Skipping Ollama update because provider '$Provider' does not use Ollama" -Extra @{
            tool = 'ollama'
            provider = $Provider
        }
    }

    Write-Json -Level info -Message 'Updating ai-powered to the pinned package-lock version'
    $results += Invoke-AiPoweredUpdate

    if ($Provider -eq 'ollama') {
        Start-OllamaServer
        Write-Json -Level info -Message "Re-pulling model $Model"
        Sync-OllamaModel
    }

    $summary = ($results | ForEach-Object {
        if ($_.PSObject.Properties.Match('skipped').Count -gt 0 -and $_.skipped) {
            "ollama skipped ($($_.reason))"
        } elseif ($_.updated) {
            "$($_.tool) $($_.before) -> $($_.after)"
        } else {
            "$($_.tool) left at $($_.after)"
        }
    }) -join '; '
    Write-Json -Level info -Message "Update summary: $summary" -Extra @{
        summary = $summary
        steps = $results
    }
    return [pscustomobject]@{ Summary = $summary; Steps = $results }
}

function Add-RunLogReason {
    param(
        [Parameter(Mandatory)]$Entry,
        [Parameter(Mandatory)][string]$Property,
        [Parameter(Mandatory)][string]$Reason
    )
    $current = @($Entry.$Property)
    if ($current -notcontains $Reason) {
        $Entry.$Property = @($current + $Reason)
    }
}

function Get-RunLogMetadata {
    param([Parameter(Mandatory)][System.IO.FileInfo]$FileInfo)
    $exitCode = $null
    try {
        foreach ($line in Get-Content -LiteralPath $FileInfo.FullName -Encoding UTF8 -ErrorAction Stop) {
            if ([string]::IsNullOrWhiteSpace($line)) { continue }
            try {
                $record = $line | ConvertFrom-Json -ErrorAction Stop
            } catch {
                continue
            }
            if ($record.PSObject.Properties['msg'] -and $record.msg -eq 'Workload finished' -and
                $record.PSObject.Properties['exitCode']) {
                $exitCode = [int]$record.exitCode
            }
        }
    } catch {
        # Missing or partial logs should be treated as failures so the
        # diagnostic evidence stays available for triage.
    }
    $outcome = if ($null -eq $exitCode -or $exitCode -ne 0) { 'failure' } else { 'success' }
    return [pscustomobject]@{
        Name             = $FileInfo.Name
        FullName         = $FileInfo.FullName
        LastWriteTimeUtc = $FileInfo.LastWriteTimeUtc
        ExitCode         = $exitCode
        Outcome          = $outcome
    }
}

function Get-RunLogRetentionPlan {
    param(
        [string]$LogDir = $Script:LogDir,
        [int]$LogRetentionCount = $Script:LogRetentionCount,
        [int]$LogRetentionDays = $Script:LogRetentionDays
    )
    $cutoffUtc = (Get-Date).ToUniversalTime().AddDays(-$LogRetentionDays)
    $files = @()
    if (Test-Path -LiteralPath $LogDir) {
        $files = Get-ChildItem -LiteralPath $LogDir -Filter 'autoresearch-run-*.jsonl' -File -ErrorAction SilentlyContinue |
            Sort-Object `
                @{ Expression = 'LastWriteTimeUtc'; Descending = $true }, `
                @{ Expression = 'Name'; Descending = $true }
    }

    $entries = foreach ($file in @($files)) {
        $meta = Get-RunLogMetadata -FileInfo $file
        [pscustomobject]@{
            Name             = $meta.Name
            Path             = $meta.FullName
            LastWriteTimeUtc = $meta.LastWriteTimeUtc
            ExitCode         = $meta.ExitCode
            Outcome          = $meta.Outcome
            KeepReasons      = @()
            DeleteReasons    = @()
        }
    }

    if (-not $entries) {
        return [pscustomobject]@{
            LogDir         = $LogDir
            CutoffUtc      = $cutoffUtc
            RetentionCount = $LogRetentionCount
            RetentionDays  = $LogRetentionDays
            Entries        = @()
            Kept           = @()
            Pruned         = @()
            LatestSuccess  = $null
            LatestFailure  = $null
        }
    }

    $recentEntries = @($entries | Where-Object { $_.LastWriteTimeUtc -ge $cutoffUtc })
    $olderEntries = @($entries | Where-Object { $_.LastWriteTimeUtc -lt $cutoffUtc })
    $olderKept = @($olderEntries | Select-Object -First $LogRetentionCount)
    $latestSuccess = $entries | Where-Object { $_.Outcome -eq 'success' } | Select-Object -First 1
    $latestFailure = $entries | Where-Object { $_.Outcome -eq 'failure' } | Select-Object -First 1

    foreach ($entry in $recentEntries) {
        Add-RunLogReason -Entry $entry -Property 'KeepReasons' -Reason 'within-age-window'
    }
    foreach ($entry in $olderKept) {
        Add-RunLogReason -Entry $entry -Property 'KeepReasons' -Reason 'within-old-log-cap'
    }
    if ($latestSuccess) {
        Add-RunLogReason -Entry $latestSuccess -Property 'KeepReasons' -Reason 'latest-success'
    }
    if ($latestFailure) {
        Add-RunLogReason -Entry $latestFailure -Property 'KeepReasons' -Reason 'latest-failure'
    }

    foreach ($entry in $entries) {
        if (@($entry.KeepReasons).Count -eq 0) {
            Add-RunLogReason -Entry $entry -Property 'DeleteReasons' -Reason 'older-than-age-window'
            Add-RunLogReason -Entry $entry -Property 'DeleteReasons' -Reason 'beyond-old-log-cap'
        }
    }

    return [pscustomobject]@{
        LogDir         = $LogDir
        CutoffUtc      = $cutoffUtc
        RetentionCount = $LogRetentionCount
        RetentionDays  = $LogRetentionDays
        Entries        = @($entries)
        Kept           = @($entries | Where-Object { @($_.KeepReasons).Count -gt 0 })
        Pruned         = @($entries | Where-Object { @($_.KeepReasons).Count -eq 0 })
        LatestSuccess  = $latestSuccess
        LatestFailure  = $latestFailure
    }
}

function Limit-RunLogs {
    param(
        [string]$LogDir = $Script:LogDir,
        [int]$LogRetentionCount = $Script:LogRetentionCount,
        [int]$LogRetentionDays = $Script:LogRetentionDays
    )
    $plan = Get-RunLogRetentionPlan -LogDir $LogDir -LogRetentionCount $LogRetentionCount -LogRetentionDays $LogRetentionDays
    if (-not $plan.Pruned -or $plan.Pruned.Count -eq 0) { return $plan }

    # Capture the pruning plan before deleting anything. This preserves the
    # postmortem record even if a delete attempt removes the only per-run copy
    # of an incident's evidence. A write failure must stop pruning.
    $plannedDeletedSummary = @($plan.Pruned | ForEach-Object {
        [pscustomobject]@{
            name    = $_.Name
            reasons = @($_.DeleteReasons)
        }
    })
    $plannedCount = @($plan.Pruned).Count
    $plannedSummary = [pscustomobject]@{
        phase              = 'planned'
        eligibleCount      = $plannedCount
        plannedDeleteCount = $plannedCount
        deletedCount       = 0
        failedCount        = 0
        retentionCount     = $LogRetentionCount
        retentionDays      = $LogRetentionDays
        cutoffUtc          = $plan.CutoffUtc.ToString('o')
        latestSuccess      = if ($plan.LatestSuccess) { $plan.LatestSuccess.Name } else { $null }
        latestFailure      = if ($plan.LatestFailure) { $plan.LatestFailure.Name } else { $null }
        planned            = $plannedDeletedSummary
        deleted            = @()
        failed             = @()
    }
    $plannedSummaryMessage = "Run log pruning reviewed $($plan.Entries.Count) file(s); scheduled $plannedCount for deletion."
    if ($plan.LatestSuccess -or $plan.LatestFailure) {
        $anchorBits = @()
        if ($plan.LatestSuccess) { $anchorBits += "latest success=$($plan.LatestSuccess.Name)" }
        if ($plan.LatestFailure) { $anchorBits += "latest failure=$($plan.LatestFailure.Name)" }
        $plannedSummaryMessage += " Anchors kept: $($anchorBits -join '; ')."
    }
    try {
        Write-Json -Level info -Message $plannedSummaryMessage -Extra @{
            pruning = $plannedSummary
        }
    } catch {
        throw "Run log pruning plan could not be recorded before deletion: $($_.Exception.Message)"
    }

    $deleted = New-Object System.Collections.Generic.List[object]
    $failed = New-Object System.Collections.Generic.List[object]

    foreach ($entry in $plan.Pruned) {
        try {
            Remove-Item -LiteralPath $entry.Path -Force -ErrorAction Stop
            $deleted.Add($entry) | Out-Null
        } catch {
            $failed.Add([pscustomobject]@{
                Name    = $entry.Name
                Path    = $entry.Path
                Reasons = @($entry.DeleteReasons)
                Error   = $_.Exception.Message
            }) | Out-Null
        }
    }

    $deletedSummary = @()
    foreach ($item in $deleted) {
        $deletedSummary += [pscustomobject]@{
            name    = $item.Name
            reasons = @($item.DeleteReasons)
        }
    }

    $failedSummary = @()
    foreach ($item in $failed) {
        $failedSummary += $item
    }

    $summary = [pscustomobject]@{
        phase          = 'completed'
        eligibleCount  = $plan.Pruned.Count
        plannedDeleteCount = $plannedCount
        deletedCount   = $deleted.Count
        failedCount    = $failed.Count
        retentionCount = $LogRetentionCount
        retentionDays  = $LogRetentionDays
        cutoffUtc      = $plan.CutoffUtc.ToString('o')
        latestSuccess  = if ($plan.LatestSuccess) { $plan.LatestSuccess.Name } else { $null }
        latestFailure  = if ($plan.LatestFailure) { $plan.LatestFailure.Name } else { $null }
        planned        = $plannedDeletedSummary
        deleted        = $deletedSummary
        failed         = $failedSummary
    }

    $summaryLevel = if ($failed.Count -gt 0) { 'warn' } else { 'info' }
    $summaryMessage = "Run log pruning reviewed $($plan.Entries.Count) file(s); deleted $($deleted.Count) and failed to delete $($failed.Count)."
    if ($plan.LatestSuccess -or $plan.LatestFailure) {
        $anchorBits = @()
        if ($plan.LatestSuccess) { $anchorBits += "latest success=$($plan.LatestSuccess.Name)" }
        if ($plan.LatestFailure) { $anchorBits += "latest failure=$($plan.LatestFailure.Name)" }
        $summaryMessage += " Anchors kept: $($anchorBits -join '; ')."
    }

    try {
        Write-Json -Level $summaryLevel -Message $summaryMessage -Extra @{
            pruning = $summary
        }
    } catch {
        Write-Host "[$summaryLevel] $summaryMessage"
    }

    return [pscustomobject]@{
        Plan    = $plan
        Deleted = $deletedSummary
        Failed  = $failedSummary
        Summary = $summary
    }
}

function Get-ProviderApiKeyEnvironmentName {
    param([Parameter(Mandatory)][string]$ProviderName)

    switch ($ProviderName) {
        'openai'    { return 'OPENAI_API_KEY' }
        'anthropic' { return 'ANTHROPIC_API_KEY' }
        'azure'     { return 'AZURE_OPENAI_API_KEY' }
        default     { return $null }
    }
}

function Get-CurrentWindowsUserSid {
    $identity = [System.Security.Principal.WindowsIdentity]::GetCurrent()
    if ($null -eq $identity -or $null -eq $identity.User) {
        throw 'The current Windows user SID could not be identified.'
    }
    return $identity.User.Value
}

function Get-ScheduledCredentialTarget {
    param([Parameter(Mandatory)][ValidateSet('openai', 'anthropic', 'azure')][string]$ProviderName)
    return '{0}/{1}' -f $Script:ScheduledCredentialTargetPrefix, $ProviderName.ToLowerInvariant()
}

function Read-WindowsGenericCredential {
    param([Parameter(Mandatory)][string]$Target)

    if (-not ('Autoresearch.Security.WindowsCredentialManager' -as [type])) {
        Add-Type -TypeDefinition @"
using System;
using System.ComponentModel;
using System.Runtime.InteropServices;

namespace Autoresearch.Security {
    public sealed class WindowsGenericCredential {
        public string Target { get; set; }
        public string UserName { get; set; }
        public string Secret { get; set; }
        public uint Persistence { get; set; }
    }

    public static class WindowsCredentialManager {
        [StructLayout(LayoutKind.Sequential, CharSet = CharSet.Unicode)]
        private struct NativeCredential {
            public uint Flags;
            public uint Type;
            public IntPtr TargetName;
            public IntPtr Comment;
            public long LastWritten;
            public uint CredentialBlobSize;
            public IntPtr CredentialBlob;
            public uint Persistence;
            public uint AttributeCount;
            public IntPtr Attributes;
            public IntPtr TargetAlias;
            public IntPtr UserName;
        }

        [DllImport("Advapi32.dll", EntryPoint = "CredReadW", CharSet = CharSet.Unicode, SetLastError = true)]
        private static extern bool CredRead(string targetName, uint type, uint flags, out IntPtr credential);

        [DllImport("Advapi32.dll", EntryPoint = "CredFree")]
        private static extern void CredFree(IntPtr credential);

        public static WindowsGenericCredential ReadGeneric(string targetName) {
            IntPtr buffer = IntPtr.Zero;
            if (!CredRead(targetName, 1, 0, out buffer)) {
                int error = Marshal.GetLastWin32Error();
                if (error == 1168) return null;
                throw new Win32Exception(error);
            }

            try {
                NativeCredential credential = (NativeCredential)Marshal.PtrToStructure(buffer, typeof(NativeCredential));
                if (credential.CredentialBlobSize > 65536 || (credential.CredentialBlobSize % 2) != 0) {
                    throw new InvalidOperationException("The stored credential has an unsupported size.");
                }

                string secret = credential.CredentialBlobSize == 0
                    ? String.Empty
                    : Marshal.PtrToStringUni(credential.CredentialBlob, (int)(credential.CredentialBlobSize / 2));
                return new WindowsGenericCredential {
                    Target = credential.TargetName == IntPtr.Zero ? null : Marshal.PtrToStringUni(credential.TargetName),
                    UserName = credential.UserName == IntPtr.Zero ? null : Marshal.PtrToStringUni(credential.UserName),
                    Secret = secret == null ? null : secret.TrimEnd('\0'),
                    Persistence = credential.Persistence
                };
            }
            finally {
                if (buffer != IntPtr.Zero) {
                    try {
                        NativeCredential credential = (NativeCredential)Marshal.PtrToStructure(buffer, typeof(NativeCredential));
                        if (credential.CredentialBlob != IntPtr.Zero && credential.CredentialBlobSize > 0 && credential.CredentialBlobSize <= 65536) {
                            Marshal.Copy(new byte[(int)credential.CredentialBlobSize], 0, credential.CredentialBlob, (int)credential.CredentialBlobSize);
                        }
                    }
                    catch { }
                    CredFree(buffer);
                }
            }
        }
    }
}
"@
    }

    try {
        return [Autoresearch.Security.WindowsCredentialManager]::ReadGeneric($Target)
    } catch {
        throw 'Windows Credential Manager could not read the current user credential. Sign in to the task account and verify its Windows Credentials entry.'
    }
}

function Get-ScheduledCredentialSetupGuidance {
    param(
        [Parameter(Mandatory)][ValidateSet('openai', 'anthropic', 'azure')][string]$ProviderName,
        [Parameter(Mandatory)][string]$PrincipalSid
    )

    $target = Get-ScheduledCredentialTarget -ProviderName $ProviderName
    return @"
Scheduled $ProviderName runs require a persistent Windows Credential Manager entry for the task account. The GUI key is memory-only and cannot be used by a later scheduled run.
1. Open Control Panel > Credential Manager > Windows Credentials > Add a generic credential.
2. Set Internet or network address to: $target
3. Set User name to this Windows SID: $PrincipalSid (run 'whoami /user' to confirm).
4. Enter the provider key in the Password field and save it with persistent local-machine or enterprise scope.
5. Select Interactive or IdleOnly for the scheduled task, then retry registration.
Do not put the key in task arguments, defaults, or scripts.
"@.Trim()
}

function Get-ScheduledProviderCredential {
    param(
        [Parameter(Mandatory)][ValidateSet('ollama', 'openai', 'anthropic', 'azure')][string]$ProviderName,
        [Parameter(Mandatory)][ValidateSet('Interactive', 'IdleOnly', 'Unattended')][string]$SchedulerPolicy
    )

    if ($ProviderName -eq 'ollama') { return $null }
    if ($SchedulerPolicy -eq 'Unattended') {
        throw 'Cloud-provider tasks cannot use the Unattended S4U policy because S4U has no network access to the provider. Select Interactive or IdleOnly and retry.'
    }

    $principalSid = Get-CurrentWindowsUserSid
    $target = Get-ScheduledCredentialTarget -ProviderName $ProviderName
    try {
        $storedCredential = Read-WindowsGenericCredential -Target $target
    } catch {
        $guidance = Get-ScheduledCredentialSetupGuidance -ProviderName $ProviderName -PrincipalSid $principalSid
        throw "The scheduled $ProviderName credential could not be read. $guidance"
    }

    $isValid = $null -ne $storedCredential -and
        [string]::Equals([string]$storedCredential.Target, $target, [System.StringComparison]::OrdinalIgnoreCase) -and
        [string]::Equals([string]$storedCredential.UserName, $principalSid, [System.StringComparison]::OrdinalIgnoreCase) -and
        -not [string]::IsNullOrWhiteSpace([string]$storedCredential.Secret) -and
        [int]$storedCredential.Persistence -in @(2, 3)
    if (-not $isValid) {
        if ($null -ne $storedCredential -and $storedCredential.PSObject.Properties['Secret']) {
            $storedCredential.Secret = $null
        }
        $guidance = Get-ScheduledCredentialSetupGuidance -ProviderName $ProviderName -PrincipalSid $principalSid
        throw "No matching persistent $ProviderName credential is available for Windows SID '$principalSid'. $guidance"
    }

    $secret = [string]$storedCredential.Secret
    $securePassword = $null
    try {
        $securePassword = [System.Security.SecureString]::new()
        foreach ($character in $secret.ToCharArray()) {
            $securePassword.AppendChar($character)
        }
        $securePassword.MakeReadOnly()
    } catch {
        if ($null -ne $securePassword) { $securePassword.Dispose() }
        throw 'The scheduled credential could not be held in protected memory.'
    } finally {
        $secret = $null
        $storedCredential.Secret = $null
    }
    return [pscustomobject]@{
        Target = $target
        PrincipalSid = $principalSid
        Persistence = [int]$storedCredential.Persistence
        Credential = [System.Management.Automation.PSCredential]::new($principalSid, $securePassword)
    }
}

function Assert-ScheduledProviderCredentialAvailable {
    param(
        [Parameter(Mandatory)][ValidateSet('ollama', 'openai', 'anthropic', 'azure')][string]$ProviderName,
        [Parameter(Mandatory)][ValidateSet('Interactive', 'IdleOnly', 'Unattended')][string]$SchedulerPolicy
    )

    $credential = $null
    try {
        $credential = Get-ScheduledProviderCredential -ProviderName $ProviderName -SchedulerPolicy $SchedulerPolicy
    } finally {
        if ($null -ne $credential -and $null -ne $credential.Credential) {
            $credential.Credential.Password.Dispose()
            $credential.Credential = $null
        }
    }
}

function Clear-ProviderApiKeyEnvironment {
    $apiKeyNames = @('OPENAI_API_KEY', 'ANTHROPIC_API_KEY', 'AZURE_OPENAI_API_KEY')
    foreach ($name in $apiKeyNames) {
        [Environment]::SetEnvironmentVariable($name, $null, 'Process')
    }

    foreach ($name in $apiKeyNames) {
        if (-not [string]::IsNullOrEmpty([Environment]::GetEnvironmentVariable($name, 'Process'))) {
            throw 'Provider API-key environment cleanup failed; refusing to launch a child process.'
        }
    }
}

function Set-WorkloadEnvironment {
    $apiKeyName = Get-ProviderApiKeyEnvironmentName -ProviderName $Provider
    $configuredApiKey = $null
    if ($apiKeyName) {
        if (-not [string]::IsNullOrWhiteSpace($ApiKey)) {
            $configuredApiKey = $ApiKey
        } else {
            $configuredApiKey = [Environment]::GetEnvironmentVariable($apiKeyName, 'Process')
        }
    }
    $script:ProviderApiKeyForAi = $configuredApiKey
    $script:ApiKey = $null
    Clear-ProviderApiKeyEnvironment

    [Environment]::SetEnvironmentVariable('OLLAMA_HOST', $OllamaHost, 'Process')
    [Environment]::SetEnvironmentVariable('AI_POWERED_MODEL', $Model, 'Process')
    [Environment]::SetEnvironmentVariable('AI_MODEL', $Model, 'Process')
    $apProvider = switch ($Provider) { 'ollama' { 'custom' } default { $Provider } }
    [Environment]::SetEnvironmentVariable('AI_PROVIDER', $apProvider, 'Process')
    if ($Provider -eq 'azure') {
        if ($AzureEndpoint) { [Environment]::SetEnvironmentVariable('AZURE_OPENAI_ENDPOINT', $AzureEndpoint, 'Process') }
        if ($AzureDeployment) { [Environment]::SetEnvironmentVariable('AZURE_OPENAI_DEPLOYMENT', $AzureDeployment, 'Process') }
    }
}

function Get-RunModelIdentityMetadata {
    param(
        [Parameter(Mandatory)][ValidateSet('ollama', 'openai', 'anthropic', 'azure')][string]$ProviderName,
        [Parameter(Mandatory)][ValidateNotNullOrEmpty()][string]$ModelTag,
        [string]$OllamaHost
    )

    $identity = [ordered]@{
        schemaVersion = 1
        status        = 'not-exposed'
        source        = 'launcher-no-immutable-id-source'
        id            = $null
        reason        = 'provider-identity-not-exposed'
    }
    if (-not [string]::Equals($ProviderName, 'ollama', [System.StringComparison]::OrdinalIgnoreCase)) {
        return [pscustomobject]$identity
    }

    $identity.status = 'unavailable'
    $identity.source = 'ollama-api-tags'
    $identity.reason = 'lookup-failed'

    $baseUri = $null
    if (-not [System.Uri]::TryCreate([string]$OllamaHost, [System.UriKind]::Absolute, [ref]$baseUri) -or
        $baseUri.Scheme -notin @('http', 'https') -or
        [string]::IsNullOrWhiteSpace($baseUri.Host)) {
        $identity.reason = 'invalid-endpoint'
        return [pscustomobject]$identity
    }

    if (-not [string]::IsNullOrEmpty($baseUri.UserInfo) -or
        -not [string]::IsNullOrEmpty($baseUri.Query) -or
        -not [string]::IsNullOrEmpty($baseUri.Fragment)) {
        $identity.reason = 'credentialed-endpoint-not-queried'
        return [pscustomobject]$identity
    }
    if ($baseUri.AbsolutePath -notin @('', '/')) {
        $identity.reason = 'custom-base-path-not-queried'
        return [pscustomobject]$identity
    }

    $apiUri = [System.Uri]::new($baseUri.GetLeftPart([System.UriPartial]::Authority).TrimEnd('/') + '/api/tags')
    try {
        $response = Invoke-RestMethod -Uri $apiUri -Method Get -TimeoutSec 5 -ErrorAction Stop
        if ($null -eq $response) {
            $identity.reason = 'metadata-shape-invalid'
            return [pscustomobject]$identity
        }

        $modelsProperty = $response.PSObject.Properties['models']
        if ($null -eq $modelsProperty) {
            $identity.reason = 'metadata-shape-invalid'
            return [pscustomobject]$identity
        }

        $matchingModels = @(
            foreach ($entry in @($modelsProperty.Value)) {
                if ($null -eq $entry) { continue }
                $entryMatches = $false
                foreach ($fieldName in @('name', 'model')) {
                    $candidateProperty = $entry.PSObject.Properties[$fieldName]
                    if ($null -ne $candidateProperty -and
                        [string]::Equals([string]$candidateProperty.Value, $ModelTag, [System.StringComparison]::Ordinal)) {
                        $entryMatches = $true
                        break
                    }
                }
                if ($entryMatches) { $entry }
            }
        )
        if ($matchingModels.Count -eq 0) {
            $identity.reason = 'selected-model-not-listed'
            return [pscustomobject]$identity
        }
        if ($matchingModels.Count -gt 1) {
            $identity.reason = 'ambiguous-model-entry'
            return [pscustomobject]$identity
        }

        $digestProperty = $matchingModels[0].PSObject.Properties['digest']
        $digest = if ($null -ne $digestProperty) { [string]$digestProperty.Value } else { '' }
        if ($digest -notmatch '\A[0-9a-fA-F]{64}\z') {
            $identity.reason = 'digest-not-provided'
            return [pscustomobject]$identity
        }

        $identity.status = 'resolved'
        $identity.id = $digest.ToLowerInvariant()
        $identity.reason = $null
    } catch {
        # Provider errors can contain endpoint details. Keep only a fixed reason code.
        $identity.status = 'unavailable'
        $identity.id = $null
        $identity.reason = 'lookup-failed'
    }

    return [pscustomobject]$identity
}

function Get-RunLogOllamaEndpoint {
    param([string]$OllamaHost)

    $uri = $null
    if (-not [System.Uri]::TryCreate([string]$OllamaHost, [System.UriKind]::Absolute, [ref]$uri) -or
        $uri.Scheme -notin @('http', 'https') -or
        [string]::IsNullOrWhiteSpace($uri.Host)) {
        return 'invalid-endpoint'
    }

    $hostName = $uri.DnsSafeHost
    if ($uri.HostNameType -eq [System.UriHostNameType]::IPv6 -and -not $hostName.StartsWith('[')) {
        $hostName = "[$hostName]"
    }
    $portSuffix = if ($uri.IsDefaultPort) { '' } else { ':' + $uri.Port }
    return '{0}://{1}{2}' -f $uri.Scheme, $hostName, $portSuffix
}

function Write-RunStartMetadata {
    param(
        [Parameter(Mandatory)][ValidateNotNullOrEmpty()][string]$Message,
        [Parameter(Mandatory)][hashtable]$Extra
    )

    $identity = Get-RunModelIdentityMetadata -ProviderName $Provider -ModelTag $Model -OllamaHost $OllamaHost
    $safeExtra = @{}
    $allowedFields = @(
        'repoRoot', 'ollamaHost', 'schedulerPolicy', 'policySummary', 'runLog', 'resultsTsv',
        'maxLoopMinutes', 'maxConsecutiveIterationFailures', 'retryBackoffBaseMilliseconds',
        'retryBackoffMaximumMilliseconds', 'perRunTimeoutMinutes', 'noAiEdit', 'experimentBranch', 'deadline'
    )
    foreach ($field in $allowedFields) {
        if (-not $Extra.ContainsKey($field)) { continue }
        $safeExtra[$field] = if ($field -eq 'ollamaHost') {
            Get-RunLogOllamaEndpoint -OllamaHost ([string]$Extra[$field])
        } else {
            $Extra[$field]
        }
    }
    $safeExtra.provider = $Provider
    $safeExtra.model = $Model
    $safeExtra.modelIdentity = $identity

    Write-Json -Level info -Message $Message -Extra $safeExtra
    if ($identity.status -eq 'unavailable') {
        Write-Json -Level warn `
            -Message 'Ollama model identity was unavailable. Check the configured Ollama service and selected model; the run will continue with the selected tag.' `
            -Extra @{
                provider             = $Provider
                model                = $Model
                modelIdentityStatus  = $identity.status
                modelIdentityReason  = $identity.reason
            }
    }

}

function Invoke-CheckpointRetention {
    param([Parameter(Mandatory)][string]$RepositoryRootPath)

    $trainPath = Join-Path $RepositoryRootPath 'train.py'
    if (-not (Test-Path -LiteralPath $trainPath -PathType Leaf)) {
        Write-Json -Level warn -Message "Checkpoint retention skipped because train.py was not found at '$trainPath'."
        return 1
    }

    $retentionExitCode = 1
    Push-Location $RepositoryRootPath
    try {
        & uv run train.py --cleanup-checkpoints 2>&1 | ForEach-Object {
            if ($_ -is [System.Management.Automation.ErrorRecord]) {
                Write-Json -Level stderr -Message ("Checkpoint retention: " + $_.ToString())
            } else {
                Write-Json -Level info -Message ("Checkpoint retention: " + $_.ToString())
            }
        }
        $retentionExitCode = $LASTEXITCODE
        if ($null -eq $retentionExitCode) { $retentionExitCode = 1 }
    } catch {
        Write-Json -Level warn -Message "Checkpoint retention could not run: $($_.Exception.Message)"
        $retentionExitCode = 1
    } finally {
        Pop-Location
    }

    if ($retentionExitCode -ne 0) {
        Write-Json -Level warn -Message "Checkpoint retention finished with exit code $retentionExitCode; unremoved artifacts were retained."
    }
    return $retentionExitCode
}

function Invoke-Workload {
    Set-WorkloadEnvironment
    $stamp = (Get-Date).ToString('yyyyMMdd-HHmmss')
    $Script:RunLogPath = Join-Path $LogDir "autoresearch-run-$stamp.jsonl"
    New-Item -ItemType File -Path $Script:RunLogPath -Force | Out-Null

    $null = Write-RunStartMetadata -Message 'Starting workload' -Extra @{
        repoRoot        = $RepoRoot
        ollamaHost      = $OllamaHost
        schedulerPolicy = $SchedulerPolicy
        policySummary   = (Get-SchedulerPolicyInfo -Policy $SchedulerPolicy).Summary
        runLog          = $Script:RunLogPath
    }

    # Verify ai-powered is callable (mediator binding) before launching uv.
    $aiVersion = $null
    try {
        $aiVersion = (& ai-powered --version 2>&1 | Out-String).Trim()
    } catch {
        $aiVersion = "unavailable: $($_.Exception.Message)"
    }
    Write-Json -Level info -Message 'ai-powered mediator ready' -Extra @{ version = $aiVersion }

    Push-Location $RepoRoot
    $exitCode = 1
    try {
        Clear-ProviderApiKeyEnvironment
        & uv run train.py 2>&1 | ForEach-Object {
            if ($_ -is [System.Management.Automation.ErrorRecord]) {
                Write-Json -Level stderr -Message $_.ToString()
            } else {
                Write-Json -Level stdout -Message ($_.ToString())
            }
        }
        $exitCode = $LASTEXITCODE
    } finally {
        Pop-Location
    }
    [void](Invoke-CheckpointRetention -RepositoryRootPath $RepoRoot)
    Write-Json -Level info -Message 'Workload finished' -Extra @{ exitCode = $exitCode }
    Limit-RunLogs
    return $exitCode
}

# --------------------------------------------------------------------------
# Autoresearch experiment loop (driven by program.md). Each iteration runs in
# a temporary worktree attached to a dedicated experiment branch. The source
# checkout is never staged, committed, or reset, and only train.py is staged
# inside the experiment worktree.
# --------------------------------------------------------------------------

function Initialize-ResultsTsv {
    param([Parameter(Mandatory)][string]$Path)
    if (-not (Test-Path -LiteralPath $Path)) {
        Set-Content -LiteralPath $Path -Encoding UTF8 `
            -Value "commit`tval_bpb`tmemory_gb`tstatus`tdescription"
        Write-Json -Level info -Message "Initialized results.tsv at $Path"
    }
}

function ConvertFrom-InvariantMetric {
    param(
        [Parameter(Mandatory)][AllowEmptyString()][string]$Value,
        [Parameter(Mandatory)][string]$MetricName
    )

    $parsedValue = 0.0
    $numberStyle = [System.Globalization.NumberStyles]::Float
    $invariantCulture = [System.Globalization.CultureInfo]::InvariantCulture
    if (-not [double]::TryParse($Value, $numberStyle, $invariantCulture, [ref]$parsedValue) -or
        [double]::IsNaN($parsedValue) -or [double]::IsInfinity($parsedValue)) {
        throw "Invalid $MetricName metric '$Value'. Expected a finite dot-decimal number."
    }
    return $parsedValue
}

function Get-CurrentBestValBpb {
    param([Parameter(Mandatory)][string]$Path)
    if (-not (Test-Path -LiteralPath $Path)) { return $null }

    $lines = @(Get-Content -LiteralPath $Path -Encoding UTF8)
    $expectedHeader = "commit`tval_bpb`tmemory_gb`tstatus`tdescription"
    if ($lines.Count -eq 0 -or $lines[0] -cne $expectedHeader) {
        throw "Invalid results.tsv header in '$Path'. Expected the five-column commit, val_bpb, memory_gb, status, description header."
    }

    $best = $null
    for ($index = 1; $index -lt $lines.Count; $index++) {
        $lineNumber = $index + 1
        $columns = $lines[$index].Split([char]9)
        if ($columns.Count -ne 5) {
            throw "Invalid results.tsv row $lineNumber in '$Path': expected 5 columns, found $($columns.Count)."
        }
        if ($columns[3] -cnotin @('keep', 'discard', 'crash')) {
            throw "Invalid results.tsv status on row $lineNumber in '$Path': '$($columns[3])'."
        }

        $valBpb = ConvertFrom-InvariantMetric -Value $columns[1] -MetricName "results.tsv val_bpb on row $lineNumber"
        $memoryGb = ConvertFrom-InvariantMetric -Value $columns[2] -MetricName "results.tsv memory_gb on row $lineNumber"
        if ($memoryGb -lt 0) {
            throw "Invalid results.tsv memory_gb on row $lineNumber in '$Path': memory must not be negative."
        }
        if ($valBpb -lt 0) {
            throw "Invalid results.tsv val_bpb on row $lineNumber in '$Path': the value must not be negative."
        }
        if ($columns[3] -in @('keep', 'discard') -and $valBpb -le 0) {
            throw "Invalid results.tsv val_bpb on row $lineNumber in '$Path': scored rows must have a positive value."
        }

        if ($columns[3] -ceq 'keep') {
            if ($null -eq $best -or $valBpb -lt $best) { $best = $valBpb }
        }
    }
    return $best
}

function Add-ResultsTsvRow {
    param(
        [Parameter(Mandatory)][string]$Path,
        [Parameter(Mandatory)][string]$Commit,
        [Parameter(Mandatory)][double]$ValBpb,
        [Parameter(Mandatory)][double]$MemoryGb,
        [Parameter(Mandatory)][ValidateSet('keep','discard','crash')][string]$Status,
        [Parameter(Mandatory)][string]$Description
    )

    if ([double]::IsNaN($ValBpb) -or [double]::IsInfinity($ValBpb)) {
        throw "Cannot write a non-finite val_bpb metric for results.tsv status '$Status'."
    }
    if ([double]::IsNaN($MemoryGb) -or [double]::IsInfinity($MemoryGb) -or $MemoryGb -lt 0) {
        throw 'Cannot write an invalid memory_gb metric to results.tsv.'
    }
    if ($ValBpb -lt 0) {
        throw 'Cannot write a negative val_bpb metric to results.tsv.'
    }
    if ($Status -in @('keep', 'discard') -and $ValBpb -le 0) {
        throw "Cannot write a non-positive val_bpb metric for results.tsv status '$Status'."
    }

    if (-not (Test-Path -LiteralPath $Path)) {
        Initialize-ResultsTsv -Path $Path
    }
    [void](Get-CurrentBestValBpb -Path $Path)

    $desc = ($Description -replace "[`t`r`n]", ' ').Trim()
    $invariantCulture = [System.Globalization.CultureInfo]::InvariantCulture
    $valBpbText = $ValBpb.ToString('F6', $invariantCulture)
    $memoryGbText = $MemoryGb.ToString('F1', $invariantCulture)
    $row  = "{0}`t{1}`t{2}`t{3}`t{4}" -f `
        $Commit, $valBpbText, $memoryGbText, $Status, $desc
    Add-Content -LiteralPath $Path -Value $row -Encoding UTF8
}

function Read-RunLogMetrics {
    param([Parameter(Mandatory)][string]$Path)
    if (-not (Test-Path -LiteralPath $Path -PathType Leaf)) {
        throw "Run log '$Path' does not exist; metrics cannot be read."
    }

    $valBpb = $null
    $vramMb = $null
    $hasValBpb = $false
    $hasVramMb = $false
    foreach ($line in Get-Content -LiteralPath $Path -Encoding UTF8) {
        if ($line.StartsWith('val_bpb')) {
            if ($hasValBpb) { throw "Run log '$Path' contains more than one val_bpb metric." }
            if ($line -notmatch '^val_bpb:\s*(.*?)\s*$') {
                throw "Run log '$Path' contains a malformed val_bpb metric line: '$line'."
            }
            $valBpb = ConvertFrom-InvariantMetric -Value $Matches[1] -MetricName 'run log val_bpb'
            if ($valBpb -le 0) { throw "Run log '$Path' contains a non-positive val_bpb metric." }
            $hasValBpb = $true
        } elseif ($line.StartsWith('peak_vram_mb')) {
            if ($hasVramMb) { throw "Run log '$Path' contains more than one peak_vram_mb metric." }
            if ($line -notmatch '^peak_vram_mb:\s*(.*?)\s*$') {
                throw "Run log '$Path' contains a malformed peak_vram_mb metric line: '$line'."
            }
            $vramMb = ConvertFrom-InvariantMetric -Value $Matches[1] -MetricName 'run log peak_vram_mb'
            if ($vramMb -lt 0) { throw "Run log '$Path' contains a negative peak_vram_mb metric." }
            $hasVramMb = $true
        }
    }

    if (-not $hasValBpb) { throw "Run log '$Path' is missing the val_bpb metric." }
    if (-not $hasVramMb) { throw "Run log '$Path' is missing the peak_vram_mb metric." }
    return @{ ValBpb = $valBpb; PeakVramMb = $vramMb }
}

function Invoke-Git {
    param([Parameter(Mandatory)][string[]]$GitArgs, [string]$Cwd = $RepoRoot)
    $previousErrorActionPreference = $ErrorActionPreference
    try {
        # Windows PowerShell 5.1 promotes native stderr to RemoteException,
        # including informational messages from successful Git commands.
        $ErrorActionPreference = 'Continue'
        $out = & git -C $Cwd @GitArgs 2>&1 | Out-String
        $exitCode = $LASTEXITCODE
    } finally {
        $ErrorActionPreference = $previousErrorActionPreference
    }
    return [pscustomobject]@{ ExitCode = $exitCode; Output = $out.TrimEnd([char[]]@("`r","`n")) }
}

function Invoke-AutoresearchGit {
    param(
        [Parameter(Mandatory)][string[]]$GitArgs,
        [Parameter(Mandatory)][string]$Cwd
    )

    $result = Invoke-Git -GitArgs $GitArgs -Cwd $Cwd
    if ($result.ExitCode -ne 0) {
        $command = if ($GitArgs -contains 'commit') {
            'git commit --allow-empty -m <description>'
        } else {
            'git ' + ($GitArgs -join ' ')
        }
        throw "Git command '$command' failed in '$Cwd' with exit code $($result.ExitCode)."
    }
    return $result.Output
}

function Assert-AutoresearchSourceCheckoutClean {
    param([Parameter(Mandatory)][string]$RepoRootPath)

    $status = Invoke-AutoresearchGit -GitArgs @('status','--porcelain','--untracked-files=all') -Cwd $RepoRootPath
    if (-not [string]::IsNullOrWhiteSpace($status)) {
        $entries = @($status -split "`r?`n" | Where-Object { -not [string]::IsNullOrWhiteSpace($_) })
        throw "Refusing to start the autoresearch loop because the source checkout is dirty. Commit or move these changes first:`n$($entries -join "`n")"
    }
}

function New-AutoresearchExperimentBranch {
    param([Parameter(Mandatory)][string]$RepoRootPath)

    $sourceRoot = Invoke-AutoresearchGit -GitArgs @('rev-parse','--show-toplevel') -Cwd $RepoRootPath
    $baseCommit = Invoke-AutoresearchGit -GitArgs @('rev-parse','HEAD') -Cwd $sourceRoot
    $stamp = (Get-Date).ToUniversalTime().ToString('yyyyMMdd-HHmmss')
    $branch = "autoresearch/experiment-$stamp-$([guid]::NewGuid().ToString('N'))"
    [void](Invoke-AutoresearchGit -GitArgs @('branch',$branch,$baseCommit) -Cwd $sourceRoot)

    return [pscustomobject]@{
        Name       = $branch
        BaseCommit = $baseCommit
    }
}

function New-AiPoweredEditPromptData {
    param(
        [Parameter(Mandatory)][string]$RepoRootPath,
        [int]$ResultsTailRows = 20,
        [string]$ResultsPath
    )

    $programPath = Join-Path $RepoRootPath 'program.md'
    $trainPath = Join-Path $RepoRootPath 'train.py'
    if ([string]::IsNullOrWhiteSpace($ResultsPath)) {
        $ResultsPath = Join-Path $RepoRootPath 'results.tsv'
    }

    $program = Get-Content -LiteralPath $programPath -Raw -Encoding UTF8
    $train = Get-Content -LiteralPath $trainPath -Raw -Encoding UTF8
    $resultsExists = Test-Path -LiteralPath $ResultsPath -PathType Leaf
    $results = if ($resultsExists) {
        ((Get-Content -LiteralPath $ResultsPath -Encoding UTF8) | Select-Object -Last $ResultsTailRows) -join "`n"
    } else {
        ''
    }

    $system = 'You are an autonomous ML research agent. Reply with exactly one short one-line description starting with DESCRIPTION:, then one fenced python code block containing the complete new contents of train.py. No other text.'
    $openingFence = ([string]::new([char]96, 3) + 'python')
    $fence = [string]::new([char]96, 3)
    $prompt = @"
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

    return [pscustomobject]@{
        PromptText = $prompt
        SystemPrompt = $system
        SourceFiles = @('program.md', 'train.py')
        ResultsFile = [System.IO.Path]::GetFileName($ResultsPath)
        ResultsTailRows = $ResultsTailRows
        ResultsFileExists = [bool]$resultsExists
        ResultsExcerpt = [string]$results
    }
}

function Get-AiPromptProviderScope {
    param(
        [Parameter(Mandatory)][ValidateSet('ollama', 'openai', 'anthropic', 'azure')][string]$ProviderName,
        [string]$OllamaHost
    )

    switch ($ProviderName.ToLowerInvariant()) {
        'openai' {
            return [pscustomobject]@{
                ProviderName = 'OpenAI'
                RequiresApproval = $true
                IsLocal = $false
                ScopeText = 'This request will send prompt content to OpenAI through ai-powered. This preview makes no claim about provider data retention.'
            }
        }
        'anthropic' {
            return [pscustomobject]@{
                ProviderName = 'Anthropic'
                RequiresApproval = $true
                IsLocal = $false
                ScopeText = 'This request will send prompt content to Anthropic through ai-powered. This preview makes no claim about provider data retention.'
            }
        }
        'azure' {
            return [pscustomobject]@{
                ProviderName = 'Azure OpenAI'
                RequiresApproval = $true
                IsLocal = $false
                ScopeText = 'This request will send prompt content to Azure OpenAI through ai-powered. This preview makes no claim about provider data retention.'
            }
        }
        'ollama' {
            $uri = $null
            $isHttpEndpoint = [System.Uri]::TryCreate([string]$OllamaHost, [System.UriKind]::Absolute, [ref]$uri) -and
                $uri.Scheme -in @('http', 'https') -and -not [string]::IsNullOrWhiteSpace($uri.Host)
            if ($isHttpEndpoint -and $uri.IsLoopback) {
                return [pscustomobject]@{
                    ProviderName = 'Ollama'
                    RequiresApproval = $false
                    IsLocal = $true
                    ScopeText = 'Ollama is configured at a loopback endpoint on this device. The prompt goes to the local Ollama service. This statement makes no claim about how that service handles or retains data.'
                }
            }

            $endpointDescription = 'an endpoint that could not be verified as loopback'
            if ($isHttpEndpoint) {
                $portSuffix = if ($uri.IsDefaultPort) { '' } else { ':' + $uri.Port }
                $endpointDescription = '{0}://{1}{2}' -f $uri.Scheme, $uri.Host, $portSuffix
            }
            return [pscustomobject]@{
                ProviderName = 'Ollama'
                RequiresApproval = $true
                IsLocal = $false
                ScopeText = "Ollama is configured at $endpointDescription, which is not verified as local to this device. Prompt content may be sent over a network. This preview makes no claim about data retention."
            }
        }
    }
}

function New-AiPromptDisclosure {
    param(
        [Parameter(Mandatory)][psobject]$PromptData,
        [Parameter(Mandatory)][ValidateSet('ollama', 'openai', 'anthropic', 'azure')][string]$ProviderName,
        [string]$OllamaHost
    )

    $scope = Get-AiPromptProviderScope -ProviderName $ProviderName -OllamaHost $OllamaHost
    return [pscustomobject]@{
        ProviderName = $scope.ProviderName
        RequiresApproval = [bool]$scope.RequiresApproval
        IsLocal = [bool]$scope.IsLocal
        ScopeText = [string]$scope.ScopeText
        SourceFiles = @($PromptData.SourceFiles)
        ResultsFile = [string]$PromptData.ResultsFile
        ResultsTailRows = [int]$PromptData.ResultsTailRows
        ResultsFileExists = [bool]$PromptData.ResultsFileExists
        ResultsExcerpt = [string]$PromptData.ResultsExcerpt
    }
}

function Show-AiPromptDisclosureWindow {
    param([Parameter(Mandatory)][psobject]$Disclosure)

    Add-Type -AssemblyName PresentationFramework, PresentationCore, WindowsBase -ErrorAction Stop
    [xml]$xaml = @'
<Window xmlns="http://schemas.microsoft.com/winfx/2006/xaml/presentation"
        xmlns:x="http://schemas.microsoft.com/winfx/2006/xaml"
        Title="Review provider request" Width="760" Height="680" MinWidth="560" MinHeight="480"
        WindowStartupLocation="CenterScreen" ResizeMode="CanResize" UseLayoutRounding="True"
        KeyboardNavigation.TabNavigation="Cycle"
        AutomationProperties.Name="Review provider request before sending">
  <Grid Margin="12">
    <Grid.RowDefinitions>
      <RowDefinition Height="*"/>
      <RowDefinition Height="Auto"/>
    </Grid.RowDefinitions>
    <ScrollViewer Grid.Row="0" VerticalScrollBarVisibility="Auto" HorizontalScrollBarVisibility="Disabled">
      <StackPanel>
        <TextBlock Text="Review the data included in this provider request. The request will not be sent unless you choose Send."
                   TextWrapping="Wrap" Margin="0,0,0,8"/>
        <TextBlock x:Name="TxtScope" AutomationProperties.Name="Provider and destination" TextWrapping="Wrap" Margin="0,0,0,10"/>
        <TextBlock x:Name="LblFiles" Text="Files included in the prompt" AutomationProperties.Name="Files included in the prompt" FontWeight="Bold" Margin="0,0,0,3"/>
        <TextBox x:Name="TxtFiles" IsReadOnly="True" AcceptsReturn="True" TextWrapping="Wrap"
                 VerticalScrollBarVisibility="Auto" Height="66" Margin="0,0,0,10"
                 AutomationProperties.LabeledBy="{Binding ElementName=LblFiles}"
                 AutomationProperties.HelpText="Names of source files and the results excerpt included in the prompt."/>
        <TextBlock x:Name="LblResults" Text="Recent results excerpt" AutomationProperties.Name="Recent results excerpt" FontWeight="Bold" Margin="0,0,0,3"/>
        <TextBox x:Name="TxtResults" IsReadOnly="True" AcceptsReturn="True" TextWrapping="NoWrap"
                 VerticalScrollBarVisibility="Auto" HorizontalScrollBarVisibility="Auto" Height="270"
                 AutomationProperties.LabeledBy="{Binding ElementName=LblResults}"
                 AutomationProperties.HelpText="Read-only excerpt from the recent results rows included in this prompt. Use the scroll bars to review it."/>
        <TextBlock Text="Provider credentials are not included in this preview. This disclosure makes no claim about provider data retention."
                   TextWrapping="Wrap" Margin="0,10,0,0"/>
      </StackPanel>
    </ScrollViewer>
    <StackPanel Grid.Row="1" Orientation="Horizontal" HorizontalAlignment="Right" Margin="0,10,0,0">
      <Button x:Name="BtnCancel" Content="Cancel" IsCancel="True" TabIndex="1" MinWidth="100" Margin="0,0,8,0"
              AutomationProperties.Name="Cancel provider request" AutomationProperties.HelpText="Stop before sending any prompt data."/>
      <Button x:Name="BtnApprove" Content="Send" TabIndex="2" MinWidth="100"
              AutomationProperties.Name="Send reviewed provider request" AutomationProperties.HelpText="Approve this provider request and send the previewed prompt context."/>
    </StackPanel>
  </Grid>
</Window>
'@

    $reader = New-Object System.Xml.XmlNodeReader $xaml
    $window = [System.Windows.Markup.XamlReader]::Load($reader)
    $window.Title = "Review data sent to $($Disclosure.ProviderName)"
    $window.FindName('TxtScope').Text = [string]$Disclosure.ScopeText
    $fileNames = @($Disclosure.SourceFiles)
    if ($Disclosure.ResultsFileExists) {
        $fileNames += ('{0} (most recent {1} rows)' -f $Disclosure.ResultsFile, $Disclosure.ResultsTailRows)
    } else {
        $fileNames += ('{0} (no result rows available)' -f $Disclosure.ResultsFile)
    }
    $window.FindName('TxtFiles').Text = $fileNames -join "`n"
    $resultsText = if ([string]::IsNullOrEmpty([string]$Disclosure.ResultsExcerpt)) {
        '(No result rows are included.)'
    } else {
        [string]$Disclosure.ResultsExcerpt
    }
    $window.FindName('LblResults').Text = 'Recent results excerpt from ' + [string]$Disclosure.ResultsFile
    $resultsBox = $window.FindName('TxtResults')
    $resultsBox.Text = $resultsText
    $approveButton = $window.FindName('BtnApprove')
    $approveButton.Add_Click({ $window.DialogResult = $true })
    $window.Add_ContentRendered({ [void]$resultsBox.Focus() })

    return ($window.ShowDialog() -eq $true)
}

function Show-AiPromptDisclosureConsole {
    param([Parameter(Mandatory)][psobject]$Disclosure)

    if ([Console]::IsInputRedirected) {
        throw 'Interactive input is unavailable.'
    }

    Write-Host "Review provider request: $($Disclosure.ProviderName)"
    Write-Host ([string]$Disclosure.ScopeText)
    Write-Host 'Files included in the prompt:'
    foreach ($sourceFile in @($Disclosure.SourceFiles)) {
        Write-Host ("  {0}" -f [string]$sourceFile)
    }
    if ($Disclosure.ResultsFileExists) {
        Write-Host ("  {0} (most recent {1} rows)" -f $Disclosure.ResultsFile, $Disclosure.ResultsTailRows)
    } else {
        Write-Host ("  {0} (no result rows available)" -f $Disclosure.ResultsFile)
    }
    Write-Host ("Recent results excerpt from {0}:" -f $Disclosure.ResultsFile)
    if ([string]::IsNullOrEmpty([string]$Disclosure.ResultsExcerpt)) {
        Write-Host '(No result rows are included.)'
    } else {
        Write-Host ([string]$Disclosure.ResultsExcerpt)
    }
    Write-Host 'Provider credentials are not included in this preview.'
    Write-Host 'This disclosure makes no claim about provider data retention.'

    $approval = Read-Host 'Type SEND to approve this request, or press Enter to cancel'
    return ($approval -ceq 'SEND')
}

function Show-AiPromptDisclosure {
    param([Parameter(Mandatory)][psobject]$Disclosure)

    if ($NoGui) {
        return Show-AiPromptDisclosureConsole -Disclosure $Disclosure
    }
    return Show-AiPromptDisclosureWindow -Disclosure $Disclosure
}

function Confirm-AiPromptDisclosure {
    param([Parameter(Mandatory)][psobject]$Disclosure)

    if (-not $Disclosure.RequiresApproval) {
        if ($NoGui -and -not [Console]::IsOutputRedirected) {
            Write-Host ([string]$Disclosure.ScopeText)
        }
        return $true
    }

    try {
        return [bool](Show-AiPromptDisclosure -Disclosure $Disclosure)
    } catch {
        $safeMessage = 'Could not show the provider data preview. No provider request was sent; retry from an interactive GUI or console.'
        try { Write-Json -Level error -Message $safeMessage } catch { Write-Warning $safeMessage }
        $failure = [System.InvalidOperationException]::new($safeMessage)
        $failure.Data['AutoresearchAiPromptDisclosureFailure'] = $true
        throw $failure
    }
}

function Invoke-AiPoweredEdit {
    param(
        [Parameter(Mandatory)][string]$RepoRootPath,
        [int]$ResultsTailRows = 20,
        [string]$ResultsPath
    )
    $programPath = Join-Path $RepoRootPath 'program.md'
    $trainPath   = Join-Path $RepoRootPath 'train.py'
    if ([string]::IsNullOrWhiteSpace($ResultsPath)) {
        $ResultsPath = Join-Path $RepoRootPath 'results.tsv'
    }
    if (-not (Test-Path -LiteralPath $programPath)) { Write-Json -Level warn -Message 'program.md missing; skipping AI edit'; return $null }
    if (-not (Test-Path -LiteralPath $trainPath))   { Write-Json -Level warn -Message 'train.py missing; skipping AI edit';   return $null }
    $promptData = $null
    try {
        $promptData = New-AiPoweredEditPromptData -RepoRootPath $RepoRootPath `
            -ResultsTailRows $ResultsTailRows -ResultsPath $ResultsPath
    } catch {
        $safeMessage = 'Could not prepare the provider data preview. Verify that program.md, train.py, and the results file are readable; no provider request was sent.'
        try { Write-Json -Level error -Message $safeMessage } catch { Write-Warning $safeMessage }
        $failure = [System.InvalidOperationException]::new($safeMessage)
        $failure.Data['AutoresearchAiPromptDisclosureFailure'] = $true
        throw $failure
    }

    $prompt = $promptData.PromptText
    $system = $promptData.SystemPrompt
    try {
        $disclosure = New-AiPromptDisclosure -PromptData $promptData `
            -ProviderName $Provider -OllamaHost $OllamaHost
        if (-not (Confirm-AiPromptDisclosure -Disclosure $disclosure)) {
            $cancelMessage = 'Provider data preview declined; no provider request was sent.'
            try { Write-Json -Level info -Message $cancelMessage } catch { }
            return @{ DisclosureCancelled = $true }
        }
    } catch {
        if ($_.Exception.Data.Contains('AutoresearchAiPromptDisclosureFailure')) { throw }
        $safeMessage = 'Could not show the provider data preview. No provider request was sent; retry from an interactive GUI or console.'
        try { Write-Json -Level error -Message $safeMessage } catch { Write-Warning $safeMessage }
        $failure = [System.InvalidOperationException]::new($safeMessage)
        $failure.Data['AutoresearchAiPromptDisclosureFailure'] = $true
        throw $failure
    }
    $tmpPrompt = $null
    $tmpSystemPrompt = $null
    $tmpCliOutput = $null
    $tmpCliScript = $null
    $exitCode = $null
    $raw = $null
    try {
        $apiKeyName = Get-ProviderApiKeyEnvironmentName -ProviderName $Provider
        $configuredApiKey = Get-Variable -Scope Script -Name ProviderApiKeyForAi -ErrorAction SilentlyContinue
        $providerApiKey = $null
        if ($null -ne $configuredApiKey -and -not [string]::IsNullOrWhiteSpace($configuredApiKey.Value)) {
            $providerApiKey = $configuredApiKey.Value
        } elseif ($apiKeyName -and -not [string]::IsNullOrWhiteSpace($ApiKey)) {
            $providerApiKey = $ApiKey
        } elseif ($apiKeyName) {
            $providerApiKey = [Environment]::GetEnvironmentVariable($apiKeyName, 'Process')
        }

        # Expose only the selected provider key while the AI CLI is running.
        Clear-ProviderApiKeyEnvironment
        if ($apiKeyName -and -not [string]::IsNullOrWhiteSpace($providerApiKey)) {
            [Environment]::SetEnvironmentVariable($apiKeyName, $providerApiKey, 'Process')
        }

        $tmpPrompt = [System.IO.Path]::GetTempFileName()
        $utf8 = New-Object System.Text.UTF8Encoding($false)
        [System.IO.File]::WriteAllText($tmpPrompt, $prompt, $utf8)
        if ($PSVersionTable.PSEdition -eq 'Desktop') {
            # Windows PowerShell 5.1 uses the caller's native-pipeline encoding
            # inside functions, even when OutputEncoding is changed locally.
            # Run the pipeline at script scope, where UTF-8 is honored.
            $tmpSystemPrompt = [System.IO.Path]::GetTempFileName()
            $tmpCliOutput = [System.IO.Path]::GetTempFileName()
            $tmpCliScript = "$tmpPrompt.ps1"
            if (Test-Path -LiteralPath $tmpCliScript) {
                throw 'Could not create the temporary ai-powered invocation script.'
            }
            [System.IO.File]::WriteAllText($tmpSystemPrompt, $system, $utf8)
            $cliScript = @'
param(
    [Parameter(Mandatory)][string]$PromptPath,
    [Parameter(Mandatory)][string]$SystemPromptPath,
    [Parameter(Mandatory)][string]$OutputPath
)

$utf8 = New-Object System.Text.UTF8Encoding($false)
$OutputEncoding = $utf8
$promptInput = [System.IO.File]::ReadAllText($PromptPath, $utf8)
$systemPrompt = [System.IO.File]::ReadAllText($SystemPromptPath, $utf8)
$raw = $promptInput | & ai-powered text --quiet --system $systemPrompt 2>&1 | Out-String
$exitCode = $LASTEXITCODE
[System.IO.File]::WriteAllText($OutputPath, $raw, $utf8)
exit $exitCode
'@
            [System.IO.File]::WriteAllText($tmpCliScript, $cliScript, $utf8)
            $shellPath = Join-Path $PSHOME 'powershell.exe'
            $childArguments = '-NoLogo -NoProfile -ExecutionPolicy Bypass -File "' + $tmpCliScript + '"' +
                ' -PromptPath "' + $tmpPrompt + '"' +
                ' -SystemPromptPath "' + $tmpSystemPrompt + '"' +
                ' -OutputPath "' + $tmpCliOutput + '"'
            $cliProcess = Start-Process -FilePath $shellPath -ArgumentList $childArguments -WorkingDirectory (Get-Location).Path -PassThru -Wait -NoNewWindow -ErrorAction Stop
            $exitCode = $cliProcess.ExitCode
            $raw = [System.IO.File]::ReadAllText($tmpCliOutput, $utf8)
        } else {
            $promptInput = [System.IO.File]::ReadAllText($tmpPrompt, $utf8)
            $OutputEncoding = $utf8
            $raw = $promptInput | & ai-powered text --quiet --system $system 2>&1 | Out-String
            $exitCode = $LASTEXITCODE
        }
    } catch {
        Write-Json -Level warn -Message 'ai-powered text invocation failed; skipping AI edit'
        return $null
    } finally {
        try {
            Clear-ProviderApiKeyEnvironment
        } finally {
            foreach ($temporaryPath in @($tmpPrompt, $tmpSystemPrompt, $tmpCliOutput, $tmpCliScript)) {
                if (-not [string]::IsNullOrWhiteSpace($temporaryPath)) {
                    Remove-Item -LiteralPath $temporaryPath -Force -ErrorAction SilentlyContinue
                }
            }
        }
    }
    if ($exitCode -ne 0) {
        Write-Json -Level warn -Message 'ai-powered text failed; skipping AI edit' -Extra @{ exit = $exitCode }
        return $null
    }
    if ([string]::IsNullOrWhiteSpace($raw)) {
        Write-Json -Level warn -Message 'ai-powered text returned no output; skipping AI edit'
        return $null
    }
    $description = 'autoresearch iteration'
    if ($raw -match '(?im)^DESCRIPTION:\s*(.+)$') { $description = $Matches[1].Trim() }
    if ($raw -notmatch '(?s)```python\s*(.+?)```') {
        Write-Json -Level warn -Message 'ai-powered response did not contain a python code fence; skipping edit'
        return @{ NewContent = $null; Description = $description }
    }
    return @{ NewContent = $Matches[1].TrimEnd("`r","`n"); Description = $description }
}

function Assert-AutoresearchGeneratedCodeReviewAvailable {
    if ($SchedulerPolicy -ne 'Interactive') {
        throw "AI-generated train.py is blocked for scheduler policy '$SchedulerPolicy' because no isolation boundary prevents access to user files and network resources. Use -NoAiEdit or run with Interactive policy and review each generated file."
    }
    if ([Console]::IsInputRedirected) {
        throw 'AI-generated train.py is blocked because an interactive review prompt is unavailable. Use -NoAiEdit or run from an interactive console.'
    }
}

function Confirm-AutoresearchGeneratedCode {
    param([Parameter(Mandatory)][string]$TrainPath)

    Assert-AutoresearchGeneratedCodeReviewAvailable
    Write-Warning 'Approved model-generated code runs in a Windows AppContainer with no network capability and access limited to its iteration worktree and declared training runtime/cache paths.'
    Write-Host "Review the complete model-generated training file before execution: $TrainPath"
    $approval = Read-Host 'After reviewing it, type RUN REVIEWED TRAIN.PY to execute this code'
    return ($approval -ceq 'RUN REVIEWED TRAIN.PY')
}

function Initialize-AutoresearchAppContainerNative {
    if ('Autoresearch.AppContainerNative' -as [type]) { return }

    Add-Type -TypeDefinition @'
using System;
using System.ComponentModel;
using System.Diagnostics;
using System.Runtime.InteropServices;
using System.Text;

namespace Autoresearch {
    public sealed class AppContainerProcessStartResult {
        public int ProcessId;
        public IntPtr JobHandle;
    }

    public static class AppContainerNative {
        private const uint GenericRead = 0x80000000;
        private const uint GenericWrite = 0x40000000;
        private const uint ShareRead = 0x00000001;
        private const uint ShareWrite = 0x00000002;
        private const uint ShareDelete = 0x00000004;
        private const uint OpenExisting = 3;
        private const uint CreateNew = 1;
        private const uint FileAttributeNormal = 0x00000080;
        private const uint StartfUseStdHandles = 0x00000100;
        private const uint ExtendedStartupInfoPresent = 0x00080000;
        private const uint CreateUnicodeEnvironment = 0x00000400;
        private const uint CreateNoWindow = 0x08000000;
        private const uint JobObjectExtendedLimitInformationClass = 9;
        private const uint JobObjectBasicProcessIdList = 3;
        private const uint JobObjectLimitKillOnJobClose = 0x00002000;
        private const uint WaitObject0 = 0;
        private const uint WaitTimeout = 258;
        private const uint ProcessSynchronize = 0x00100000;
        private const uint ProcessQueryLimitedInformation = 0x00001000;
        private const int ProcThreadAttributeHandleList = 0x00020002;
        private const int ProcThreadAttributeSecurityCapabilities = 0x00020009;
        private const int ProcThreadAttributeJobList = 0x0002000D;

        [StructLayout(LayoutKind.Sequential, CharSet = CharSet.Unicode)]
        private struct StartupInfo {
            public int cb;
            public IntPtr lpReserved;
            public IntPtr lpDesktop;
            public IntPtr lpTitle;
            public int dwX;
            public int dwY;
            public int dwXSize;
            public int dwYSize;
            public int dwXCountChars;
            public int dwYCountChars;
            public int dwFillAttribute;
            public uint dwFlags;
            public short wShowWindow;
            public short cbReserved2;
            public IntPtr lpReserved2;
            public IntPtr hStdInput;
            public IntPtr hStdOutput;
            public IntPtr hStdError;
        }

        [StructLayout(LayoutKind.Sequential)]
        private struct StartupInfoEx {
            public StartupInfo StartupInfo;
            public IntPtr lpAttributeList;
        }

        [StructLayout(LayoutKind.Sequential)]
        private struct SecurityAttributes {
            public int nLength;
            public IntPtr lpSecurityDescriptor;
            [MarshalAs(UnmanagedType.Bool)] public bool bInheritHandle;
        }

        [StructLayout(LayoutKind.Sequential)]
        private struct SecurityCapabilities {
            public IntPtr AppContainerSid;
            public IntPtr Capabilities;
            public uint CapabilityCount;
            public uint Reserved;
        }

        [StructLayout(LayoutKind.Sequential)]
        private struct ProcessInformation {
            public IntPtr hProcess;
            public IntPtr hThread;
            public uint dwProcessId;
            public uint dwThreadId;
        }

        [StructLayout(LayoutKind.Sequential)]
        private struct JobObjectBasicLimitInformation {
            public long PerProcessUserTimeLimit;
            public long PerJobUserTimeLimit;
            public uint LimitFlags;
            public UIntPtr MinimumWorkingSetSize;
            public UIntPtr MaximumWorkingSetSize;
            public uint ActiveProcessLimit;
            public UIntPtr Affinity;
            public uint PriorityClass;
            public uint SchedulingClass;
        }

        [StructLayout(LayoutKind.Sequential)]
        private struct IoCounters {
            public ulong ReadOperationCount;
            public ulong WriteOperationCount;
            public ulong OtherOperationCount;
            public ulong ReadTransferCount;
            public ulong WriteTransferCount;
            public ulong OtherTransferCount;
        }

        [StructLayout(LayoutKind.Sequential)]
        private struct JobObjectExtendedLimitInformation {
            public JobObjectBasicLimitInformation BasicLimitInformation;
            public IoCounters IoInfo;
            public UIntPtr ProcessMemoryLimit;
            public UIntPtr JobMemoryLimit;
            public UIntPtr PeakProcessMemoryUsed;
            public UIntPtr PeakJobMemoryUsed;
        }

        [DllImport("userenv.dll", CharSet = CharSet.Unicode)]
        private static extern int CreateAppContainerProfile(string pszAppContainerName, string pszDisplayName,
            string pszDescription, IntPtr pCapabilities, uint dwCapabilityCount, out IntPtr ppAppContainerSid);

        [DllImport("userenv.dll", CharSet = CharSet.Unicode)]
        private static extern int DeleteAppContainerProfile(string pszAppContainerName);

        [DllImport("advapi32.dll", CharSet = CharSet.Unicode, SetLastError = true)]
        private static extern bool ConvertSidToStringSidW(IntPtr sid, out IntPtr stringSid);

        [DllImport("advapi32.dll", CharSet = CharSet.Unicode, SetLastError = true)]
        private static extern bool ConvertStringSidToSidW(string stringSid, out IntPtr sid);

        [DllImport("advapi32.dll", SetLastError = true)]
        private static extern IntPtr FreeSid(IntPtr sid);

        [DllImport("kernel32.dll", SetLastError = true)]
        private static extern IntPtr LocalFree(IntPtr memory);

        [DllImport("kernel32.dll", CharSet = CharSet.Unicode, SetLastError = true)]
        private static extern bool InitializeProcThreadAttributeList(IntPtr attributeList, int attributeCount,
            int flags, ref IntPtr size);

        [DllImport("kernel32.dll", SetLastError = true)]
        private static extern bool UpdateProcThreadAttribute(IntPtr attributeList, uint flags, IntPtr attribute,
            IntPtr value, IntPtr size, IntPtr previousValue, IntPtr returnSize);

        [DllImport("kernel32.dll", SetLastError = true)]
        private static extern void DeleteProcThreadAttributeList(IntPtr attributeList);

        [DllImport("kernel32.dll", CharSet = CharSet.Unicode, SetLastError = true, EntryPoint = "CreateProcessW")]
        private static extern bool CreateProcess(string applicationName, StringBuilder commandLine,
            IntPtr processAttributes, IntPtr threadAttributes, bool inheritHandles, uint creationFlags,
            IntPtr environment, string currentDirectory, ref StartupInfoEx startupInfo,
            out ProcessInformation processInformation);

        [DllImport("kernel32.dll", CharSet = CharSet.Unicode, SetLastError = true, EntryPoint = "CreateFileW")]
        private static extern IntPtr CreateFile(string fileName, uint desiredAccess, uint shareMode,
            ref SecurityAttributes securityAttributes, uint creationDisposition, uint flagsAndAttributes,
            IntPtr templateFile);

        [DllImport("kernel32.dll", CharSet = CharSet.Unicode, SetLastError = true)]
        private static extern IntPtr CreateJobObject(IntPtr securityAttributes, string name);

        [DllImport("kernel32.dll", SetLastError = true)]
        private static extern bool SetInformationJobObject(IntPtr job, uint informationClass,
            IntPtr information, uint informationLength);

        [DllImport("kernel32.dll", SetLastError = true)]
        private static extern bool QueryInformationJobObject(IntPtr job, uint informationClass,
            IntPtr information, uint informationLength, out uint returnLength);

        [DllImport("kernel32.dll", SetLastError = true)]
        private static extern IntPtr OpenProcess(uint desiredAccess, bool inheritHandle, uint processId);

        [DllImport("kernel32.dll", SetLastError = true)]
        private static extern bool IsProcessInJob(IntPtr process, IntPtr job,
            [MarshalAs(UnmanagedType.Bool)] out bool result);

        [DllImport("kernel32.dll", SetLastError = true)]
        public static extern bool TerminateJobObject(IntPtr job, uint exitCode);

        [DllImport("kernel32.dll", SetLastError = true)]
        public static extern uint WaitForSingleObject(IntPtr handle, uint milliseconds);

        [DllImport("kernel32.dll", SetLastError = true)]
        public static extern bool CloseHandle(IntPtr handle);

        private static uint[] GetJobProcessIds(IntPtr job) {
            int capacity = 16;
            while (capacity <= 1048576) {
                int bufferSize = checked(8 + capacity * IntPtr.Size);
                IntPtr buffer = Marshal.AllocHGlobal(bufferSize);
                try {
                    Marshal.WriteInt32(buffer, 0, 0);
                    Marshal.WriteInt32(buffer, 4, 0);
                    uint returnedLength;
                    bool queried = QueryInformationJobObject(job, JobObjectBasicProcessIdList,
                        buffer, (uint)bufferSize, out returnedLength);
                    int assigned = Marshal.ReadInt32(buffer, 0);
                    int returned = Marshal.ReadInt32(buffer, 4);
                    if (!queried) {
                        int error = Marshal.GetLastWin32Error();
                        if (error != 122 && error != 234) throw new Win32Exception(error);
                        capacity = Math.Max(checked(capacity * 2), assigned > capacity ? assigned : 0);
                        continue;
                    }
                    if (assigned < 0 || returned < 0) throw new InvalidOperationException("Windows returned an invalid training job process list.");
                    if (returned < assigned || returned > capacity) {
                        capacity = Math.Max(checked(capacity * 2), assigned);
                        continue;
                    }
                    if (!queried) throw new InvalidOperationException("Windows could not return the complete training job process list.");
                    uint[] processIds = new uint[returned];
                    for (int i = 0; i < returned; i++) {
                        ulong processId = IntPtr.Size == 8
                            ? unchecked((ulong)Marshal.ReadInt64(buffer, 8 + i * IntPtr.Size))
                            : unchecked((uint)Marshal.ReadInt32(buffer, 8 + i * IntPtr.Size));
                        if (processId == 0 || processId > UInt32.MaxValue)
                            throw new InvalidOperationException("Windows returned an invalid training job process identifier.");
                        processIds[i] = (uint)processId;
                    }
                    return processIds;
                } finally { Marshal.FreeHGlobal(buffer); }
            }
            throw new InvalidOperationException("The training job process list exceeded the supported safety limit.");
        }

        public static bool TerminateAndWaitForJob(IntPtr job, uint exitCode, int timeoutMilliseconds) {
            uint[] processIds = GetJobProcessIds(job);
            if (processIds.Length > 0 && !TerminateJobObject(job, exitCode))
                throw new Win32Exception(Marshal.GetLastWin32Error());

            Stopwatch timer = Stopwatch.StartNew();
            while (timer.ElapsedMilliseconds < timeoutMilliseconds) {
                processIds = GetJobProcessIds(job);
                if (processIds.Length == 0) return true;
                foreach (uint processId in processIds) {
                    IntPtr process = OpenProcess(ProcessSynchronize | ProcessQueryLimitedInformation, false, processId);
                    if (process == IntPtr.Zero) {
                        int error = Marshal.GetLastWin32Error();
                        if (error == 87) continue;
                        throw new Win32Exception(error);
                    }
                    try {
                        bool isMember;
                        if (!IsProcessInJob(process, job, out isMember)) throw new Win32Exception(Marshal.GetLastWin32Error());
                        if (!isMember) continue;
                        int remaining = timeoutMilliseconds - (int)timer.ElapsedMilliseconds;
                        if (remaining <= 0) return false;
                        uint wait = WaitForSingleObject(process, (uint)Math.Min(100, remaining));
                        if (wait != WaitObject0 && wait != WaitTimeout)
                            throw new Win32Exception(Marshal.GetLastWin32Error());
                    } finally { CloseHandle(process); }
                }
            }
            return GetJobProcessIds(job).Length == 0;
        }

        public static string CreateProfile(string profileName) {
            IntPtr sid = IntPtr.Zero;
            int hr = CreateAppContainerProfile(profileName, "Autoresearch Training", "Temporary training isolation profile",
                IntPtr.Zero, 0, out sid);
            if (hr < 0) throw new InvalidOperationException("Windows could not create the training AppContainer (HRESULT 0x" + hr.ToString("X8") + ").");
            try {
                IntPtr text;
                if (!ConvertSidToStringSidW(sid, out text)) throw new Win32Exception(Marshal.GetLastWin32Error());
                try { return Marshal.PtrToStringUni(text); }
                finally { LocalFree(text); }
            }
            finally { FreeSid(sid); }
        }

        public static void DeleteProfile(string profileName) {
            int hr = DeleteAppContainerProfile(profileName);
            if (hr < 0) throw new InvalidOperationException("Windows could not remove the temporary training AppContainer (HRESULT 0x" + hr.ToString("X8") + ").");
        }

        private static string Quote(string value) {
            StringBuilder result = new StringBuilder();
            result.Append('"');
            int slashes = 0;
            for (int i = 0; i < value.Length; i++) {
                char ch = value[i];
                if (ch == '\\') { slashes++; continue; }
                if (ch == '"') {
                    result.Append('\\', (slashes * 2) + 1);
                    result.Append('"');
                } else {
                    result.Append('\\', slashes);
                    result.Append(ch);
                }
                slashes = 0;
            }
            result.Append('\\', slashes * 2);
            result.Append('"');
            return result.ToString();
        }

        private static IntPtr OpenChildHandle(string path, uint access, uint disposition) {
            SecurityAttributes attributes = new SecurityAttributes();
            attributes.nLength = Marshal.SizeOf(typeof(SecurityAttributes));
            attributes.bInheritHandle = true;
            IntPtr handle = CreateFile(path, access, ShareRead | ShareWrite | ShareDelete, ref attributes,
                disposition, FileAttributeNormal, IntPtr.Zero);
            if (handle == new IntPtr(-1)) throw new Win32Exception(Marshal.GetLastWin32Error());
            return handle;
        }

        public static AppContainerProcessStartResult Start(string appContainerSid, string executable,
            string[] arguments, string workingDirectory, string[] environmentEntries, string stdoutPath,
            string stderrPath) {
            IntPtr appSid = IntPtr.Zero;
            IntPtr attributeList = IntPtr.Zero;
            IntPtr securityCapabilities = IntPtr.Zero;
            IntPtr handleList = IntPtr.Zero;
            IntPtr jobList = IntPtr.Zero;
            IntPtr environment = IntPtr.Zero;
            IntPtr stdinHandle = IntPtr.Zero;
            IntPtr stdoutHandle = IntPtr.Zero;
            IntPtr stderrHandle = IntPtr.Zero;
            IntPtr job = IntPtr.Zero;
            ProcessInformation processInfo = new ProcessInformation();
            bool attributesInitialized = false;
            bool processCreated = false;
            try {
                if (!ConvertStringSidToSidW(appContainerSid, out appSid)) throw new Win32Exception(Marshal.GetLastWin32Error());

                job = CreateJobObject(IntPtr.Zero, null);
                if (job == IntPtr.Zero) throw new Win32Exception(Marshal.GetLastWin32Error());
                JobObjectExtendedLimitInformation limits = new JobObjectExtendedLimitInformation();
                limits.BasicLimitInformation.LimitFlags = JobObjectLimitKillOnJobClose;
                IntPtr limitMemory = Marshal.AllocHGlobal(Marshal.SizeOf(typeof(JobObjectExtendedLimitInformation)));
                try {
                    Marshal.StructureToPtr(limits, limitMemory, false);
                    if (!SetInformationJobObject(job, JobObjectExtendedLimitInformationClass, limitMemory,
                        (uint)Marshal.SizeOf(typeof(JobObjectExtendedLimitInformation))))
                        throw new Win32Exception(Marshal.GetLastWin32Error());
                } finally { Marshal.FreeHGlobal(limitMemory); }

                stdinHandle = OpenChildHandle("NUL", GenericRead, OpenExisting);
                stdoutHandle = OpenChildHandle(stdoutPath, GenericWrite, CreateNew);
                stderrHandle = OpenChildHandle(stderrPath, GenericWrite, CreateNew);

                IntPtr attributeSize = IntPtr.Zero;
                InitializeProcThreadAttributeList(IntPtr.Zero, 3, 0, ref attributeSize);
                int sizeError = Marshal.GetLastWin32Error();
                if (attributeSize == IntPtr.Zero || sizeError != 122) throw new Win32Exception(sizeError);
                attributeList = Marshal.AllocHGlobal(attributeSize);
                if (!InitializeProcThreadAttributeList(attributeList, 3, 0, ref attributeSize))
                    throw new Win32Exception(Marshal.GetLastWin32Error());
                attributesInitialized = true;

                SecurityCapabilities capabilities = new SecurityCapabilities();
                capabilities.AppContainerSid = appSid;
                capabilities.Capabilities = IntPtr.Zero;
                capabilities.CapabilityCount = 0;
                securityCapabilities = Marshal.AllocHGlobal(Marshal.SizeOf(typeof(SecurityCapabilities)));
                Marshal.StructureToPtr(capabilities, securityCapabilities, false);
                if (!UpdateProcThreadAttribute(attributeList, 0, new IntPtr(ProcThreadAttributeSecurityCapabilities),
                    securityCapabilities, new IntPtr(Marshal.SizeOf(typeof(SecurityCapabilities))), IntPtr.Zero, IntPtr.Zero))
                    throw new Win32Exception(Marshal.GetLastWin32Error());

                handleList = Marshal.AllocHGlobal(IntPtr.Size * 3);
                Marshal.WriteIntPtr(handleList, 0, stdinHandle);
                Marshal.WriteIntPtr(handleList, IntPtr.Size, stdoutHandle);
                Marshal.WriteIntPtr(handleList, IntPtr.Size * 2, stderrHandle);
                if (!UpdateProcThreadAttribute(attributeList, 0, new IntPtr(ProcThreadAttributeHandleList),
                    handleList, new IntPtr(IntPtr.Size * 3), IntPtr.Zero, IntPtr.Zero))
                    throw new Win32Exception(Marshal.GetLastWin32Error());

                jobList = Marshal.AllocHGlobal(IntPtr.Size);
                Marshal.WriteIntPtr(jobList, job);
                if (!UpdateProcThreadAttribute(attributeList, 0, new IntPtr(ProcThreadAttributeJobList),
                    jobList, new IntPtr(IntPtr.Size), IntPtr.Zero, IntPtr.Zero))
                    throw new Win32Exception(Marshal.GetLastWin32Error());

                StartupInfoEx startupInfo = new StartupInfoEx();
                startupInfo.StartupInfo.cb = Marshal.SizeOf(typeof(StartupInfoEx));
                startupInfo.StartupInfo.dwFlags = StartfUseStdHandles;
                startupInfo.StartupInfo.hStdInput = stdinHandle;
                startupInfo.StartupInfo.hStdOutput = stdoutHandle;
                startupInfo.StartupInfo.hStdError = stderrHandle;
                startupInfo.lpAttributeList = attributeList;

                StringBuilder commandLine = new StringBuilder(Quote(executable));
                if (arguments != null) {
                    for (int i = 0; i < arguments.Length; i++) {
                        commandLine.Append(' ');
                        commandLine.Append(Quote(arguments[i]));
                    }
                }
                StringBuilder environmentBlock = new StringBuilder();
                if (environmentEntries == null || environmentEntries.Length == 0)
                    throw new InvalidOperationException("The isolated child environment must be explicitly allowlisted.");
                for (int i = 0; i < environmentEntries.Length; i++) {
                    if (environmentEntries[i] == null || environmentEntries[i].IndexOf('\0') >= 0)
                        throw new InvalidOperationException("The isolated child environment contains an invalid entry.");
                    environmentBlock.Append(environmentEntries[i]);
                    environmentBlock.Append('\0');
                }
                environmentBlock.Append('\0');
                environment = Marshal.StringToHGlobalUni(environmentBlock.ToString());

                if (!CreateProcess(executable, commandLine, IntPtr.Zero, IntPtr.Zero, true,
                    ExtendedStartupInfoPresent | CreateUnicodeEnvironment | CreateNoWindow,
                    environment, workingDirectory, ref startupInfo, out processInfo))
                    throw new Win32Exception(Marshal.GetLastWin32Error());
                processCreated = true;

                AppContainerProcessStartResult result = new AppContainerProcessStartResult();
                result.ProcessId = checked((int)processInfo.dwProcessId);
                result.JobHandle = job;
                job = IntPtr.Zero;
                return result;
            }
            catch {
                if (processCreated && processInfo.hProcess != IntPtr.Zero) {
                    try { TerminateAndWaitForJob(job, 1, 15000); } catch { }
                }
                throw;
            }
            finally {
                if (attributesInitialized) DeleteProcThreadAttributeList(attributeList);
                if (processInfo.hThread != IntPtr.Zero) CloseHandle(processInfo.hThread);
                if (processInfo.hProcess != IntPtr.Zero) CloseHandle(processInfo.hProcess);
                if (stdinHandle != IntPtr.Zero) CloseHandle(stdinHandle);
                if (stdoutHandle != IntPtr.Zero) CloseHandle(stdoutHandle);
                if (stderrHandle != IntPtr.Zero) CloseHandle(stderrHandle);
                if (job != IntPtr.Zero) { TerminateJobObject(job, 1); CloseHandle(job); }
                if (appSid != IntPtr.Zero) LocalFree(appSid);
                if (attributeList != IntPtr.Zero) Marshal.FreeHGlobal(attributeList);
                if (securityCapabilities != IntPtr.Zero) Marshal.FreeHGlobal(securityCapabilities);
                if (handleList != IntPtr.Zero) Marshal.FreeHGlobal(handleList);
                if (jobList != IntPtr.Zero) Marshal.FreeHGlobal(jobList);
                if (environment != IntPtr.Zero) Marshal.FreeHGlobal(environment);
            }
        }
    }
}
'@
}

function Assert-AutoresearchSandboxPath {
    param([Parameter(Mandatory)][string]$Path)

    $resolved = [System.IO.Path]::GetFullPath($Path)
    if (-not (Test-Path -LiteralPath $resolved -PathType Container)) {
        throw "Isolation access path is missing or is not a directory: '$resolved'."
    }
    $rootItem = Get-Item -LiteralPath $resolved -Force -ErrorAction Stop
    if (($rootItem.Attributes -band [System.IO.FileAttributes]::ReparsePoint) -ne 0) {
        throw "Isolation access path contains a reparse point and cannot be granted safely: '$resolved'."
    }
    foreach ($item in @(Get-ChildItem -LiteralPath $resolved -Force -Recurse -ErrorAction Stop)) {
        if (($item.Attributes -band [System.IO.FileAttributes]::ReparsePoint) -ne 0) {
            throw "Isolation access path contains a reparse point and cannot be granted safely: '$($item.FullName)'."
        }
    }
    return $resolved
}

function Invoke-AutoresearchAppContainerAcl {
    param(
        [Parameter(Mandatory)][ValidateSet('Grant','Remove')][string]$Action,
        [Parameter(Mandatory)][string]$Path,
        [Parameter(Mandatory)][string]$Sid,
        [ValidateSet('M','RX')][string]$Rights = 'RX'
    )

    $icacls = Join-Path $env:SystemRoot 'System32\icacls.exe'
    if (-not (Test-Path -LiteralPath $icacls -PathType Leaf)) {
        throw 'Windows icacls.exe is unavailable; training isolation cannot be configured.'
    }
    $resolved = [System.IO.Path]::GetFullPath($Path)
    $arguments = @($resolved)
    if ($Action -eq 'Grant') {
        $arguments += @('/grant',("*{0}:(OI)(CI){1}" -f $Sid,$Rights))
    } else {
        $arguments += @('/remove',("*{0}" -f $Sid))
    }
    $arguments += @('/T','/C','/Q')
    & $icacls @arguments 2>$null | Out-Null
    if ($LASTEXITCODE -ne 0) {
        throw "Windows could not $($Action.ToLowerInvariant()) the AppContainer access rule on '$resolved' (icacls exit $LASTEXITCODE)."
    }
}

function Initialize-AutoresearchIsolationSession {
    param([Parameter(Mandatory)][string]$RepoRootPath)

    if ($script:AutoresearchIsolationPoisoned) {
        throw 'Training isolation previously failed to roll back. Restart the launcher after reviewing the retained worktree and Windows ACL state.'
    }
    if ($null -ne $script:AutoresearchIsolationSession) {
        throw 'A training isolation session is already active in this launcher process.'
    }
    if (-not (Test-WindowsHost)) {
        throw 'Windows AppContainer isolation is unavailable on this host; training did not start.'
    }

    $repoRoot = [System.IO.Path]::GetFullPath($RepoRootPath)
    $venvPath = Join-Path $repoRoot '.venv'
    if (-not (Test-Path -LiteralPath (Join-Path $venvPath 'Scripts\python.exe') -PathType Leaf)) {
        throw "The project Python environment is missing at '$venvPath'; run the trusted preflight and retry."
    }
    $pyvenvConfig = Join-Path $venvPath 'pyvenv.cfg'
    if (-not (Test-Path -LiteralPath $pyvenvConfig -PathType Leaf)) {
        throw "The project Python environment metadata is missing at '$pyvenvConfig'; run the trusted preflight and retry."
    }
    $homeMatch = [regex]::Match([System.IO.File]::ReadAllText($pyvenvConfig), '(?im)^\s*home\s*=\s*(.+?)\s*$')
    if (-not $homeMatch.Success) {
        throw 'The project Python environment does not identify its base runtime; training isolation cannot allowlist it.'
    }
    $pythonHome = [System.IO.Path]::GetFullPath($homeMatch.Groups[1].Value.Trim())
    $localAppData = [Environment]::GetFolderPath([Environment+SpecialFolder]::LocalApplicationData)
    if ([string]::IsNullOrWhiteSpace($localAppData)) {
        throw 'Windows did not provide the current user LocalAppData path; training isolation cannot locate the dedicated data cache.'
    }
    if (-not (Test-Path -LiteralPath $localAppData -PathType Container)) {
        throw 'The current user LocalAppData directory is unavailable; training isolation cannot locate the dedicated data cache.'
    }
    $localAppDataItem = Get-Item -LiteralPath $localAppData -Force -ErrorAction Stop
    if (($localAppDataItem.Attributes -band [System.IO.FileAttributes]::ReparsePoint) -ne 0) {
        throw 'The current user LocalAppData directory is a reparse point; training isolation refuses to grant access through it.'
    }
    $cacheRoot = Join-Path $localAppData 'autoresearch'
    if (-not (Test-Path -LiteralPath $cacheRoot -PathType Container)) {
        New-Item -ItemType Directory -Path $cacheRoot -ErrorAction Stop | Out-Null
    }
    $cacheRoot = [System.IO.Path]::GetFullPath($cacheRoot)
    $requiredPaths = @(
        [pscustomobject]@{ Path = $venvPath; Rights = 'RX' },
        [pscustomobject]@{ Path = $pythonHome; Rights = 'RX' },
        [pscustomobject]@{ Path = $cacheRoot; Rights = 'M' }
    )
    $uniquePaths = @{}
    $verifiedPaths = @()
    foreach ($entry in $requiredPaths) {
        $resolved = Assert-AutoresearchSandboxPath -Path $entry.Path
        if (-not $uniquePaths.ContainsKey($resolved.ToUpperInvariant())) {
            $uniquePaths[$resolved.ToUpperInvariant()] = $true
            $verifiedPaths += [pscustomobject]@{ Path = $resolved; Rights = $entry.Rights }
        }
    }

    Initialize-AutoresearchAppContainerNative
    $profileName = 'autoresearch-' + [guid]::NewGuid().ToString('N')
    $sid = $null
    $grantedPaths = @()
    try {
        $sid = [Autoresearch.AppContainerNative]::CreateProfile($profileName)
        foreach ($entry in $verifiedPaths) {
            # Record before invoking icacls because it can partially apply a recursive grant.
            $grantedPaths += $entry.Path
            Invoke-AutoresearchAppContainerAcl -Action Grant -Path $entry.Path -Sid $sid -Rights $entry.Rights
        }
        $session = [pscustomobject]@{
            ProfileName = $profileName
            Sid = $sid
            RepoRoot = $repoRoot
            VenvPath = $venvPath
            PythonHome = $pythonHome
            CacheRoot = $cacheRoot
            GrantedPaths = $grantedPaths
            Active = $true
        }
        Write-Json -Level info -Message 'Configured autoresearch training AppContainer access' -Extra @{
            profile = $profileName
            appContainerSid = $sid
            grantedPaths = @($grantedPaths)
        }
        $script:AutoresearchIsolationSession = $session
        return $session
    } catch {
        $rollbackErrors = @()
        $rollbackPaths = @($grantedPaths | Select-Object -Unique)
        [Array]::Reverse($rollbackPaths)
        foreach ($path in $rollbackPaths) {
            try { Invoke-AutoresearchAppContainerAcl -Action Remove -Path $path -Sid $sid }
            catch { $rollbackErrors += $path }
        }
        if ($sid) {
            try { [Autoresearch.AppContainerNative]::DeleteProfile($profileName) }
            catch { $rollbackErrors += 'temporary AppContainer profile' }
        }
        if ($rollbackErrors.Count -gt 0) {
            $script:AutoresearchIsolationPoisoned = $true
            throw "Training isolation setup rollback was incomplete for profile '$profileName' (SID '$sid') on $($rollbackErrors -join ', '). No training process was started; review those Windows ACL entries before retrying."
        }
        throw "Training isolation setup failed before any training code ran: $($_.Exception.Message)"
    }
}

function Remove-AutoresearchIsolationSession {
    param([Parameter(Mandatory)][psobject]$Session)

    if (-not $Session.Active) { return }
    $errors = @()
    $cleanupPaths = @($Session.GrantedPaths | Select-Object -Unique)
    [Array]::Reverse($cleanupPaths)
    foreach ($path in $cleanupPaths) {
        try { Invoke-AutoresearchAppContainerAcl -Action Remove -Path $path -Sid $Session.Sid }
        catch { $errors += $path }
    }
    if ($errors.Count -eq 0) {
        try { [Autoresearch.AppContainerNative]::DeleteProfile($Session.ProfileName) }
        catch { $errors += 'temporary AppContainer profile' }
    }
    $Session.Active = $false
    if ($null -ne $script:AutoresearchIsolationSession -and
        $script:AutoresearchIsolationSession.ProfileName -ceq $Session.ProfileName) {
        $script:AutoresearchIsolationSession = $null
    }
    if ($errors.Count -gt 0) {
        $script:AutoresearchIsolationPoisoned = $true
        throw "Training isolation cleanup failed for profile '$($Session.ProfileName)' (SID '$($Session.Sid)') on $($errors -join ', '). No further training will start in this launcher process; review those Windows ACL entries before retrying."
    }
}

function Get-AutoresearchTrainingEnvironment {
    param(
        [Parameter(Mandatory)][psobject]$Session,
        [Parameter(Mandatory)][string]$WorktreePath,
        [Parameter(Mandatory)][string]$SandboxRuntimePath
    )

    $worktree = [System.IO.Path]::GetFullPath($WorktreePath)
    $runtime = [System.IO.Path]::GetFullPath($SandboxRuntimePath)
    $tempPath = Join-Path $runtime 'tmp'
    $uvCache = Join-Path $runtime 'uv-cache'
    $pythonUser = Join-Path $runtime 'python-user'
    foreach ($path in @($tempPath,$uvCache,$pythonUser)) {
        if (Test-Path -LiteralPath $path) {
            throw "Training sandbox runtime path already exists; refusing to reuse it: '$path'."
        }
        New-Item -ItemType Directory -Path $path -ErrorAction Stop | Out-Null
    }
    $pathEntries = @(
        (Join-Path $runtime 'bin'),
        (Join-Path $Session.VenvPath 'Scripts'),
        $Session.PythonHome,
        (Join-Path $Session.VenvPath 'Lib\site-packages\torch\lib'),
        (Join-Path $env:SystemRoot 'System32'),
        $env:SystemRoot
    ) | Where-Object { -not [string]::IsNullOrWhiteSpace($_) }
    $environment = [ordered]@{
        SystemRoot = $env:SystemRoot
        WINDIR = $env:SystemRoot
        PATH = ($pathEntries -join ';')
        USERPROFILE = $worktree
        LOCALAPPDATA = $Session.CacheRoot
        TEMP = $tempPath
        TMP = $tempPath
        PYTHONNOUSERSITE = '1'
        PYTHONUSERBASE = $pythonUser
        PYTHONUTF8 = '1'
        PYTHONIOENCODING = 'utf-8'
        UV_PROJECT_ENVIRONMENT = $Session.VenvPath
        UV_CACHE_DIR = $uvCache
        UV_NO_SYNC = '1'
        UV_OFFLINE = '1'
        AUTORESEARCH_CACHE_DIR = $Session.CacheRoot
    }
    return $environment
}

function Start-AutoresearchAppContainerProcess {
    param(
        [Parameter(Mandatory)][psobject]$Session,
        [Parameter(Mandatory)][string]$ExecutablePath,
        [Parameter(Mandatory)][string[]]$Arguments,
        [Parameter(Mandatory)][string]$WorkingDirectory,
        [Parameter(Mandatory)][System.Collections.IDictionary]$Environment,
        [Parameter(Mandatory)][string]$StdoutPath,
        [Parameter(Mandatory)][string]$StderrPath
    )

    Initialize-AutoresearchAppContainerNative
    $executable = [System.IO.Path]::GetFullPath($ExecutablePath)
    if (-not (Test-Path -LiteralPath $executable -PathType Leaf)) {
        throw "The isolated training executable is missing: '$executable'."
    }
    $working = [System.IO.Path]::GetFullPath($WorkingDirectory)
    $envEntries = @(
        foreach ($name in @($Environment.Keys | Sort-Object)) {
            $value = [string]$Environment[$name]
            if ($name -notmatch '^[A-Za-z_][A-Za-z0-9_]*$' -or $value.Contains([char]0)) {
                throw 'The isolated training environment contains an invalid entry.'
            }
            '{0}={1}' -f $name,$value
        }
    )
    if (@($envEntries | Where-Object { $_ -match '^(?i:OPENAI_API_KEY|ANTHROPIC_API_KEY|AZURE_OPENAI_API_KEY|API_KEY|AWS_SECRET_ACCESS_KEY)=' }).Count -gt 0) {
        throw 'Provider credentials are not allowed in the isolated training environment.'
    }
    $nativeResult = [Autoresearch.AppContainerNative]::Start(
        $Session.Sid, $executable, $Arguments, $working, [string[]]$envEntries, $StdoutPath, $StderrPath
    )
    try {
        $process = [System.Diagnostics.Process]::GetProcessById($nativeResult.ProcessId)
    } catch {
        try { [void][Autoresearch.AppContainerNative]::TerminateAndWaitForJob($nativeResult.JobHandle, 1, 15000) } catch { }
        [void][Autoresearch.AppContainerNative]::CloseHandle($nativeResult.JobHandle)
        throw 'Windows created the isolated process but the launcher could not monitor it; the job was terminated and the candidate was retained.'
    }
    return [pscustomobject]@{ Process = $process; JobHandle = $nativeResult.JobHandle }
}

function Start-AutoresearchTrainingChild {
    param(
        [Parameter(Mandatory)][psobject]$Session,
        [Parameter(Mandatory)][string]$WorktreePath,
        [Parameter(Mandatory)][string]$CheckpointRoot,
        [Parameter(Mandatory)][string]$StdoutPath,
        [Parameter(Mandatory)][string]$StderrPath
    )

    if (-not $Session.Active) { throw 'Training isolation session is not active.' }
    $worktree = Assert-AutoresearchSandboxPath -Path $WorktreePath
    $sandboxRuntime = Join-Path $worktree '.autoresearch-sandbox'
    if (Test-Path -LiteralPath $sandboxRuntime) {
        throw "Training sandbox runtime path already exists; refusing to reuse it: '$sandboxRuntime'."
    }
    $granted = $false
    try {
        Invoke-AutoresearchAppContainerAcl -Action Grant -Path $worktree -Sid $Session.Sid -Rights M
        $granted = $true
        New-Item -ItemType Directory -Path $sandboxRuntime -ErrorAction Stop | Out-Null
        $uvCommand = Get-Command -Name uv -CommandType Application -ErrorAction Stop | Select-Object -First 1
        if (-not $uvCommand.Source -or -not (Test-Path -LiteralPath $uvCommand.Source -PathType Leaf)) {
            throw 'The trusted uv executable could not be resolved for isolated training.'
        }
        $runtimeBin = Join-Path $sandboxRuntime 'bin'
        New-Item -ItemType Directory -Path $runtimeBin -ErrorAction Stop | Out-Null
        $uvPath = Join-Path $runtimeBin 'uv.exe'
        Copy-Item -LiteralPath $uvCommand.Source -Destination $uvPath -ErrorAction Stop
        $environment = Get-AutoresearchTrainingEnvironment -Session $Session `
            -WorktreePath $worktree -SandboxRuntimePath $sandboxRuntime
        $checkpointPath = [System.IO.Path]::GetFullPath($CheckpointRoot)
        if (-not $checkpointPath.StartsWith($worktree.TrimEnd([char[]]@('\','/')) + [System.IO.Path]::DirectorySeparatorChar,
                [StringComparison]::OrdinalIgnoreCase)) {
            throw 'Training checkpoint output must remain inside the approved iteration worktree.'
        }
        if (Test-Path -LiteralPath $checkpointPath) {
            throw "Training checkpoint staging path already exists; refusing to reuse it: '$checkpointPath'."
        }
        New-Item -ItemType Directory -Path $checkpointPath -Force:$false -ErrorAction Stop | Out-Null
        $arguments = @('run','--offline','--no-sync','train.py','--checkpoint-root',$checkpointPath)
        $started = Start-AutoresearchAppContainerProcess -Session $Session -ExecutablePath $uvPath `
            -Arguments $arguments -WorkingDirectory $worktree -Environment $environment `
            -StdoutPath $StdoutPath -StderrPath $StderrPath
        return [pscustomobject]@{
            Process = $started.Process
            JobHandle = $started.JobHandle
            Session = $Session
            WorktreePath = $worktree
            WorktreeAclGranted = $true
            Completed = $false
        }
    } catch {
        if ($granted) {
            try { Invoke-AutoresearchAppContainerAcl -Action Remove -Path $worktree -Sid $Session.Sid }
            catch {
                $script:AutoresearchIsolationPoisoned = $true
                $failure = [System.InvalidOperationException]::new(
                    "Training isolation setup failed and worktree ACL rollback was incomplete. No training process was started; the candidate was retained. Review the Windows ACL state before retrying.",
                    $_.Exception
                )
                $failure.Data['AutoresearchIsolationCleanupFailure'] = $true
                throw $failure
            }
        }
        throw "Training isolation could not start the approved candidate. No unrestricted fallback ran. Candidate worktree retained at '$worktree': $($_.Exception.Message)"
    }
}

function Complete-AutoresearchTrainingChild {
    param([Parameter(Mandatory)][psobject]$Child)

    if ($Child.Completed) { return }
    $cleanupErrors = @()
    if ($Child.JobHandle -ne [IntPtr]::Zero) {
        try {
            if (-not [Autoresearch.AppContainerNative]::TerminateAndWaitForJob($Child.JobHandle, 0, 15000)) {
                throw 'Windows did not confirm that every process in the training job had exited.'
            }
        } catch { $cleanupErrors += 'training process job' }
        finally {
            [void][Autoresearch.AppContainerNative]::CloseHandle($Child.JobHandle)
            $Child.JobHandle = [IntPtr]::Zero
        }
    }
    try {
        $Child.Process.Refresh()
        if (-not $Child.Process.HasExited -and -not $Child.Process.WaitForExit(5000)) {
            throw 'Windows did not confirm that the training process exited.'
        }
    } catch { $cleanupErrors += 'training process' }
    if ($Child.WorktreeAclGranted) {
        try {
            Invoke-AutoresearchAppContainerAcl -Action Remove -Path $Child.WorktreePath -Sid $Child.Session.Sid
            $Child.WorktreeAclGranted = $false
        } catch { $cleanupErrors += 'iteration worktree access rule' }
    }
    $Child.Completed = ($cleanupErrors.Count -eq 0)
    if ($cleanupErrors.Count -gt 0) {
        $script:AutoresearchIsolationPoisoned = $true
        throw "Training isolation cleanup could not confirm $($cleanupErrors -join ', '). The candidate worktree and checkpoint state were retained; no next iteration will start."
    }
}

function Move-AutoresearchIterationCheckpoints {
    param(
        [Parameter(Mandatory)][string]$WorktreePath,
        [Parameter(Mandatory)][string]$RepositoryRootPath
    )

    $stagingRoot = Join-Path $WorktreePath 'artifacts\checkpoints'
    if (-not (Test-Path -LiteralPath $stagingRoot -PathType Container)) { return 0 }
    $destinationRoot = Join-Path $RepositoryRootPath 'artifacts\checkpoints'
    if (-not (Test-Path -LiteralPath $destinationRoot -PathType Container)) {
        New-Item -ItemType Directory -Path $destinationRoot -Force:$false -ErrorAction Stop | Out-Null
    }
    $stagedRuns = @(Get-ChildItem -LiteralPath $stagingRoot -Directory -Force -ErrorAction Stop)
    $moved = 0
    foreach ($run in $stagedRuns) {
        if ($run.Name -notmatch '^run-[A-Za-z0-9][A-Za-z0-9._-]*$') {
            throw "Training produced an unexpected checkpoint directory '$($run.Name)'; the candidate worktree was retained."
        }
        $destination = Join-Path $destinationRoot $run.Name
        if (Test-Path -LiteralPath $destination) {
            throw "Checkpoint promotion would overwrite existing recovery data at '$destination'; the candidate worktree was retained."
        }
        Move-Item -LiteralPath $run.FullName -Destination $destination -ErrorAction Stop
        $moved++
    }
    return $moved
}

function Get-AutoresearchProcessTreeIds {
    param([Parameter(Mandatory)][int]$RootProcessId)

    if (-not ('Autoresearch.ProcessTreeNative' -as [type])) {
        Add-Type -TypeDefinition @'
using System;
using System.Collections.Generic;
using System.ComponentModel;
using System.Runtime.InteropServices;

namespace Autoresearch {
    public sealed class ProcessTreeEntry {
        public int ProcessId { get; private set; }
        public int ParentProcessId { get; private set; }

        public ProcessTreeEntry(int processId, int parentProcessId) {
            ProcessId = processId;
            ParentProcessId = parentProcessId;
        }
    }

    public static class ProcessTreeNative {
        private const uint TH32CS_SNAPPROCESS = 0x00000002;
        private const int ERROR_NO_MORE_FILES = 18;

        [StructLayout(LayoutKind.Sequential, CharSet = CharSet.Unicode)]
        private struct PROCESSENTRY32W {
            public uint dwSize;
            public uint cntUsage;
            public uint th32ProcessID;
            public UIntPtr th32DefaultHeapID;
            public uint th32ModuleID;
            public uint cntThreads;
            public uint th32ParentProcessID;
            public int pcPriClassBase;
            public uint dwFlags;
            [MarshalAs(UnmanagedType.ByValTStr, SizeConst = 260)]
            public string szExeFile;
        }

        [DllImport("kernel32.dll", SetLastError = true)]
        private static extern IntPtr CreateToolhelp32Snapshot(uint flags, uint processId);

        [DllImport("kernel32.dll", EntryPoint = "Process32FirstW", CharSet = CharSet.Unicode, ExactSpelling = true, SetLastError = true)]
        private static extern bool Process32First(IntPtr snapshot, ref PROCESSENTRY32W entry);

        [DllImport("kernel32.dll", EntryPoint = "Process32NextW", CharSet = CharSet.Unicode, ExactSpelling = true, SetLastError = true)]
        private static extern bool Process32Next(IntPtr snapshot, ref PROCESSENTRY32W entry);

        [DllImport("kernel32.dll", SetLastError = true)]
        private static extern bool CloseHandle(IntPtr handle);

        public static ProcessTreeEntry[] GetProcesses() {
            IntPtr snapshot = CreateToolhelp32Snapshot(TH32CS_SNAPPROCESS, 0);
            if (snapshot == new IntPtr(-1)) {
                throw new Win32Exception(Marshal.GetLastWin32Error());
            }

            try {
                var entries = new List<ProcessTreeEntry>();
                var entry = new PROCESSENTRY32W();
                entry.dwSize = (uint)Marshal.SizeOf(typeof(PROCESSENTRY32W));
                if (!Process32First(snapshot, ref entry)) {
                    throw new Win32Exception(Marshal.GetLastWin32Error());
                }

                do {
                    entries.Add(new ProcessTreeEntry(
                        unchecked((int)entry.th32ProcessID),
                        unchecked((int)entry.th32ParentProcessID)
                    ));
                    entry.dwSize = (uint)Marshal.SizeOf(typeof(PROCESSENTRY32W));
                } while (Process32Next(snapshot, ref entry));

                int error = Marshal.GetLastWin32Error();
                if (error != ERROR_NO_MORE_FILES) {
                    throw new Win32Exception(error);
                }
                return entries.ToArray();
            } finally {
                CloseHandle(snapshot);
            }
        }
    }
}
'@ -Language CSharp -ErrorAction Stop
    }

    $processes = @([Autoresearch.ProcessTreeNative]::GetProcesses())
    $childrenByParent = @{}
    foreach ($process in $processes) {
        $parentId = [int]$process.ParentProcessId
        if (-not $childrenByParent.ContainsKey($parentId)) {
            $childrenByParent[$parentId] = New-Object 'System.Collections.Generic.List[int]'
        }
        $childrenByParent[$parentId].Add([int]$process.ProcessId)
    }

    $descendantIds = New-Object 'System.Collections.Generic.HashSet[int]'
    $pendingIds = New-Object 'System.Collections.Generic.List[int]'
    $pendingIds.Add($RootProcessId)
    for ($index = 0; $index -lt $pendingIds.Count; $index++) {
        $parentId = $pendingIds[$index]
        if (-not $childrenByParent.ContainsKey($parentId)) { continue }
        foreach ($childId in $childrenByParent[$parentId]) {
            if ($childId -ne $RootProcessId -and $descendantIds.Add($childId)) {
                $pendingIds.Add($childId)
            }
        }
    }

    return @($descendantIds | Sort-Object)
}

function Stop-AutoresearchProcessTree {
    param(
        [Parameter(Mandatory)][System.Diagnostics.Process]$Process,
        [ValidateRange(1, 120)][int]$WaitTimeoutSeconds = 15
    )

    $rootProcessId = $Process.Id
    $observedProcesses = @{}
    $verificationAvailable = $true
    $taskkillExitCode = $null
    $initialDescendantIds = @()

    try {
        $initialDescendantIds = @(Get-AutoresearchProcessTreeIds -RootProcessId $rootProcessId)
    } catch {
        $verificationAvailable = $false
    }

    foreach ($processId in $initialDescendantIds) {
        try {
            $descendant = [System.Diagnostics.Process]::GetProcessById([int]$processId)
            if ($descendant.HasExited) {
                $descendant.Dispose()
            } else {
                $observedProcesses[[int]$processId] = $descendant
            }
        } catch {
            # A process that exited between the process snapshot and OpenProcess
            # no longer needs termination. Descendants are tracked separately.
        }
    }

    try {
        $taskkillPath = Join-Path $env:SystemRoot 'System32\taskkill.exe'
        if (-not $Process.HasExited -and (Test-Path -LiteralPath $taskkillPath -PathType Leaf)) {
            try {
                & $taskkillPath /PID $rootProcessId /T /F 2>&1 | Out-Null
                $taskkillExitCode = $LASTEXITCODE
            } catch {
                $taskkillExitCode = -1
            }
        }

        $deadline = [DateTime]::UtcNow.AddSeconds($WaitTimeoutSeconds)
        $lastTreeIds = @()
        do {
            try {
                $lastTreeIds = @(Get-AutoresearchProcessTreeIds -RootProcessId $rootProcessId)
            } catch {
                $verificationAvailable = $false
                $lastTreeIds = @()
            }

            foreach ($processId in $lastTreeIds) {
                if ($observedProcesses.ContainsKey([int]$processId)) { continue }
                try {
                    $descendant = [System.Diagnostics.Process]::GetProcessById([int]$processId)
                    if ($descendant.HasExited) {
                        $descendant.Dispose()
                    } else {
                        $observedProcesses[[int]$processId] = $descendant
                    }
                } catch {
                    # A process that exited between the process snapshot and OpenProcess
                    # no longer needs termination. A still-listed PID remains in
                    # lastTreeIds and will keep verification from succeeding.
                }
            }

            if (-not $Process.HasExited) {
                try { $Process.Kill() } catch { }
            }
            foreach ($descendant in @($observedProcesses.Values)) {
                try {
                    if (-not $descendant.HasExited) { $descendant.Kill() }
                } catch { }
            }

            $remainingProcessIds = New-Object 'System.Collections.Generic.List[int]'
            try {
                if (-not $Process.HasExited) { $remainingProcessIds.Add($rootProcessId) }
            } catch {
                $verificationAvailable = $false
                $remainingProcessIds.Add($rootProcessId)
            }
            foreach ($processId in @($observedProcesses.Keys)) {
                try {
                    if (-not $observedProcesses[[int]$processId].HasExited) {
                        $remainingProcessIds.Add([int]$processId)
                    }
                } catch {
                    $verificationAvailable = $false
                    $remainingProcessIds.Add([int]$processId)
                }
            }
            foreach ($processId in $lastTreeIds) {
                if (-not $observedProcesses.ContainsKey([int]$processId) -and
                    -not $remainingProcessIds.Contains([int]$processId)) {
                    $remainingProcessIds.Add([int]$processId)
                }
            }

            if ($Process.HasExited -and $remainingProcessIds.Count -eq 0 -and
                $lastTreeIds.Count -eq 0 -and $verificationAvailable) {
                [void]$Process.WaitForExit()
                return [pscustomobject]@{
                    Succeeded            = $true
                    RootProcessId        = $rootProcessId
                    RemainingProcessIds  = @()
                    VerificationAvailable = $true
                    TaskkillExitCode     = $taskkillExitCode
                }
            }

            if ([DateTime]::UtcNow -ge $deadline) { break }
            Start-Sleep -Milliseconds 100
        } while ($true)

        $remaining = @($remainingProcessIds | Sort-Object -Unique)
        if ($remaining.Count -eq 0) { $remaining = @($rootProcessId) }
        return [pscustomobject]@{
            Succeeded             = $false
            RootProcessId         = $rootProcessId
            RemainingProcessIds   = $remaining
            VerificationAvailable = $verificationAvailable
            TaskkillExitCode      = $taskkillExitCode
        }
    } finally {
        foreach ($descendant in @($observedProcesses.Values)) {
            try { $descendant.Dispose() } catch { }
        }
    }
}

function Wait-AutoresearchProcess {
    param(
        [Parameter(Mandatory)][object]$Process,
        [Parameter(Mandatory)][ValidateRange(0, 2147483647)][int]$TimeoutMilliseconds,
        [switch]$MonitorIdlePolicy,
        [Parameter(DontShow)][scriptblock]$IdleStateProvider,
        [Parameter(DontShow)][scriptblock]$ProcessWaitProvider,
        [Parameter(DontShow)][scriptblock]$ProcessTreeStopper,
        [ValidateRange(1, 120)][int]$CleanupGraceSeconds = 15,
        [ValidateRange(1, 60000)][int]$IdleCheckIntervalMilliseconds = 1000
    )

    $stopwatch = [System.Diagnostics.Stopwatch]::StartNew()
    while ($stopwatch.ElapsedMilliseconds -lt $TimeoutMilliseconds) {
        $remainingMilliseconds = [math]::Max(1, $TimeoutMilliseconds - [int]$stopwatch.ElapsedMilliseconds)
        $waitMilliseconds = if ($MonitorIdlePolicy) {
            [math]::Min($IdleCheckIntervalMilliseconds, $remainingMilliseconds)
        } else {
            $remainingMilliseconds
        }

        $completed = if ($null -ne $ProcessWaitProvider) {
            [bool](& $ProcessWaitProvider $Process ([int]$waitMilliseconds))
        } else {
            [bool]$Process.WaitForExit([int]$waitMilliseconds)
        }
        if ($completed) {
            return [pscustomobject]@{
                Outcome            = 'completed'
                ExitCode           = $Process.ExitCode
                IdlePolicyStatus   = $null
                IdlePolicyReason   = $null
                IdleMinutes        = $null
                RemainingProcessIds = @()
            }
        }

        if ($MonitorIdlePolicy) {
            $eligibility = Get-IdlePolicyEligibility -Policy 'IdleOnly' -IdleMinutes 5 `
                -IdleStateProvider $IdleStateProvider
            if (-not $eligibility.Eligible) {
                try {
                    if ($Process.HasExited) {
                        return [pscustomobject]@{
                            Outcome             = 'completed'
                            ExitCode            = $Process.ExitCode
                            IdlePolicyStatus    = $null
                            IdlePolicyReason    = $null
                            IdleMinutes         = $null
                            RemainingProcessIds = @()
                        }
                    }
                } catch {
                    # Continue to fail-closed cleanup if exit state is unknown.
                }

                $termination = $null
                try {
                    if ($null -ne $ProcessTreeStopper) {
                        $termination = & $ProcessTreeStopper $Process $CleanupGraceSeconds
                    } else {
                        $termination = Stop-AutoresearchProcessTree -Process $Process `
                            -WaitTimeoutSeconds $CleanupGraceSeconds
                    }
                } catch {
                    $termination = [pscustomobject]@{
                        Succeeded = $false
                        RemainingProcessIds = @($Process.Id)
                    }
                }

                $remainingProcessIds = @()
                if ($null -ne $termination -and $termination.PSObject.Properties['RemainingProcessIds']) {
                    $remainingProcessIds = @($termination.RemainingProcessIds)
                }
                if ($null -eq $termination -or -not $termination.Succeeded) {
                    if ($remainingProcessIds.Count -eq 0) {
                        try { $remainingProcessIds = @($Process.Id) } catch { $remainingProcessIds = @() }
                    }
                    return [pscustomobject]@{
                        Outcome             = 'uncontained-process'
                        ExitCode            = $null
                        IdlePolicyStatus    = $eligibility.Status
                        IdlePolicyReason    = $eligibility.Reason
                        IdleMinutes         = $eligibility.IdleMinutes
                        RemainingProcessIds = $remainingProcessIds
                    }
                }

                return [pscustomobject]@{
                    Outcome             = if ($eligibility.Status -eq 'unavailable') { 'idle-state-unavailable' } else { 'idle-policy-activity' }
                    ExitCode            = $null
                    IdlePolicyStatus    = $eligibility.Status
                    IdlePolicyReason    = $eligibility.Reason
                    IdleMinutes         = $eligibility.IdleMinutes
                    RemainingProcessIds = @()
                }
            }
        }
    }

    try {
        if ($Process.HasExited) {
            return [pscustomobject]@{
                Outcome             = 'completed'
                ExitCode            = $Process.ExitCode
                IdlePolicyStatus    = $null
                IdlePolicyReason    = $null
                IdleMinutes         = $null
                RemainingProcessIds = @()
            }
        }
    } catch {
        # A timeout remains the safe outcome when process exit cannot be read.
    }

    return [pscustomobject]@{
        Outcome             = 'timeout'
        ExitCode            = $null
        IdlePolicyStatus    = $null
        IdlePolicyReason    = $null
        IdleMinutes         = $null
        RemainingProcessIds = @()
    }
}

function Invoke-AutoresearchIteration {
    param(
        [Parameter(Mandatory)][string]$RepoRootPath,
        [Parameter(Mandatory)][string]$ResultsPath,
        [int]$PerRunTimeoutMin = 10,
        [switch]$SkipAiEdit,
        [switch]$BaselineRun,
        [string]$ExperimentBranch,
        [switch]$MonitorIdlePolicy,
        [Parameter(DontShow)][scriptblock]$IdleStateProvider,
        [Parameter(DontShow)][scriptblock]$ProcessWaitProvider,
        [Parameter(DontShow)][scriptblock]$ProcessTreeStopper,
        [ValidateRange(1, 60000)][int]$IdleCheckIntervalMilliseconds = 1000
    )

    $usesAiEdit = -not $SkipAiEdit -and -not $BaselineRun
    if ($usesAiEdit) {
        Assert-AutoresearchGeneratedCodeReviewAvailable
    }

    $sourceRoot = [System.IO.Path]::GetFullPath(
        (Invoke-AutoresearchGit -GitArgs @('rev-parse','--show-toplevel') -Cwd $RepoRootPath)
    )
    if ([string]::IsNullOrWhiteSpace($ExperimentBranch)) {
        $experiment = New-AutoresearchExperimentBranch -RepoRootPath $sourceRoot
        $ExperimentBranch = $experiment.Name
    } else {
        $branchCheck = Invoke-Git -GitArgs @('check-ref-format','--branch',$ExperimentBranch) -Cwd $sourceRoot
        if ($branchCheck.ExitCode -ne 0) {
            throw "Invalid autoresearch experiment branch '$ExperimentBranch'."
        }
    }

    $branchRef = "refs/heads/$ExperimentBranch"
    $branchExists = Invoke-Git -GitArgs @('show-ref','--quiet','--verify',$branchRef) -Cwd $sourceRoot
    if ($branchExists.ExitCode -ne 0) {
        throw "Autoresearch experiment branch '$ExperimentBranch' does not exist."
    }
    $startCommit = Invoke-AutoresearchGit -GitArgs @('rev-parse','--verify',$branchRef) -Cwd $sourceRoot
    $worktreesRoot = Join-Path $sourceRoot 'worktrees'
    $createdWorktreesRoot = -not (Test-Path -LiteralPath $worktreesRoot -PathType Container)
    if ($createdWorktreesRoot) {
        New-Item -ItemType Directory -Path $worktreesRoot -Force | Out-Null
    }
    $worktreePath = Join-Path $worktreesRoot ("iteration-" + [guid]::NewGuid().ToString('N'))
    if (Test-Path -LiteralPath $worktreePath) {
        throw "Refusing to reuse existing autoresearch worktree path '$worktreePath'."
    }

    $description = if ($BaselineRun) { 'baseline' } else { 'autoresearch iteration' }
    $appliedEdit = $false
    $worktreeAdded = $false
    $worktreeRemoved = $false
    $iterCommit = $null
    $shortSha = '0000000'
    $status = 'crash'
    $keepCommit = $false
    $preserveWorktreeOnGitFailure = $false
    $preserveWorktreeForReview = $false
    $preserveWorktreeForUncontainedProcess = $false
    $preserveWorktreeForIsolation = $false
    $sandboxChild = $null
    $cleanupError = $null
    $isolationCleanupFailure = $false

    try {
        [void](Invoke-AutoresearchGit -GitArgs @('worktree','add',$worktreePath,$ExperimentBranch) -Cwd $sourceRoot)
        $worktreeAdded = $true

        # Edit step (skipped on the baseline run or when -NoAiEdit is set).
        if (-not $SkipAiEdit -and -not $BaselineRun) {
            $edit = Invoke-AiPoweredEdit -RepoRootPath $worktreePath -ResultsPath $ResultsPath
            if ($edit -is [System.Collections.IDictionary] -and
                $edit.Contains('DisclosureCancelled') -and [bool]$edit['DisclosureCancelled']) {
                $status = 'cancelled'
                Write-Json -Level info -Message 'AI provider request cancelled before training; no result row was added.'
                return @{
                    Commit = $null; ValBpb = 0.0; MemoryGb = 0.0; Status = $status
                    Description = $description; ExperimentBranch = $ExperimentBranch
                    WorktreePath = $worktreePath; ExitCode = $null
                }
            }
            if ($null -ne $edit) {
                if ($edit.Description) { $description = $edit.Description }
                if ($edit.NewContent) {
                    Set-Content -LiteralPath (Join-Path $worktreePath 'train.py') `
                        -Value $edit.NewContent -Encoding UTF8 -NoNewline
                    $appliedEdit = $true
                    Write-Json -Level info -Message 'Applied AI-proposed edit to train.py' -Extra @{ description = $description; experimentBranch = $ExperimentBranch }
                    try {
                        if (-not (Confirm-AutoresearchGeneratedCode -TrainPath (Join-Path $worktreePath 'train.py'))) {
                            throw 'Review was not approved.'
                        }
                    } catch {
                        $preserveWorktreeForReview = $true
                        throw [System.InvalidOperationException]::new(
                            "Model-generated training code was not approved; training did not run. Candidate worktree retained for review at '$worktreePath'.",
                            $_.Exception
                        )
                    }
                }
            }
            if (-not $appliedEdit) {
                Write-Json -Level info -Message 'No edit applied this iteration' -Extra @{ description = $description; experimentBranch = $ExperimentBranch }
            }
        }

        # Each worktree has its own index. Stage only train.py and fail closed
        # unless the branch advances to a commit containing the exact bytes
        # that will be passed to uv.
        try {
            [void](Invoke-AutoresearchGit -GitArgs @('add','--','train.py') -Cwd $worktreePath)
            [void](Invoke-AutoresearchGit -GitArgs @('-c','user.name=autoresearch','-c','user.email=autoresearch@local',
                'commit','--allow-empty','-m',("autoresearch: " + $description)) -Cwd $worktreePath)
            $iterCommit = Invoke-AutoresearchGit -GitArgs @('rev-parse','HEAD') -Cwd $worktreePath
            if ($iterCommit -notmatch '^(?:[0-9a-f]{40}|[0-9a-f]{64})$') {
                throw "Git command 'git rev-parse HEAD' did not return a full commit ID."
            }
            if ($iterCommit -ceq $startCommit) {
                throw "Git command 'git commit' succeeded without advancing HEAD from '$startCommit'."
            }

            $branchCommit = Invoke-AutoresearchGit -GitArgs @('rev-parse',$branchRef) -Cwd $sourceRoot
            if ($branchCommit -cne $iterCommit) {
                throw "Git command 'git commit' did not leave the experiment branch at the expected commit."
            }
            $parentCommit = Invoke-AutoresearchGit -GitArgs @('rev-parse',('{0}^' -f $iterCommit)) -Cwd $sourceRoot
            if ($parentCommit -cne $startCommit) {
                throw "Git command 'git commit' did not advance directly from the iteration starting commit."
            }

            $committedTrainBlob = Invoke-AutoresearchGit `
                -GitArgs @('rev-parse',('{0}:train.py' -f $iterCommit)) -Cwd $sourceRoot
            $worktreeTrainBlob = Invoke-AutoresearchGit `
                -GitArgs @('hash-object','--path=train.py','--','train.py') -Cwd $worktreePath
            if ($committedTrainBlob -cne $worktreeTrainBlob) {
                throw "Git command 'git commit' does not contain the exact train.py bytes that would run."
            }
        } catch {
            $preserveWorktreeOnGitFailure = $true
            $failure = [System.InvalidOperationException]::new(
                "$($_.Exception.Message) The edited worktree was retained for review at '$worktreePath'.",
                $_.Exception
            )
            $failure.Data['AutoresearchGitVerificationFailure'] = $true
            throw $failure
        }
        $shortSha = $iterCommit.Substring(0, 7)

        # Run training inside the same isolated worktree as the edit.
        $runLog = Join-Path $worktreePath 'run.log'
        $errFile = Join-Path $worktreePath 'run.err.log'
        $checkpointRoot = Join-Path $worktreePath 'artifacts\checkpoints'
        Write-Json -Level info -Message 'Iteration: starting uv run train.py' -Extra @{ commit = $shortSha; timeoutMin = $PerRunTimeoutMin; experimentBranch = $ExperimentBranch }
        Clear-ProviderApiKeyEnvironment
        try {
            $isolationSession = $script:AutoresearchIsolationSession
            if ($null -eq $isolationSession) {
                throw 'No active Windows isolation session exists for training.'
            }
            $sandboxChild = Start-AutoresearchTrainingChild -Session $isolationSession `
                -WorktreePath $worktreePath -CheckpointRoot $checkpointRoot `
                -StdoutPath $runLog -StderrPath $errFile
            $proc = $sandboxChild.Process
            Write-Json -Level info -Message 'Training child started with Windows AppContainer isolation' -Extra @{
                commit = $shortSha
                processId = $proc.Id
                isolation = 'windows-appcontainer'
                networkAccess = 'denied'
                inheritedHandleCount = 3
            }
        } catch {
            $preserveWorktreeForIsolation = $true
            $isolationCleanupFailure = $true
            $failure = [System.InvalidOperationException]::new(
                "Training isolation failed after review; no unrestricted process ran. Candidate worktree retained at '$worktreePath'. $($_.Exception.Message)",
                $_.Exception
            )
            $failure.Data['AutoresearchIsolationFailure'] = $true
            throw $failure
        }
        $waitResult = Wait-AutoresearchProcess -Process $proc `
            -TimeoutMilliseconds ([int]($PerRunTimeoutMin * 60 * 1000)) `
            -MonitorIdlePolicy:$MonitorIdlePolicy -IdleStateProvider $IdleStateProvider `
            -ProcessWaitProvider $ProcessWaitProvider -ProcessTreeStopper $ProcessTreeStopper `
            -CleanupGraceSeconds 15 -IdleCheckIntervalMilliseconds $IdleCheckIntervalMilliseconds

        try {
            Complete-AutoresearchTrainingChild -Child $sandboxChild
            $sandboxChild = $null
        } catch {
            $preserveWorktreeForIsolation = $true
            $failure = [System.InvalidOperationException]::new(
                "Training isolation cleanup failed; the candidate worktree and checkpoint state were retained at '$worktreePath'. $($_.Exception.Message)",
                $_.Exception
            )
            $failure.Data['AutoresearchIsolationFailure'] = $true
            throw $failure
        }

        if ($waitResult.Outcome -in @('idle-policy-activity', 'idle-state-unavailable')) {
            try { [void](Move-AutoresearchIterationCheckpoints -WorktreePath $worktreePath -RepositoryRootPath $sourceRoot) }
            catch {
                $preserveWorktreeForIsolation = $true
                throw "Checkpoint recovery could not be promoted safely; the candidate worktree was retained at '$worktreePath'. $($_.Exception.Message)"
            }
            $status = $waitResult.Outcome
            Write-Json -Level warn -Message "Idle-only policy stopped the iteration because $($waitResult.IdlePolicyReason)" -Extra @{
                status                 = $status
                idleMinutes            = $waitResult.IdleMinutes
                idlePolicyStatus       = $waitResult.IdlePolicyStatus
                cleanupGraceSeconds    = 15
                experimentBranch       = $ExperimentBranch
                checkpointRecovery     = 'preserved'
            }
            return @{
                Commit = $shortSha; ValBpb = 0.0; MemoryGb = 0.0; Status = $status
                Description = $description; ExperimentBranch = $ExperimentBranch
                WorktreePath = $worktreePath; ExitCode = $null
                IdlePolicyReason = $waitResult.IdlePolicyReason
            }
        }

        $killed = $false
        $exitCode = $null
        if ($waitResult.Outcome -in @('timeout', 'uncontained-process')) {
            if ($waitResult.Outcome -eq 'uncontained-process') {
                $termination = [pscustomobject]@{
                    Succeeded = $false
                    RemainingProcessIds = @($waitResult.RemainingProcessIds)
                }
            } else {
                try {
                    $termination = Stop-AutoresearchProcessTree -Process $proc
                } catch {
                    $termination = [pscustomobject]@{
                        Succeeded = $false
                        RemainingProcessIds = @($proc.Id)
                    }
                }
            }
            if (-not $termination.Succeeded) {
                $remainingProcessIds = @($termination.RemainingProcessIds)
                if ($remainingProcessIds.Count -eq 0) { $remainingProcessIds = @($proc.Id) }
                $pidList = ($remainingProcessIds -join ', ')
                $cleanupContext = if ($waitResult.Outcome -eq 'timeout') { 'Timeout' } else { 'Idle-policy' }
                $diagnostic = "$cleanupContext cleanup could not verify or terminate the training process tree. Remaining or unverified PID(s): $pidList. The worktree is retained and the autoresearch loop will stop."
                $preserveWorktreeForUncontainedProcess = $true
                $status = 'uncontained-process'
                try {
                    Write-Json -Level error -Message $diagnostic -Extra @{
                        status = $status
                        processIds = $remainingProcessIds
                    }
                    Write-Warning $diagnostic
                } catch {
                    $failure = [System.InvalidOperationException]::new($diagnostic, $_.Exception)
                    $failure.Data['AutoresearchUncontainedProcess'] = $true
                    throw $failure
                }
                return @{
                    Commit = $shortSha; ValBpb = 0.0; MemoryGb = 0.0; Status = $status
                    Description = $description; ExperimentBranch = $ExperimentBranch
                    WorktreePath = $worktreePath; ExitCode = $null
                    RemainingProcessIds = $remainingProcessIds
                }
            }
            if ($waitResult.Outcome -eq 'timeout') {
                $killed = $true
                $exitCode = $proc.ExitCode
                Write-Json -Level warn -Message 'Iteration exceeded per-run timeout; killed' -Extra @{ commit = $shortSha; experimentBranch = $ExperimentBranch }
            }
        } else {
            $exitCode = $waitResult.ExitCode
        }
        try { [void](Move-AutoresearchIterationCheckpoints -WorktreePath $worktreePath -RepositoryRootPath $sourceRoot) }
        catch {
            $preserveWorktreeForIsolation = $true
            throw "Checkpoint recovery could not be promoted safely; the candidate worktree was retained at '$worktreePath'. $($_.Exception.Message)"
        }
        [void](Invoke-CheckpointRetention -RepositoryRootPath $sourceRoot)
        # Merge stderr file into run.log so downstream parsing is unified.
        if (Test-Path -LiteralPath $errFile) {
            Get-Content -LiteralPath $errFile -ErrorAction SilentlyContinue | Add-Content -LiteralPath $runLog -Encoding UTF8
            Remove-Item -LiteralPath $errFile -Force -ErrorAction SilentlyContinue
        }
        $metrics = Read-RunLogMetrics -Path $runLog
        $valBpb  = $metrics.ValBpb
        $memGb   = if ($metrics.PeakVramMb -gt 0) { $metrics.PeakVramMb / 1024.0 } else { 0.0 }

        # Decide outcome.
        if (-not $killed -and $exitCode -eq 0 -and $valBpb -gt 0) {
            $best = Get-CurrentBestValBpb -Path $ResultsPath
            if ($BaselineRun -or $null -eq $best -or $valBpb -lt $best) {
                $status = 'keep'
            } else {
                $status = 'discard'
            }
        }

        Add-ResultsTsvRow -Path $ResultsPath -Commit $shortSha `
            -ValBpb $valBpb -MemoryGb $memGb -Status $status -Description $description
        $keepCommit = ($status -eq 'keep')

        Write-Json -Level info -Message 'Iteration finished' -Extra @{
            commit = $shortSha; exitCode = $exitCode; valBpb = $valBpb; memoryGb = $memGb; status = $status
            description = $description; experimentBranch = $ExperimentBranch
        }
    }
    finally {
        if ($null -ne $sandboxChild) {
            try {
                Complete-AutoresearchTrainingChild -Child $sandboxChild
                $sandboxChild = $null
            } catch {
                $preserveWorktreeForIsolation = $true
                $isolationCleanupFailure = $true
                $cleanupError = "Training isolation cleanup failed; the worktree and recovery state were retained at '$worktreePath'. $($_.Exception.Message)"
            }
        }

        if ($worktreeAdded -and -not $preserveWorktreeOnGitFailure -and -not $preserveWorktreeForReview -and -not $preserveWorktreeForUncontainedProcess -and -not $preserveWorktreeForIsolation) {
            $removeResult = Invoke-Git -GitArgs @('worktree','remove','--force',$worktreePath) -Cwd $sourceRoot
            if ($removeResult.ExitCode -eq 0) {
                $worktreeRemoved = $true
            } else {
                $cleanupError = "Unable to remove isolated autoresearch worktree '$worktreePath': $($removeResult.Output)"
            }
        }

        if ($worktreeRemoved -and -not $keepCommit -and -not $preserveWorktreeOnGitFailure -and -not $preserveWorktreeForReview -and -not $preserveWorktreeForUncontainedProcess -and -not $preserveWorktreeForIsolation) {
            $rewindResult = Invoke-Git -GitArgs @('branch','--force',$ExperimentBranch,$startCommit) -Cwd $sourceRoot
            if ($rewindResult.ExitCode -ne 0) {
                $cleanupError = "Unable to discard the isolated experiment branch '$ExperimentBranch': $($rewindResult.Output)"
            }
        }

        if ($createdWorktreesRoot -and (Test-Path -LiteralPath $worktreesRoot -PathType Container)) {
            $remaining = @(Get-ChildItem -LiteralPath $worktreesRoot -Force -ErrorAction SilentlyContinue)
            if ($remaining.Count -eq 0) {
                Remove-Item -LiteralPath $worktreesRoot -Force -ErrorAction SilentlyContinue
            }
        }

        if ($cleanupError) {
            if ($isolationCleanupFailure) {
                $failure = [System.InvalidOperationException]::new($cleanupError)
                $failure.Data['AutoresearchIsolationFailure'] = $true
                throw $failure
            }
            throw $cleanupError
        }
    }

    return @{ Commit = $shortSha; ExitCode = $exitCode; ValBpb = $valBpb; MemoryGb = $memGb; Status = $status; Description = $description; ExperimentBranch = $ExperimentBranch; WorktreePath = $worktreePath }
}

function Get-AutoresearchLoopLockIdentity {
    param([Parameter(Mandatory)][string]$RepoRootPath)

    $rootResult = Invoke-Git -GitArgs @('rev-parse','--show-toplevel') -Cwd $RepoRootPath
    if ($rootResult.ExitCode -ne 0 -or [string]::IsNullOrWhiteSpace($rootResult.Output)) {
        throw "Unable to resolve the repository root for the autoresearch loop lock (git rev-parse exited $($rootResult.ExitCode))."
    }

    $repositoryRoot = [System.IO.Path]::GetFullPath($rootResult.Output.Trim())
    $normalizedRoot = $repositoryRoot.TrimEnd([System.IO.Path]::DirectorySeparatorChar, [System.IO.Path]::AltDirectorySeparatorChar)
    $sha256 = [System.Security.Cryptography.SHA256]::Create()
    try {
        $rootBytes = [System.Text.Encoding]::UTF8.GetBytes($normalizedRoot.ToUpperInvariant())
        $hashBytes = $sha256.ComputeHash($rootBytes)
        $rootHash = [System.BitConverter]::ToString($hashBytes).Replace('-', '')
    } finally {
        $sha256.Dispose()
    }

    return [pscustomobject]@{
        RepositoryRoot = $repositoryRoot
        MutexName      = "Global\myTech.Today.AutoresearchLoop.$rootHash"
        OwnerPath      = Join-Path ([System.IO.Path]::GetTempPath()) "myTech.Today-AutoresearchLoop-$rootHash.owner.json"
    }
}

function Read-AutoresearchLoopLockOwner {
    param([Parameter(Mandatory)][string]$Path)

    if (-not [System.IO.File]::Exists($Path)) { return $null }
    $stream = $null
    $reader = $null
    try {
        $share = [System.IO.FileShare]::ReadWrite -bor [System.IO.FileShare]::Delete
        $stream = [System.IO.File]::Open($Path, [System.IO.FileMode]::Open, [System.IO.FileAccess]::Read, $share)
        $reader = New-Object System.IO.StreamReader($stream, [System.Text.Encoding]::UTF8, $true)
        $json = $reader.ReadToEnd()
        if ([string]::IsNullOrWhiteSpace($json)) { return $null }
        $owner = $json | ConvertFrom-Json -ErrorAction Stop
        $ownerProcessId = 0
        if ([int]::TryParse([string]$owner.ProcessId, [ref]$ownerProcessId) -and $ownerProcessId -gt 0 -and
            -not [string]::IsNullOrWhiteSpace([string]$owner.ProcessStartTimeUtc)) {
            return $owner
        }
    } catch {
        return $null
    } finally {
        if ($null -ne $reader) {
            $reader.Dispose()
        } elseif ($null -ne $stream) {
            $stream.Dispose()
        }
    }
    return $null
}

function Format-AutoresearchLoopLockBusyMessage {
    param(
        [Parameter()][psobject]$Owner,
        [ValidateSet('RunLoop', 'RunNow')][string]$RequestedWorkload = 'RunLoop'
    )

    $requestedLabel = if ($RequestedWorkload -eq 'RunLoop') { 'loop' } else { 'RunNow' }

    if ($null -ne $Owner) {
        $startTime = [string]$Owner.ProcessStartTimeUtc
        if ($Owner.ProcessStartTimeUtc -is [DateTime]) {
            $startTime = $Owner.ProcessStartTimeUtc.ToUniversalTime().ToString('o')
        }
        if ([string]::IsNullOrWhiteSpace($startTime)) { $startTime = 'unknown start time' }
        $ownerWorkloadProperty = $Owner.PSObject.Properties['Workload']
        $ownerWorkload = if ($null -ne $ownerWorkloadProperty) { [string]$ownerWorkloadProperty.Value } else { '' }
        if ([string]::IsNullOrWhiteSpace($ownerWorkload)) { $ownerWorkload = 'an earlier launcher' }
        return "Autoresearch $requestedLabel busy: the repository lock is held; last recorded owner was $ownerWorkload (PID $($Owner.ProcessId), started $startTime). This invocation exited before starting its training workload or modifying run results."
    }
    return "Autoresearch $requestedLabel busy: another process holds the repository lock. This invocation exited before starting its training workload or modifying run results."
}

function Enter-AutoresearchLoopLock {
    param(
        [Parameter(Mandatory)][string]$RepoRootPath,
        [ValidateSet('RunLoop', 'RunNow')][string]$Workload = 'RunLoop'
    )

    $identity = Get-AutoresearchLoopLockIdentity -RepoRootPath $RepoRootPath
    $mutex = [System.Threading.Mutex]::new($false, $identity.MutexName)
    $acquired = $false
    $abandoned = $false
    try {
        $acquired = $mutex.WaitOne(0)
    } catch [System.Threading.AbandonedMutexException] {
        # Windows grants ownership when it reports abandonment. This kernel
        # state, not a PID check or timeout, is the stale-owner authority.
        $acquired = $true
        $abandoned = $true
    } catch {
        $mutex.Dispose()
        throw
    }

    if (-not $acquired) {
        try {
            $owner = Read-AutoresearchLoopLockOwner -Path $identity.OwnerPath
            return [pscustomobject]@{
                Acquired                 = $false
                Mutex                    = $null
                MutexName                = $identity.MutexName
                OwnerPath                = $identity.OwnerPath
                Owner                    = $owner
                PreviousOwner            = $null
                RecoveredStaleOwner      = $false
                RepositoryRoot           = $identity.RepositoryRoot
            }
        } finally {
            $mutex.Dispose()
        }
    }

    $previousOwner = Read-AutoresearchLoopLockOwner -Path $identity.OwnerPath
    $recoveredStaleOwner = $abandoned
    if (-not $recoveredStaleOwner -and $null -ne $previousOwner) {
        # Once WaitOne has granted this mutex, the prior record can describe a
        # dead process even when Windows has already removed the old mutex
        # object. PID plus process start time detects that stale record; it is
        # never used to take a lock from a process that still owns the mutex.
        $previousStartTimeTicks = [long]0
        $hasPreviousStartTime = [long]::TryParse(
            [string]$previousOwner.ProcessStartTimeUtcTicks,
            [ref]$previousStartTimeTicks
        )
        $previousProcess = Get-Process -Id ([int]$previousOwner.ProcessId) -ErrorAction SilentlyContinue
        if ($null -eq $previousProcess -or -not $hasPreviousStartTime) {
            $recoveredStaleOwner = $true
        } else {
            try {
                if ($previousProcess.StartTime.ToUniversalTime().Ticks -ne $previousStartTimeTicks) {
                    $recoveredStaleOwner = $true
                }
            } catch {
                $recoveredStaleOwner = $true
            }
        }
    }
    $temporaryPath = "$($identity.OwnerPath).$PID.$([guid]::NewGuid().ToString('N')).tmp"
    try {
        $process = Get-Process -Id $PID -ErrorAction Stop
        $processStartTimeUtc = $process.StartTime.ToUniversalTime()
        $owner = [pscustomobject]@{
            ProcessId            = [int]$PID
            ProcessStartTimeUtc  = $processStartTimeUtc.ToString('o')
            ProcessStartTimeUtcTicks = [long]$processStartTimeUtc.Ticks
            Workload             = $Workload
            RepositoryRoot       = $identity.RepositoryRoot
        }
        $utf8 = New-Object System.Text.UTF8Encoding($false)
        [System.IO.File]::WriteAllText($temporaryPath, ($owner | ConvertTo-Json -Compress), $utf8)
        if ([System.IO.File]::Exists($identity.OwnerPath)) {
            [System.IO.File]::Delete($identity.OwnerPath)
        }
        # The mutex is the lock. A busy observer may briefly see no diagnostic
        # owner record between these operations and will still fail closed.
        [System.IO.File]::Move($temporaryPath, $identity.OwnerPath)
        return [pscustomobject]@{
            Acquired                 = $true
            Mutex                    = $mutex
            MutexName                = $identity.MutexName
            OwnerPath                = $identity.OwnerPath
            Owner                    = $owner
            PreviousOwner            = $previousOwner
            RecoveredStaleOwner      = $recoveredStaleOwner
            RepositoryRoot           = $identity.RepositoryRoot
        }
    } catch {
        try {
            if ([System.IO.File]::Exists($temporaryPath)) {
                [System.IO.File]::Delete($temporaryPath)
            }
        } catch { }
        try {
            $mutex.ReleaseMutex()
        } finally {
            $mutex.Dispose()
        }
        throw
    }
}

function Exit-AutoresearchLoopLock {
    param([Parameter(Mandatory)][psobject]$Lock)

    if (-not $Lock.Acquired -or $null -eq $Lock.Mutex) { return }
    try {
        $recordedOwner = Read-AutoresearchLoopLockOwner -Path $Lock.OwnerPath
        $recordedStartTimeTicks = [long]0
        $hasRecordedStartTime = $null -ne $recordedOwner -and [long]::TryParse(
            [string]$recordedOwner.ProcessStartTimeUtcTicks,
            [ref]$recordedStartTimeTicks
        )
        if ($hasRecordedStartTime -and
            $recordedOwner.ProcessId -eq $Lock.Owner.ProcessId -and
            $recordedStartTimeTicks -eq $Lock.Owner.ProcessStartTimeUtcTicks) {
            [System.IO.File]::Delete($Lock.OwnerPath)
        }
    } catch {
        # The metadata is diagnostic; the named mutex alone controls access.
    } finally {
        try {
            $Lock.Mutex.ReleaseMutex()
        } finally {
            $Lock.Mutex.Dispose()
        }
    }
}

function Acquire-AutoresearchActionLock {
    param([Parameter(Mandatory)][ValidateSet('RunLoop', 'RunNow')][string]$Workload)
    $workloadLabel = if ($Workload -eq 'RunLoop') { 'loop' } else { 'RunNow' }

    if ($null -ne $Script:AutoresearchLoopLock -and $Script:AutoresearchLoopLock.Acquired) {
        return 0
    }

    try {
        $lock = Enter-AutoresearchLoopLock -RepoRootPath $RepoRoot -Workload $Workload
    } catch {
        [Console]::Error.WriteLine("Autoresearch $workloadLabel could not acquire the repository lock: $($_.Exception.Message)")
        return 1
    }

    if (-not $lock.Acquired) {
        Write-Host (Format-AutoresearchLoopLockBusyMessage -Owner $lock.Owner -RequestedWorkload $Workload) -ForegroundColor Yellow
        return 2
    }

    $Script:AutoresearchLoopLock = $lock
    return 0
}

function Get-AutoresearchLoopTime {
    return [DateTime]::UtcNow
}

function Get-AutoresearchLoopBackoffDelayMilliseconds {
    param([Parameter(Mandatory)][ValidateRange(1, 2147483647)][int]$ConsecutiveFailureCount)

    $exponent = [Math]::Min(($ConsecutiveFailureCount - 1), 4)
    $delay = [Math]::Min(60000.0, (5000.0 * [Math]::Pow(2.0, $exponent)))
    return [int]$delay
}

function Start-AutoresearchLoopSleep {
    param([Parameter(Mandatory)][ValidateRange(1, 60000)][int]$Milliseconds)

    Start-Sleep -Milliseconds $Milliseconds
}

function Wait-AutoresearchLoopBackoff {
    param(
        [Parameter(Mandatory)][ValidateRange(1, 2147483647)][int]$ConsecutiveFailureCount,
        [Parameter(Mandatory)][DateTime]$Deadline
    )

    $delayMilliseconds = Get-AutoresearchLoopBackoffDelayMilliseconds -ConsecutiveFailureCount $ConsecutiveFailureCount
    if ($Deadline -ne [DateTime]::MaxValue) {
        $remainingMilliseconds = ($Deadline - (Get-AutoresearchLoopTime)).TotalMilliseconds
        if ($remainingMilliseconds -le 0) { return 0 }
        $delayMilliseconds = [int][Math]::Min($delayMilliseconds, [Math]::Ceiling($remainingMilliseconds))
    }

    if ($delayMilliseconds -gt 0) {
        Start-AutoresearchLoopSleep -Milliseconds $delayMilliseconds
    }
    return $delayMilliseconds
}

function Write-AutoresearchLoopTerminalSummary {
    param(
        [Parameter(Mandatory)][string]$TerminalStatus,
        [Parameter(Mandatory)][int]$ExitCode,
        [Parameter(Mandatory)][int]$AttemptedIterations,
        [Parameter(Mandatory)][int]$SuccessfulIterations,
        [Parameter(Mandatory)][int]$FailedIterations,
        [Parameter(Mandatory)][int]$ConsecutiveFailureCount,
        [Parameter(Mandatory)][int]$FailureThreshold,
        [AllowEmptyString()][string]$ExperimentBranch
    )

    $level = if ($ExitCode -eq 0) { 'info' } else { 'error' }
    Write-Json -Level $level -Message "Autoresearch loop finished with status '$TerminalStatus'." -Extra @{
        status                    = $TerminalStatus
        exitCode                  = $ExitCode
        attemptedIterations       = $AttemptedIterations
        successfulIterations      = $SuccessfulIterations
        failedIterations          = $FailedIterations
        consecutiveFailures       = $ConsecutiveFailureCount
        consecutiveFailureLimit   = $FailureThreshold
        experimentBranch          = $ExperimentBranch
    }
}

function Invoke-AutoresearchLoopCore {
    param([Parameter(DontShow)][scriptblock]$IdleStateProvider)

    Assert-AutoresearchSourceCheckoutClean -RepoRootPath $RepoRoot
    $stamp = (Get-Date).ToString('yyyyMMdd-HHmmss')
    $Script:RunLogPath = Join-Path $LogDir "autoresearch-loop-$stamp.jsonl"
    New-Item -ItemType File -Path $Script:RunLogPath -Force | Out-Null

    if (-not $NoAiEdit) {
        Assert-AutoresearchGeneratedCodeReviewAvailable
    }

    $idleGateParameters = @{
        Policy             = $SchedulerPolicy
        IdleMinutes        = 5
        WaitTimeoutMinutes = 60
    }
    if ($null -ne $IdleStateProvider) {
        $idleGateParameters.IdleStateProvider = $IdleStateProvider
    }
    if (-not (Invoke-IdlePolicyGate @idleGateParameters)) {
        Write-AutoresearchLoopTerminalSummary -TerminalStatus 'idle-policy-skipped' -ExitCode 0 `
            -AttemptedIterations 0 -SuccessfulIterations 0 -FailedIterations 0 -ConsecutiveFailureCount 0 `
            -FailureThreshold $MaxConsecutiveIterationFailures -ExperimentBranch ''
        Limit-RunLogs
        return 0
    }

    $startEligibility = Get-IdlePolicyEligibility -Policy $SchedulerPolicy -IdleMinutes 5 `
        -IdleStateProvider $IdleStateProvider
    if (-not $startEligibility.Eligible) {
        $terminalStatus = if ($startEligibility.Status -eq 'unavailable') { 'idle-state-unavailable' } else { 'idle-policy-activity' }
        Write-Json -Level warn -Message "Idle-only policy stopped before loop setup because $($startEligibility.Reason)" -Extra @{
            policy       = $SchedulerPolicy
            status       = $terminalStatus
            idleMinutes  = $startEligibility.IdleMinutes
        }
        Write-AutoresearchLoopTerminalSummary -TerminalStatus $terminalStatus -ExitCode 0 `
            -AttemptedIterations 0 -SuccessfulIterations 0 -FailedIterations 0 -ConsecutiveFailureCount 0 `
            -FailureThreshold $MaxConsecutiveIterationFailures -ExperimentBranch ''
        Limit-RunLogs
        return 0
    }

    # Experiments then advance only this retained branch, never the user's
    # source branch or index.
    $experiment = New-AutoresearchExperimentBranch -RepoRootPath $RepoRoot
    $experimentBranch = $experiment.Name

    Set-WorkloadEnvironment

    $resultsPath = Join-Path $RepoRoot 'results.tsv'
    Initialize-ResultsTsv -Path $resultsPath

    $loopStartedAt = Get-AutoresearchLoopTime
    $deadline = if ($MaxLoopMinutes -gt 0) { $loopStartedAt.AddMinutes($MaxLoopMinutes) } else { [DateTime]::MaxValue }
    $null = Write-RunStartMetadata -Message 'Starting autoresearch loop' -Extra @{
        repoRoot                         = $RepoRoot
        runLog                           = $Script:RunLogPath
        resultsTsv                       = $resultsPath
        maxLoopMinutes                   = $MaxLoopMinutes
        maxConsecutiveIterationFailures  = $MaxConsecutiveIterationFailures
        retryBackoffBaseMilliseconds     = 5000
        retryBackoffMaximumMilliseconds  = 60000
        perRunTimeoutMinutes             = $PerRunTimeoutMinutes
        noAiEdit                         = [bool]$NoAiEdit
        experimentBranch                 = $experimentBranch
        schedulerPolicy                  = $SchedulerPolicy
        policySummary                    = (Get-SchedulerPolicyInfo -Policy $SchedulerPolicy).Summary
        deadline                         = if ($deadline -eq [DateTime]::MaxValue) { 'none' } else { $deadline.ToString('o') }
    }

    # Baseline iteration first if results.tsv is empty (only the header row).
    $hasBaseline = $false
    if (Test-Path -LiteralPath $resultsPath) {
        $rowCount = @(
            Get-Content -LiteralPath $resultsPath -Encoding UTF8 |
                Where-Object { $_ -and $_ -notmatch '^commit\t' }
        ).Count
        $hasBaseline = ($rowCount -gt 0)
    }
    $baselinePending = -not $hasBaseline
    $attemptedIterations = 0
    $successfulIterations = 0
    $failedIterations = 0
    $consecutiveFailures = 0

    while ($baselinePending -or ((Get-AutoresearchLoopTime) -lt $deadline)) {
        $iterationEligibility = Get-IdlePolicyEligibility -Policy $SchedulerPolicy -IdleMinutes 5 `
            -IdleStateProvider $IdleStateProvider
        if (-not $iterationEligibility.Eligible) {
            $terminalStatus = if ($iterationEligibility.Status -eq 'unavailable') { 'idle-state-unavailable' } else { 'idle-policy-activity' }
            Write-Json -Level warn -Message "Idle-only policy stopped before iteration $($attemptedIterations + 1) because $($iterationEligibility.Reason)" -Extra @{
                policy       = $SchedulerPolicy
                status       = $terminalStatus
                idleMinutes  = $iterationEligibility.IdleMinutes
                attemptedIterations  = $attemptedIterations
                experimentBranch     = $experimentBranch
            }
            Write-AutoresearchLoopTerminalSummary -TerminalStatus $terminalStatus -ExitCode 0 `
                -AttemptedIterations $attemptedIterations -SuccessfulIterations $successfulIterations `
                -FailedIterations $failedIterations -ConsecutiveFailureCount $consecutiveFailures `
                -FailureThreshold $MaxConsecutiveIterationFailures -ExperimentBranch $experimentBranch
            Limit-RunLogs
            return 0
        }

        $isBaselineRun = $baselinePending
        $baselinePending = $false
        $attemptedIterations++
        $iterationNumber = $attemptedIterations
        $iterationResult = $null
        $iterationErrorRecord = $null
        $iterationStatus = 'missing-result'
        $fatalExitCode = 0

        if ($isBaselineRun) {
            Write-Json -Level info -Message 'No baseline row in results.tsv; running baseline iteration' -Extra @{
                iteration = $iterationNumber
            }
        } else {
            Write-Json -Level info -Message "Autoresearch iteration #$iterationNumber starting"
        }

        try {
            $iterationParameters = @{
                RepoRootPath      = $RepoRoot
                ResultsPath       = $resultsPath
                PerRunTimeoutMin  = $PerRunTimeoutMinutes
                BaselineRun       = [bool]$isBaselineRun
                ExperimentBranch  = $experimentBranch
            }
            if (-not $isBaselineRun) {
                $iterationParameters.SkipAiEdit = [bool]$NoAiEdit
            }
            if ($SchedulerPolicy -eq 'IdleOnly') {
                $iterationParameters.MonitorIdlePolicy = $true
                if ($null -ne $IdleStateProvider) {
                    $iterationParameters.IdleStateProvider = $IdleStateProvider
                }
            }
            $iterationResult = Invoke-AutoresearchIteration @iterationParameters
        } catch {
            $iterationErrorRecord = $_
            $iterationException = $_.Exception
            $failureMessage = $iterationException.Message
            Write-Json -Level error -Message "Iteration #$iterationNumber raised: $failureMessage" -Extra @{
                baseline = [bool]$isBaselineRun
            }
            if ($iterationException.Data.Contains('AutoresearchGitVerificationFailure')) {
                $fatalExitCode = 1
                $iterationStatus = 'git-verification-failure'
            } elseif ($iterationException.Data.Contains('AutoresearchUncontainedProcess')) {
                $fatalExitCode = 3
                $iterationStatus = 'uncontained-process'
            } elseif ($iterationException.Data.Contains('AutoresearchIsolationFailure')) {
                $fatalExitCode = 5
                $iterationStatus = 'isolation-failure'
            } elseif ($iterationException.Data.Contains('AutoresearchAiPromptDisclosureFailure')) {
                $fatalExitCode = 1
                $iterationStatus = 'provider-disclosure-failure'
            }
        }

        if ($iterationResult -is [System.Collections.IDictionary]) {
            if ($iterationResult.Contains('Status') -and
                -not [string]::IsNullOrWhiteSpace([string]$iterationResult['Status'])) {
                $iterationStatus = [string]$iterationResult['Status']
            }
        } elseif ($null -ne $iterationResult) {
            $statusProperty = $iterationResult.PSObject.Properties['Status']
            if ($null -ne $statusProperty -and -not [string]::IsNullOrWhiteSpace([string]$statusProperty.Value)) {
                $iterationStatus = [string]$statusProperty.Value
            }
        }
        if ($iterationStatus -ceq 'uncontained-process') {
            $fatalExitCode = 3
        }

        if ($iterationStatus -ceq 'cancelled') {
            Write-AutoresearchLoopTerminalSummary -TerminalStatus 'cancelled' -ExitCode 0 `
                -AttemptedIterations $attemptedIterations -SuccessfulIterations $successfulIterations `
                -FailedIterations $failedIterations -ConsecutiveFailureCount $consecutiveFailures `
                -FailureThreshold $MaxConsecutiveIterationFailures -ExperimentBranch $experimentBranch
            Limit-RunLogs
            return 0
        }

        if ($iterationStatus -ceq 'provider-disclosure-failure') {
            Write-AutoresearchLoopTerminalSummary -TerminalStatus 'provider-disclosure-failure' -ExitCode 1 `
                -AttemptedIterations $attemptedIterations -SuccessfulIterations $successfulIterations `
                -FailedIterations $failedIterations -ConsecutiveFailureCount $consecutiveFailures `
                -FailureThreshold $MaxConsecutiveIterationFailures -ExperimentBranch $experimentBranch
            Limit-RunLogs
            return 1
        }

        if ($iterationStatus -in @('idle-policy-activity', 'idle-state-unavailable')) {
            Write-Json -Level warn -Message "Idle-only policy stopped the loop with status '$iterationStatus'." -Extra @{
                attemptedIterations = $attemptedIterations
                successfulIterations = $successfulIterations
                failedIterations = $failedIterations
                experimentBranch = $experimentBranch
            }
            Write-AutoresearchLoopTerminalSummary -TerminalStatus $iterationStatus -ExitCode 0 `
                -AttemptedIterations $attemptedIterations -SuccessfulIterations $successfulIterations `
                -FailedIterations $failedIterations -ConsecutiveFailureCount $consecutiveFailures `
                -FailureThreshold $MaxConsecutiveIterationFailures -ExperimentBranch $experimentBranch
            Limit-RunLogs
            return 0
        }

        if ($null -eq $iterationErrorRecord -and $iterationStatus -in @('keep', 'discard')) {
            $successfulIterations++
            $consecutiveFailures = 0
        } else {
            $failedIterations++
            $consecutiveFailures++
        }

        $outcomeLevel = if ($null -eq $iterationErrorRecord -and $iterationStatus -in @('keep', 'discard')) { 'info' } else { 'warn' }
        Write-Json -Level $outcomeLevel -Message "Iteration #$iterationNumber recorded as '$iterationStatus'." -Extra @{
            baseline             = [bool]$isBaselineRun
            attemptedIterations  = $attemptedIterations
            successfulIterations = $successfulIterations
            failedIterations     = $failedIterations
            consecutiveFailures  = $consecutiveFailures
            failureLimit         = $MaxConsecutiveIterationFailures
        }

        if ($fatalExitCode -ne 0) {
            $terminalStatus = switch ($fatalExitCode) {
                1 { 'git-verification-failure'; break }
                3 { 'uncontained-process'; break }
                5 { 'isolation-failure'; break }
                default { 'iteration-failure'; break }
            }
            Write-AutoresearchLoopTerminalSummary -TerminalStatus $terminalStatus -ExitCode $fatalExitCode `
                -AttemptedIterations $attemptedIterations -SuccessfulIterations $successfulIterations `
                -FailedIterations $failedIterations -ConsecutiveFailureCount $consecutiveFailures `
                -FailureThreshold $MaxConsecutiveIterationFailures -ExperimentBranch $experimentBranch
            Limit-RunLogs
            return $fatalExitCode
        }

        if ($consecutiveFailures -ge $MaxConsecutiveIterationFailures) {
            Write-Json -Level error -Message 'Consecutive iteration-failure limit reached; stopping autoresearch loop.' -Extra @{
                consecutiveFailures      = $consecutiveFailures
                consecutiveFailureLimit  = $MaxConsecutiveIterationFailures
            }
            Write-AutoresearchLoopTerminalSummary -TerminalStatus 'failure-threshold' -ExitCode 4 `
                -AttemptedIterations $attemptedIterations -SuccessfulIterations $successfulIterations `
                -FailedIterations $failedIterations -ConsecutiveFailureCount $consecutiveFailures `
                -FailureThreshold $MaxConsecutiveIterationFailures -ExperimentBranch $experimentBranch
            Limit-RunLogs
            return 4
        }

        if ($iterationStatus -cne 'keep' -and $iterationStatus -cne 'discard') {
            $backoffMilliseconds = Wait-AutoresearchLoopBackoff -ConsecutiveFailureCount $consecutiveFailures -Deadline $deadline
            Write-Json -Level warn -Message 'Waiting before retrying a failed autoresearch iteration.' -Extra @{
                delayMilliseconds     = $backoffMilliseconds
                consecutiveFailures   = $consecutiveFailures
                failureLimit          = $MaxConsecutiveIterationFailures
                attemptedIterations   = $attemptedIterations
            }
        }
    }

    Write-Json -Level info -Message 'Autoresearch loop deadline reached; exiting' -Extra @{
        attemptedIterations  = $attemptedIterations
        successfulIterations = $successfulIterations
        failedIterations     = $failedIterations
        experimentBranch     = $experimentBranch
    }
    if ($successfulIterations -eq 0) {
        Write-AutoresearchLoopTerminalSummary -TerminalStatus 'deadline-no-success' -ExitCode 4 `
            -AttemptedIterations $attemptedIterations -SuccessfulIterations $successfulIterations `
            -FailedIterations $failedIterations -ConsecutiveFailureCount $consecutiveFailures `
            -FailureThreshold $MaxConsecutiveIterationFailures -ExperimentBranch $experimentBranch
        Limit-RunLogs
        return 4
    }

    Write-AutoresearchLoopTerminalSummary -TerminalStatus 'deadline-complete' -ExitCode 0 `
        -AttemptedIterations $attemptedIterations -SuccessfulIterations $successfulIterations `
        -FailedIterations $failedIterations -ConsecutiveFailureCount $consecutiveFailures `
        -FailureThreshold $MaxConsecutiveIterationFailures -ExperimentBranch $experimentBranch
    Limit-RunLogs
    return 0
}

function Invoke-AutoresearchLoop {
    $existingLockVariable = Get-Variable -Scope Script -Name AutoresearchLoopLock -ErrorAction SilentlyContinue
    $lock = if ($null -ne $existingLockVariable) { $existingLockVariable.Value } else { $null }
    $ownsLock = $false
    if ($null -eq $lock -or -not $lock.Acquired) {
        $lock = Enter-AutoresearchLoopLock -RepoRootPath $RepoRoot
        if (-not $lock.Acquired) {
            Write-Host (Format-AutoresearchLoopLockBusyMessage -Owner $lock.Owner -RequestedWorkload 'RunLoop') -ForegroundColor Yellow
            return 2
        }
        $ownsLock = $true
    }

    try {
        if ($lock.RecoveredStaleOwner) {
            $recoveryDetails = @{ staleOwnerRecovered = $true }
            if ($null -ne $lock.PreviousOwner) {
                $recoveryDetails.staleOwnerProcessId = $lock.PreviousOwner.ProcessId
                $recoveryDetails.staleOwnerStartTimeUtc = $lock.PreviousOwner.ProcessStartTimeUtc
            }
            Write-Json -Level warn -Message 'Recovered a stale autoresearch repository lock owner' -Extra $recoveryDetails
        }
        Assert-AutoresearchSourceCheckoutClean -RepoRootPath $RepoRoot
        if (-not $NoAiEdit) { Assert-AutoresearchGeneratedCodeReviewAvailable }
        $isolationSession = Initialize-AutoresearchIsolationSession -RepoRootPath $RepoRoot
        try {
            return Invoke-AutoresearchLoopCore
        } finally {
            Remove-AutoresearchIsolationSession -Session $isolationSession
        }
    } finally {
        if ($ownsLock) {
            Exit-AutoresearchLoopLock -Lock $lock
        }
    }
}

function Get-PwshExePath {
    $commandNames = @('pwsh.exe', 'pwsh')
    if (Test-WindowsHost) {
        $commandNames += @('powershell.exe', 'powershell')
    }

    foreach ($commandName in $commandNames) {
        $candidates = @(Get-Command -Name $commandName -CommandType Application -ErrorAction SilentlyContinue)
        foreach ($candidate in $candidates) {
            $candidatePath = $candidate.Source
            if ([string]::IsNullOrWhiteSpace($candidatePath)) {
                $candidatePath = $candidate.Definition
            }
            if (-not [string]::IsNullOrWhiteSpace($candidatePath) -and
                (Test-Path -LiteralPath $candidatePath -PathType Leaf)) {
                return $candidatePath
            }
        }
    }

    $message = 'No compatible PowerShell executable was found. Install PowerShell 7 (pwsh.exe) or use Windows PowerShell 5.1 (powershell.exe), ' +
        'and ensure the executable is available on PATH before registering the task.'
    throw $message
}

function Get-ScheduleTimeOptions {
    param([Parameter(Mandatory)][string]$Frequency)
    switch ($Frequency) {
        'Hourly' { return ,@(':00',':10',':20',':30',':40',':50') }
        'Weekly' { return ,@('Sunday','Monday','Tuesday','Wednesday','Thursday','Friday','Saturday') }
        default  {
            $list = New-Object System.Collections.Generic.List[string]
            for ($h = 0; $h -lt 24; $h++) {
                foreach ($m in 0,15,30,45) { $list.Add(('{0:D2}:{1:D2}' -f $h, $m)) }
            }
            return ,$list.ToArray()
        }
    }
}

function Get-ScheduleTimeDefault {
    param([Parameter(Mandatory)][string]$Frequency)
    switch ($Frequency) {
        'Hourly' { return ':00' }
        'Weekly' { return 'Sunday' }
        default  { return '18:00' }
    }
}

function Test-ScheduleTime {
    param(
        [Parameter(Mandatory)][string]$Frequency,
        [Parameter(Mandatory)][AllowEmptyString()][string]$Value
    )
    $allowed = Get-ScheduleTimeOptions -Frequency $Frequency
    if ($allowed -notcontains $Value) {
        throw "ScheduleTime '$Value' is not valid for ScheduleFrequency '$Frequency'. Expected one of: $($allowed -join ', ')."
    }
}

function Get-TaskTrigger {
    Test-ScheduleTime -Frequency $ScheduleFrequency -Value $ScheduleTime
    switch ($ScheduleFrequency) {
        'Hourly' {
            $minute = [int]($ScheduleTime.TrimStart(':'))
            $startAt = ([DateTime]::Today).AddMinutes($minute)
            return New-ScheduledTaskTrigger -Once -At $startAt -RepetitionInterval (New-TimeSpan -Hours 1)
        }
        'Daily' {
            $startAt = ([DateTime]::Today).Add([TimeSpan]::Parse($ScheduleTime))
            return New-ScheduledTaskTrigger -Daily -At $startAt
        }
        'Weekly' {
            $startAt = ([DateTime]::Today).AddHours(3)
            return New-ScheduledTaskTrigger -Weekly -DaysOfWeek $ScheduleTime -At $startAt
        }
    }
}

function Get-SchedulerPolicyInfo {
    param([Parameter(Mandatory)][string]$Policy)
    switch ($Policy) {
        'Interactive' {
            return [pscustomobject]@{
                Name                  = 'Interactive'
                DisplayName           = 'Interactive'
                Summary               = 'Runs only while the current user is logged on. No idle wait window is applied.'
                LogonType             = 3
                LogonTypeName         = 'InteractiveToken'
                RequiresDesktopSession = $true
                UsesIdleGate          = $false
                IdleDuration          = $null
                IdleWaitTimeout       = $null
                StopOnIdleEnd         = $true
            }
        }
        'IdleOnly' {
            return [pscustomobject]@{
                Name                  = 'IdleOnly'
                DisplayName           = 'Idle-only interactive'
                Summary               = 'Requires 5 minutes of idle time before start. Task Scheduler idle-end stopping is enabled, and the launcher rechecks before each iteration and during training; activity or unavailable idle state stops the loop and triggers bounded process-tree cleanup. An unverified cleanup stops with exit code 3 and retains the worktree.'
                LogonType             = 3
                LogonTypeName         = 'InteractiveToken'
                RequiresDesktopSession = $true
                UsesIdleGate          = $true
                IdleDuration          = 'PT5M'
                IdleWaitTimeout       = 'PT1H'
                StopOnIdleEnd         = $true
            }
        }
        'Unattended' {
            return [pscustomobject]@{
                Name                  = 'Unattended'
                DisplayName           = 'Unattended'
                Summary               = 'Runs without an active desktop session by using S4U logon. No idle wait window is applied.'
                LogonType             = 2
                LogonTypeName         = 'S4U'
                RequiresDesktopSession = $false
                UsesIdleGate          = $false
                IdleDuration          = $null
                IdleWaitTimeout       = $null
                StopOnIdleEnd         = $true
            }
        }
    }
}

function Get-ScheduleTriggerSpec {
    param(
        [Parameter(Mandatory)][string]$Frequency,
        [Parameter(Mandatory)][AllowEmptyString()][string]$Value
    )
    Test-ScheduleTime -Frequency $Frequency -Value $Value
    switch ($Frequency) {
        'Hourly' {
            $minute = [int]($Value.TrimStart(':'))
            return [pscustomobject]@{
                Kind          = 'Hourly'
                StartBoundary = ([DateTime]::Today).AddMinutes($minute)
                Repetition    = 'PT1H'
            }
        }
        'Daily' {
            return [pscustomobject]@{
                Kind          = 'Daily'
                StartBoundary = ([DateTime]::Today).Add([TimeSpan]::Parse($Value))
                DaysInterval  = 1
            }
        }
        'Weekly' {
            return [pscustomobject]@{
                Kind          = 'Weekly'
                StartBoundary = ([DateTime]::Today).AddHours(3)
                DaysOfWeek    = ConvertTo-WeekdayMask -DayName $Value
                WeeksInterval = 1
            }
        }
    }
}

function ConvertTo-WeekdayMask {
    param([Parameter(Mandatory)][string]$DayName)
    switch ($DayName) {
        'Sunday'    { return 1 }
        'Monday'    { return 2 }
        'Tuesday'   { return 4 }
        'Wednesday' { return 8 }
        'Thursday'  { return 16 }
        'Friday'    { return 32 }
        'Saturday'  { return 64 }
        default {
            throw "Unsupported weekday '$DayName'."
        }
    }
}

function Get-TaskLauncherPlan {
    $powerShellPath = Get-PwshExePath
    $scriptPath = $Script:CanonicalScript
    $commonArgs = @(
        '-Provider', $Provider,
        '-Model', $Model,
        '-SchedulerPolicy', $SchedulerPolicy,
        '-MaxLoopMinutes', $MaxLoopMinutes,
        '-MaxConsecutiveIterationFailures', $MaxConsecutiveIterationFailures,
        '-PerRunTimeoutMinutes', $PerRunTimeoutMinutes
    )
    if ($Provider -eq 'ollama') {
        $commonArgs += @('-OllamaHost', $OllamaHost)
    }
    if ($NoAiEdit) {
        $commonArgs += '-NoAiEdit'
    }

    $childArgList = @('-NoProfile', '-ExecutionPolicy', 'Bypass', '-File', $scriptPath,
                      '-NoGui', '-RunLoop') + $commonArgs
    $taskArgList  = @('-NoProfile', '-ExecutionPolicy', 'Bypass', '-File', $scriptPath,
                      '-NoGui', '-TaskSupervisor') + $commonArgs
    $childArgs = Format-CommandLineArgumentList -Arguments $childArgList
    $taskArgs  = Format-CommandLineArgumentList -Arguments $taskArgList

    return [pscustomobject]@{
        PowerShellPath         = $powerShellPath
        ScriptPath             = $scriptPath
        InnerArgList           = $childArgList
        TaskActionArgList      = $taskArgList
        TaskActionArguments    = $taskArgs
        TaskActionCommand      = Format-CommandLine -FilePath $powerShellPath -Arguments $taskArgList
        WorkloadArguments      = $childArgs
        WorkloadCommand        = Format-CommandLine -FilePath $powerShellPath -Arguments $childArgList
        TaskLaunchStatePath    = (Get-TaskLaunchStatePath)
    }
}

function Invoke-TaskLaunchSupervisor {
    $plan = Get-TaskLauncherPlan
    $parentCommandLine = Get-CurrentProcessCommandLine
    if ([string]::IsNullOrWhiteSpace($parentCommandLine)) {
        $parentCommandLine = $plan.TaskActionCommand
    }
    $parentCommandLine = Get-RedactedTaskLaunchCommandLine -CommandLine $parentCommandLine

    $state = [ordered]@{
        schemaVersion      = 1
        startedUtc         = (Get-Date).ToUniversalTime().ToString('o')
        status             = 'starting'
        parentPid          = $PID
        parentCommandLine  = $parentCommandLine
        childPid           = $null
        childCommandLine   = $plan.WorkloadCommand
        taskActionCommand  = $plan.TaskActionCommand
        childExitCode      = $null
        attemptCount       = 0
        terminalExitClass  = $null
        terminalReason     = $null
        schedulerRetryCount = 0
        finishedUtc        = $null
        provider           = $Provider
        model              = $Model
        schedulerPolicy    = $SchedulerPolicy
        repoRoot           = $RepoRoot
        logDir             = $LogDir
        statePath          = $plan.TaskLaunchStatePath
    }

    $scheduledCredential = $null
    if ($Provider -ne 'ollama') {
        try {
            $scheduledCredential = Get-ScheduledProviderCredential -ProviderName $Provider -SchedulerPolicy $SchedulerPolicy
        } catch {
            $state.status = 'credential-unavailable'
            $state.terminalExitClass = 'credential-unavailable'
            $state.terminalReason = 'scheduled-credential-unavailable'
            $state.finishedUtc = (Get-Date).ToUniversalTime().ToString('o')
            $state.failure = $_.Exception.Message
            Write-TaskLaunchState -State $state
            Write-Json -Level error -Message $_.Exception.Message -Extra @{
                provider = $Provider
                schedulerPolicy = $SchedulerPolicy
                statePath = $plan.TaskLaunchStatePath
                attemptCount = $state.attemptCount
                terminalExitClass = $state.terminalExitClass
                terminalReason = $state.terminalReason
                schedulerRetryCount = $state.schedulerRetryCount
            }
            return 1
        }
    }

    Write-TaskLaunchState -State $state
    Write-Json -Level info -Message 'Task supervisor launching hidden run-loop child' -Extra @{
        parentPid         = $PID
        childCommand      = $plan.WorkloadCommand
        taskActionCommand = $plan.TaskActionCommand
        statePath         = $plan.TaskLaunchStatePath
        schedulerPolicy   = $SchedulerPolicy
    }

    $scheduledApiKey = $null
    try {
        if ($null -ne $scheduledCredential) {
            $scheduledApiKey = $scheduledCredential.Credential.GetNetworkCredential().Password
            if ([string]::IsNullOrWhiteSpace($scheduledApiKey)) {
                throw 'The scheduled cloud credential was empty.'
            }
            $state.attemptCount = 1
            Write-TaskLaunchState -State $state
            $childResult = Start-ProtectedApiKeyChild -FilePath $plan.PowerShellPath -ArgumentList $plan.InnerArgList `
                -WorkingDirectory $RepoRoot -ApiKeyReference ([ref]$scheduledApiKey) `
                -PipeEnvironmentVariable $Script:ApiKeyPipeEnvironmentVariable -Hidden -OnProcessStarted {
                    param([int]$ChildProcessId)
                    $state.childPid = $ChildProcessId
                    $state.status = 'running'
                    $state.startedChildUtc = (Get-Date).ToUniversalTime().ToString('o')
                    Write-TaskLaunchState -State $state
                    Write-Json -Level info -Message 'Task supervisor protected child started' -Extra @{
                        childPid = $ChildProcessId
                        childCommand = $plan.WorkloadCommand
                        statePath = $plan.TaskLaunchStatePath
                    }
                }
            if ($null -eq $childResult) {
                throw 'The protected workload child returned no result.'
            }
            $child = [pscustomobject]@{
                Id = [int]$childResult.ProcessId
                ExitCode = [int]$childResult.ExitCode
            }
        } else {
            $state.attemptCount = 1
            Write-TaskLaunchState -State $state
            $child = Start-Process -FilePath $plan.PowerShellPath -ArgumentList $plan.InnerArgList `
                -WorkingDirectory $RepoRoot -WindowStyle Hidden -PassThru -Wait
        }
    } catch {
        $state.status = 'spawn-failed'
        $state.terminalExitClass = 'child-spawn-failure'
        $state.terminalReason = 'child-spawn-failure'
        $state.schedulerRetryCount = 0
        $state.finishedUtc = (Get-Date).ToUniversalTime().ToString('o')
        $state.failure = $_.Exception.Message
        Write-TaskLaunchState -State $state
        Write-Json -Level error -Message "Task supervisor failed to start hidden child: $($_.Exception.Message)" -Extra @{
            statePath       = $plan.TaskLaunchStatePath
            childCommand    = $plan.WorkloadCommand
            taskActionCommand = $plan.TaskActionCommand
            attemptCount = $state.attemptCount
            terminalExitClass = $state.terminalExitClass
            terminalReason = $state.terminalReason
            schedulerRetryCount = $state.schedulerRetryCount
        }
        return 1
    } finally {
        $scheduledApiKey = $null
        if ($null -ne $scheduledCredential -and $null -ne $scheduledCredential.Credential) {
            $scheduledCredential.Credential.Password.Dispose()
            $scheduledCredential.Credential = $null
        }
    }

    $state.childPid = $child.Id
    if ($state.status -ne 'running') {
        $state.status = 'running'
        $state.startedChildUtc = (Get-Date).ToUniversalTime().ToString('o')
        Write-TaskLaunchState -State $state
        Write-Json -Level info -Message 'Task supervisor child started' -Extra @{
            childPid        = $child.Id
            childCommand    = $plan.WorkloadCommand
            statePath       = $plan.TaskLaunchStatePath
            attemptCount    = $state.attemptCount
            schedulerRetryCount = $state.schedulerRetryCount
        }
    }

    $exitCode = 1
    try {
        try { $child.Refresh() } catch { }
        $exitCode = [int]$child.ExitCode
    } catch {
        $state.status = 'wait-failed'
        $state.terminalExitClass = 'supervisor-error'
        $state.terminalReason = 'child-exit-code-unavailable'
        $state.schedulerRetryCount = 0
        $state.finishedUtc = (Get-Date).ToUniversalTime().ToString('o')
        $state.failure = $_.Exception.Message
        Write-TaskLaunchState -State $state
        Write-Json -Level error -Message "Task supervisor could not read hidden child exit code: $($_.Exception.Message)" -Extra @{
            childPid      = $child.Id
            statePath     = $plan.TaskLaunchStatePath
            childCommand  = $plan.WorkloadCommand
            attemptCount = $state.attemptCount
            terminalExitClass = $state.terminalExitClass
            terminalReason = $state.terminalReason
            schedulerRetryCount = $state.schedulerRetryCount
        }
        return 1
    }

    $state.childExitCode = $exitCode
    $disposition = Get-TaskLaunchExitDisposition -ExitCode $exitCode
    $state.terminalExitClass = $disposition.ExitClass
    $state.terminalReason = $disposition.TerminalReason
    $state.schedulerRetryCount = $disposition.SchedulerRetryCount
    $state.finishedUtc = (Get-Date).ToUniversalTime().ToString('o')
    $state.status = if ($exitCode -eq 0) { 'succeeded' } else { 'failed' }
    Write-TaskLaunchState -State $state
    if ($exitCode -eq 0) {
        Write-Json -Level info -Message 'Task supervisor child exited successfully' -Extra @{
            childPid     = $child.Id
            exitCode     = $exitCode
            childCommand = $plan.WorkloadCommand
            statePath    = $plan.TaskLaunchStatePath
            attemptCount = $state.attemptCount
            terminalExitClass = $state.terminalExitClass
            terminalReason = $state.terminalReason
            schedulerRetryCount = $state.schedulerRetryCount
        }
    } else {
        Write-Json -Level error -Message 'Task supervisor child exited with failure' -Extra @{
            childPid     = $child.Id
            exitCode     = $exitCode
            childCommand = $plan.WorkloadCommand
            statePath    = $plan.TaskLaunchStatePath
            attemptCount = $state.attemptCount
            terminalExitClass = $state.terminalExitClass
            terminalReason = $state.terminalReason
            schedulerRetryCount = $state.schedulerRetryCount
        }
    }

    return $exitCode
}

function Get-ScheduledTaskDescription {
    param([Parameter(Mandatory)]$PolicyInfo)
    return "Autoresearch: uv run train.py via ai-powered. Policy: $($PolicyInfo.DisplayName). $($PolicyInfo.Summary)"
}

function Get-ComputerIdleState {
    param(
        [Parameter(DontShow)]
        [psobject]$TestNativeSample
    )

    if (-not (Test-WindowsHost) -and -not $PSBoundParameters.ContainsKey('TestNativeSample')) {
        return [pscustomobject]@{
            Available = $false
            IdleMs    = $null
            IdleMinutes = $null
            Reason    = 'Idle detection is only available on Windows.'
        }
    }

    try {
        if (-not ('Autoresearch.IdleNative' -as [type])) {
            Add-Type -TypeDefinition @"
using System;
using System.Runtime.InteropServices;

namespace Autoresearch {
    public static class IdleNative {
        [StructLayout(LayoutKind.Sequential)]
        private struct LASTINPUTINFO {
            public uint cbSize;
            public uint dwTime;
        }

        public static uint LastInputInfoSize {
            get { return (uint)Marshal.SizeOf(typeof(LASTINPUTINFO)); }
        }

        [DllImport("user32.dll")]
        private static extern bool GetLastInputInfo(ref LASTINPUTINFO plii);

        [DllImport("kernel32.dll")]
        private static extern uint GetTickCount();

        public static bool TryGetIdleMilliseconds(out uint idleMilliseconds, out string reason) {
            LASTINPUTINFO info = new LASTINPUTINFO();
            info.cbSize = LastInputInfoSize;

            if (!GetLastInputInfo(ref info)) {
                idleMilliseconds = 0;
                reason = "GetLastInputInfo returned false.";
                return false;
            }

            return TryComputeIdleMilliseconds(
                true,
                info.cbSize,
                info.dwTime,
                GetTickCount(),
                out idleMilliseconds,
                out reason
            );
        }

        public static bool TryComputeIdleMilliseconds(
            bool nativeCallSucceeded,
            uint structureSize,
            uint lastInputTime,
            uint currentTick,
            out uint idleMilliseconds,
            out string reason
        ) {
            idleMilliseconds = 0;

            if (!nativeCallSucceeded) {
                reason = "GetLastInputInfo returned false.";
                return false;
            }

            if (structureSize != LastInputInfoSize || lastInputTime == 0) {
                reason = "GetLastInputInfo returned invalid idle data.";
                return false;
            }

            // Unsigned subtraction handles GetTickCount rollover. A delta in
            // the upper half of the DWORD range is ambiguous with a future
            // timestamp, so fail closed instead of reporting a large idle time.
            uint elapsed = unchecked(currentTick - lastInputTime);
            if (elapsed > Int32.MaxValue) {
                reason = "GetLastInputInfo returned invalid idle data.";
                return false;
            }

            idleMilliseconds = elapsed;
            reason = null;
            return true;
        }
    }
}
"@ -Language CSharp
        }

        [uint32]$idleMs = 0
        [string]$reason = $null
        if ($PSBoundParameters.ContainsKey('TestNativeSample')) {
            $available = [Autoresearch.IdleNative]::TryComputeIdleMilliseconds(
                [bool]$TestNativeSample.Success,
                [uint32]$TestNativeSample.StructureSize,
                [uint32]$TestNativeSample.LastInputTime,
                [uint32]$TestNativeSample.CurrentTick,
                [ref]$idleMs,
                [ref]$reason
            )
        } else {
            $available = [Autoresearch.IdleNative]::TryGetIdleMilliseconds(
                [ref]$idleMs,
                [ref]$reason
            )
        }

        if (-not $available) {
            return [pscustomobject]@{
                Available   = $false
                IdleMs      = $null
                IdleMinutes = $null
                Reason      = $reason
            }
        }

        return [pscustomobject]@{
            Available  = $true
            IdleMs     = [int64]$idleMs
            IdleMinutes = [math]::Round(($idleMs / 60000), 2)
            Reason     = $null
        }
    } catch {
        return [pscustomobject]@{
            Available  = $false
            IdleMs     = $null
            IdleMinutes = $null
            Reason     = 'Windows idle detection failed.'
        }
    }
}

function Invoke-IdlePolicyGate {
    param(
        [Parameter(Mandatory)][string]$Policy,
        [int]$IdleMinutes = 5,
        [int]$WaitTimeoutMinutes = 60,
        [int]$PollIntervalSeconds = 30,
        [Parameter(DontShow)][scriptblock]$IdleStateProvider
    )

    if ($Policy -ne 'IdleOnly') {
        return $true
    }

    Write-Json -Level info -Message "Idle-only policy active; waiting up to $WaitTimeoutMinutes minute(s) for at least $IdleMinutes minute(s) of idle time." -Extra @{
        policy             = $Policy
        idleMinutes        = $IdleMinutes
        waitTimeoutMinutes = $WaitTimeoutMinutes
    }

    $deadline = (Get-Date).AddMinutes($WaitTimeoutMinutes)
    while ((Get-Date) -lt $deadline) {
        $state = if ($null -ne $IdleStateProvider) { & $IdleStateProvider } else { Get-ComputerIdleState }
        if (-not $state.Available) {
            Write-Json -Level info -Message "Idle-only policy skipped because Windows idle state could not be determined: $($state.Reason)" -Extra @{
                policy = $Policy
                reason = $state.Reason
            }
            return $false
        }
        if ($state.IdleMinutes -ge $IdleMinutes) {
            Write-Json -Level info -Message "Idle-only policy satisfied after observing $($state.IdleMinutes) minute(s) of idle time." -Extra @{
                policy        = $Policy
                idleMinutes   = $state.IdleMinutes
                requiredIdle  = $IdleMinutes
            }
            return $true
        }
        if ($WaitTimeoutMinutes -le 0) {
            break
        }
        Start-Sleep -Seconds $PollIntervalSeconds
    }

    $finalState = if ($null -ne $IdleStateProvider) { & $IdleStateProvider } else { Get-ComputerIdleState }
    if (-not $finalState.Available) {
        Write-Json -Level info -Message "Idle-only policy skipped after waiting $WaitTimeoutMinutes minute(s) because Windows idle state could not be determined: $($finalState.Reason)" -Extra @{
            policy             = $Policy
            reason             = $finalState.Reason
            requiredIdle       = $IdleMinutes
            waitTimeoutMinutes = $WaitTimeoutMinutes
        }
        return $false
    }

    $observed = $finalState.IdleMinutes
    Write-Json -Level info -Message "Idle-only policy skipped after waiting $WaitTimeoutMinutes minute(s); observed idle time was $observed minute(s), which did not reach the required $IdleMinutes minute(s)." -Extra @{
        policy            = $Policy
        observedIdle      = $observed
        requiredIdle      = $IdleMinutes
        waitTimeoutMinutes = $WaitTimeoutMinutes
    }
    return $false
}

function Get-IdlePolicyEligibility {
    param(
        [Parameter(Mandatory)][string]$Policy,
        [int]$IdleMinutes = 5,
        [Parameter(DontShow)][scriptblock]$IdleStateProvider
    )

    if ($Policy -ne 'IdleOnly') {
        return [pscustomobject]@{
            Status      = 'not-required'
            Available   = $true
            Eligible    = $true
            IdleMinutes = $null
            Reason      = $null
        }
    }

    try {
        $state = if ($null -ne $IdleStateProvider) { & $IdleStateProvider } else { Get-ComputerIdleState }
    } catch {
        $state = $null
    }

    if ($null -eq $state -or -not $state.Available) {
        $reason = if ($null -ne $state -and -not [string]::IsNullOrWhiteSpace([string]$state.Reason)) {
            [string]$state.Reason
        } else {
            'Windows idle detection failed.'
        }
        return [pscustomobject]@{
            Status      = 'unavailable'
            Available   = $false
            Eligible    = $false
            IdleMinutes = $null
            Reason      = $reason
        }
    }

    $idleMinutesObserved = $null
    $idleMillisecondsProperty = $state.PSObject.Properties['IdleMs']
    if ($null -ne $idleMillisecondsProperty -and $null -ne $idleMillisecondsProperty.Value) {
        try {
            $idleMinutesObserved = [double]$idleMillisecondsProperty.Value / 60000.0
            $eligible = ([int64]$idleMillisecondsProperty.Value -ge ([int64]$IdleMinutes * 60000))
        } catch {
            $eligible = $false
        }
    } else {
        try {
            $idleMinutesObserved = [double]$state.IdleMinutes
            $eligible = ($idleMinutesObserved -ge $IdleMinutes)
        } catch {
            $eligible = $false
        }
    }

    if ($null -eq $idleMinutesObserved -or [double]::IsNaN($idleMinutesObserved) -or
        [double]::IsInfinity($idleMinutesObserved) -or $idleMinutesObserved -lt 0) {
        return [pscustomobject]@{
            Status      = 'unavailable'
            Available   = $false
            Eligible    = $false
            IdleMinutes = $null
            Reason      = 'Windows idle detection returned invalid idle data.'
        }
    }

    if (-not $eligible) {
        return [pscustomobject]@{
            Status      = 'active'
            Available   = $true
            Eligible    = $false
            IdleMinutes = [math]::Round($idleMinutesObserved, 2)
            Reason      = 'The idle threshold is no longer satisfied.'
        }
    }

    return [pscustomobject]@{
        Status      = 'eligible'
        Available   = $true
        Eligible    = $true
        IdleMinutes = [math]::Round($idleMinutesObserved, 2)
        Reason      = $null
    }
}

function Get-TaskXml {
    param(
        [AllowNull()][psobject]$Plan,
        [Parameter(DontShow)][scriptblock]$TaskServiceProvider
    )

    $policy = Get-SchedulerPolicyInfo -Policy $SchedulerPolicy
    $schedule = Get-ScheduleTriggerSpec -Frequency $ScheduleFrequency -Value $ScheduleTime
    if ($null -eq $Plan) {
        $Plan = Get-TaskLauncherPlan
    }

    $service = if ($null -ne $TaskServiceProvider) {
        & $TaskServiceProvider
    } else {
        New-Object -ComObject Schedule.Service
    }
    $service.Connect()
    $task = $service.NewTask(0)

    $task.RegistrationInfo.Author = $Script:ScheduledTaskAuthor
    $task.RegistrationInfo.Description = Get-ScheduledTaskDescription -PolicyInfo $policy
    $task.Principal.UserId = [System.Security.Principal.WindowsIdentity]::GetCurrent().Name
    $task.Principal.LogonType = $policy.LogonType
    $task.Principal.RunLevel = 1
    $task.Settings.StartWhenAvailable = $true
    $task.Settings.AllowDemandStart = $true
    $task.Settings.DisallowStartIfOnBatteries = $false
    $task.Settings.StopIfGoingOnBatteries = $false
    # Task Scheduler applies RestartOnFailure to task failure generally; it
    # cannot distinguish transient iterations from idle stops or cancellation.
    # Keep transient retries inside the bounded RunLoop policy instead.
    $task.Settings.RestartCount = 0
    $task.Settings.RunOnlyIfIdle = [bool]$policy.UsesIdleGate
    # Set idle-end behavior explicitly. The disposable-VM check verifies how
    # Task Scheduler handles the supervisor and its descendants on activity.
    $task.Settings.IdleSettings.StopOnIdleEnd = [bool]$policy.StopOnIdleEnd
    if ($policy.UsesIdleGate) {
        $task.Settings.IdleSettings.IdleDuration = $policy.IdleDuration
        $task.Settings.IdleSettings.WaitTimeout = $policy.IdleWaitTimeout
    } else {
        $task.Settings.IdleSettings.IdleDuration = 'PT0M'
        $task.Settings.IdleSettings.WaitTimeout = 'PT0M'
    }

    switch ($schedule.Kind) {
        'Hourly' {
            $trigger = $task.Triggers.Create(1)
            $trigger.StartBoundary = $schedule.StartBoundary.ToString('s')
            $trigger.Repetition.Interval = $schedule.Repetition
        }
        'Daily' {
            $trigger = $task.Triggers.Create(2)
            $trigger.StartBoundary = $schedule.StartBoundary.ToString('s')
            $trigger.DaysInterval = $schedule.DaysInterval
        }
        'Weekly' {
            $trigger = $task.Triggers.Create(3)
            $trigger.StartBoundary = $schedule.StartBoundary.ToString('s')
            $trigger.WeeksInterval = $schedule.WeeksInterval
            $trigger.DaysOfWeek = $schedule.DaysOfWeek
        }
    }

    $action = $task.Actions.Create(0)
    $action.Path = $Plan.PowerShellPath
    $action.Arguments = $Plan.TaskActionArguments
    $action.WorkingDirectory = $RepoRoot

    return $task.XmlText
}

function Enable-TaskHistoryLog {
    try {
        $log = 'Microsoft-Windows-TaskScheduler/Operational'
        & wevtutil set-log $log /enabled:true 2>$null
        if ($LASTEXITCODE -ne 0) {
            Write-Json -Level warn -Message 'Could not enable Task Scheduler history log (elevation required). Run elevated to enable.'
        }
    } catch {
        Write-Json -Level warn -Message "Task Scheduler history enable skipped: $($_.Exception.Message)"
    }
}

function Assert-LauncherTaskXml {
    param(
        [AllowEmptyString()][string]$Xml,
        [string]$DefinitionDescription = 'Generated'
    )

    if ([string]::IsNullOrWhiteSpace($Xml)) {
        throw [System.InvalidOperationException]::new(
            "$DefinitionDescription scheduled task XML is empty; no task was changed."
        )
    }

    try {
        [xml]$definition = $Xml
    } catch {
        throw [System.InvalidOperationException]::new(
            "$DefinitionDescription scheduled task XML is invalid; no task was changed.",
            $_.Exception
        )
    }

    if ($null -eq $definition.DocumentElement -or $definition.DocumentElement.LocalName -ne 'Task') {
        throw [System.InvalidOperationException]::new(
            "$DefinitionDescription scheduled task XML has no Task root; no task was changed."
        )
    }

    return $Xml
}

function Get-LauncherErrorExitCode {
    param([Parameter(Mandatory)][System.Management.Automation.ErrorRecord]$ErrorRecord)

    if ($null -ne $ErrorRecord.Exception -and
        [string]$ErrorRecord.Exception.Data['FailureCode'] -eq 'ScheduledTaskRollbackFailed') {
        return 2
    }

    return 1
}

function Get-TaskLaunchExitDisposition {
    param([Parameter(Mandatory)][int]$ExitCode)

    switch ($ExitCode) {
        0 {
            $exitClass = 'success-or-policy-stop'
            $terminalReason = 'child-exit-zero'
            break
        }
        1 {
            $exitClass = 'child-failure'
            $terminalReason = 'child-exit-nonzero'
            break
        }
        2 {
            $exitClass = 'already-running'
            $terminalReason = 'workload-lock-busy'
            break
        }
        3 {
            $exitClass = 'process-cleanup-failure'
            $terminalReason = 'uncontained-process'
            break
        }
        4 {
            $exitClass = 'loop-terminal-failure'
            $terminalReason = 'loop-failure-limit-or-no-success-deadline'
            break
        }
        5 {
            $exitClass = 'isolation-failure'
            $terminalReason = 'isolation-failure'
            break
        }
        default {
            $exitClass = 'unexpected-child-exit'
            $terminalReason = "unexpected-exit-code-$ExitCode"
        }
    }

    return [pscustomobject]@{
        ExitClass           = $exitClass
        TerminalReason      = $terminalReason
        SchedulerRetryCount = 0
    }
}

function Get-RegisteredLauncherTask {
    $t = Get-ScheduledTask -TaskPath $Script:TaskPath -TaskName $Script:TaskName -ErrorAction SilentlyContinue
    if (-not $t) { $t = Get-ScheduledTask -TaskName $Script:TaskName -ErrorAction SilentlyContinue }
    return $t
}

function Register-LauncherTask {
    Initialize-LauncherStorage
    Assert-ScheduledProviderCredentialAvailable -ProviderName $Provider -SchedulerPolicy $SchedulerPolicy
    $plan = Get-TaskLauncherPlan
    $policy = Get-SchedulerPolicyInfo -Policy $SchedulerPolicy
    $existing = Get-RegisteredLauncherTask

    if ($existing) {
        $existingTaskName = [string]$existing.TaskName
        $existingTaskPath = [string]$existing.TaskPath
        if (-not [string]::Equals($existingTaskName, $Script:TaskName, [System.StringComparison]::OrdinalIgnoreCase) -or
            -not [string]::Equals($existingTaskPath, $Script:TaskPath, [System.StringComparison]::OrdinalIgnoreCase)) {
            $unexpectedTaskPathMessage = "A scheduled task named '$($Script:TaskName)' exists outside the configured " +
                'task path. No task was changed. Remove or migrate that task explicitly, then retry registration.'
            throw [System.InvalidOperationException]::new(
                $unexpectedTaskPathMessage
            )
        }
    }

    $xml = Assert-LauncherTaskXml -Xml (Get-TaskXml -Plan $plan)
    $previousXml = $null
    if ($existing) {
        try {
            $previousXml = Export-ScheduledTask `
                -TaskName $existingTaskName `
                -TaskPath $existingTaskPath `
                -ErrorAction Stop
        } catch {
            $exportFailureMessage = 'The existing scheduled task could not be exported for safe replacement. ' +
                'No task was changed. Check Task Scheduler permissions and retry.'
            throw [System.InvalidOperationException]::new(
                $exportFailureMessage,
                $_.Exception
            )
        }

        try {
            $previousXml = Assert-LauncherTaskXml -Xml $previousXml -DefinitionDescription 'Previous'
        } catch {
            throw [System.InvalidOperationException]::new(
                'The existing scheduled task definition could not be validated for rollback. No task was changed.',
                $_.Exception
            )
        }
    }

    $registerMessage = 'Registering scheduled task {0}{1} with {2} policy' -f `
        $Script:TaskPath, $Script:TaskName, $policy.DisplayName
    Write-Json -Level info -Message $registerMessage -Extra @{
        schedulerPolicy = $SchedulerPolicy
        powerShellPath  = $plan.PowerShellPath
        policySummary   = $policy.Summary
        logonType       = $policy.LogonTypeName
        requiresDesktop = $policy.RequiresDesktopSession
        idleGate        = $policy.UsesIdleGate
    }

    $registrationParameters = @{
        TaskName      = $Script:TaskName
        TaskPath      = $Script:TaskPath
        Xml           = $xml
        ErrorAction   = 'Stop'
    }
    if ($existing) {
        $registrationParameters.Force = $true
    }

    try {
        Register-ScheduledTask @registrationParameters | Out-Null
    } catch {
        $registrationException = $_.Exception
        if (-not $existing) {
            $registrationFailureMessage = 'Scheduled task registration failed. No previous task existed to restore; ' +
                'check Task Scheduler permissions and retry.'
            throw [System.InvalidOperationException]::new(
                $registrationFailureMessage,
                $registrationException
            )
        }

        try {
            Register-ScheduledTask -TaskName $existingTaskName -TaskPath $existingTaskPath `
                -Xml $previousXml -Force -ErrorAction Stop | Out-Null
        } catch {
            $rollbackFailureMessage = 'Scheduled task replacement failed and rollback failed. ' +
                'Task state may be incomplete; inspect Task Scheduler and restore the previous definition ' +
                'before relying on or retrying the schedule.'
            $rollbackFailure = [System.InvalidOperationException]::new(
                $rollbackFailureMessage,
                $_.Exception
            )
            $rollbackFailure.Data['FailureCode'] = 'ScheduledTaskRollbackFailed'
            throw $rollbackFailure
        }

        $restoredFailureMessage = 'Scheduled task replacement failed; the previous task definition was restored. ' +
            'Check Task Scheduler permissions and retry.'
        throw [System.InvalidOperationException]::new(
            $restoredFailureMessage,
            $registrationException
        )
    }

    Enable-TaskHistoryLog
    Write-Json -Level info -Message "Registered scheduled task $($Script:TaskPath)$($Script:TaskName)" -Extra @{
        schedule             = $ScheduleFrequency
        time                 = $ScheduleTime
        schedulerPolicy      = $SchedulerPolicy
        policySummary        = $policy.Summary
        logonType            = $policy.LogonTypeName
        requiresDesktop      = $policy.RequiresDesktopSession
        idleGate             = $policy.UsesIdleGate
        idleMinutes          = if ($policy.UsesIdleGate) { 5 } else { $null }
        idleWaitMinutes      = if ($policy.UsesIdleGate) { 60 } else { $null }
        ownProcess           = $true
        powerShellPath       = $plan.PowerShellPath
        launcherCommand      = $plan.TaskActionCommand
        workloadCommand      = $plan.WorkloadCommand
        taskLaunchState      = $plan.TaskLaunchStatePath
    }
}

function Unregister-LauncherTask {
    $existing = Get-RegisteredLauncherTask
    if ($existing) {
        Unregister-ScheduledTask -TaskPath $existing.TaskPath -TaskName $existing.TaskName -Confirm:$false
        Write-Json -Level info -Message "Unregistered scheduled task $($existing.TaskPath)$($existing.TaskName)"
    } else {
        Write-Json -Level info -Message "Scheduled task $($Script:TaskName) was not present"
    }
}

$Script:ProviderModels = @{
    ollama    = @('qwen2.5-coder:latest','qwen2.5-coder:7b','qwen2.5-coder:3b','llama3.1:8b','llama3.2:3b')
    openai    = @('gpt-4o','gpt-4o-mini','gpt-4-turbo','o1','o1-mini')
    anthropic = @('claude-3-5-sonnet-latest','claude-3-5-haiku-latest','claude-3-opus-latest')
    azure     = @('gpt-4o','gpt-4o-mini','gpt-4-turbo')
}

function Get-LaunchGuiLiveSetting {
    param([Parameter(Mandatory)][System.Windows.DependencyObject]$Element)

    $getMethod = [System.Windows.Automation.AutomationProperties].GetMethod('GetLiveSetting')
    if ($null -eq $getMethod) { return 'Off' }
    return [string]$getMethod.Invoke($null, @($Element))
}

function Set-LaunchGuiAutomationState {
    param(
        [Parameter(Mandatory)][System.Windows.DependencyObject]$Element,
        [Parameter(Mandatory)][string]$ItemStatus,
        [ValidateSet('Off','Polite','Assertive')][string]$LiveSetting = 'Polite',
        [switch]$Notify
    )

    [System.Windows.Automation.AutomationProperties]::SetItemStatus($Element, $ItemStatus)
    $setMethod = [System.Windows.Automation.AutomationProperties].GetMethod('SetLiveSetting')
    if ($null -ne $setMethod) {
        try {
            $settingType = $setMethod.GetParameters()[1].ParameterType
            $setting = [System.Enum]::Parse($settingType, $LiveSetting)
            $null = $setMethod.Invoke($null, @($Element, $setting))
        } catch {
            throw 'The launcher could not update UI Automation notification settings.'
        }
    }

    if ($Notify) {
        if ($Element -isnot [System.Windows.UIElement]) {
            throw 'The launcher could not notify UI Automation about this control.'
        }
        $peer = [System.Windows.Automation.Peers.UIElementAutomationPeer]::CreatePeerForElement(
            [System.Windows.UIElement]$Element
        )
        if ($null -eq $peer) { throw 'The launcher could not create a UI Automation peer for this control.' }
        $peer.RaiseAutomationEvent([System.Windows.Automation.Peers.AutomationEvents]::LiveRegionChanged)
    }
}

function Get-LaunchGuiProviderDisplayName {
    param([Parameter(Mandatory)][ValidateSet('ollama','openai','anthropic','azure')][string]$Provider)

    switch ($Provider) {
        'ollama'    { return 'Ollama' }
        'openai'    { return 'OpenAI' }
        'anthropic' { return 'Anthropic' }
        'azure'     { return 'Azure OpenAI' }
    }
}

function Update-LaunchGuiProviderState {
    param(
        [Parameter(Mandatory)][System.Collections.IDictionary]$Controls,
        [Parameter(Mandatory)][string]$Provider,
        [System.Windows.DependencyObject]$AnnouncementTarget
    )

    if (-not $Script:ProviderModels.ContainsKey($Provider)) {
        throw "Unsupported provider selection '$Provider'. Choose a listed provider and retry."
    }
    foreach ($name in 'CbModel','CbHost','LblAzEp','TxtAzEp','LblAzDp','TxtAzDp','PbApiKey') {
        if (-not $Controls.Contains($name) -or $null -eq $Controls[$name]) {
            throw "The launcher could not update provider controls because '$name' is unavailable. Close and reopen the launcher."
        }
    }

    $models = @($Script:ProviderModels[$Provider])
    if ($models.Count -eq 0) { throw "No models are configured for '$Provider'. Choose another provider and retry." }

    $azureVisibility = if ($Provider -eq 'azure') {
        [System.Windows.Visibility]::Visible
    } else {
        [System.Windows.Visibility]::Collapsed
    }
    $providerName = Get-LaunchGuiProviderDisplayName -Provider $Provider
    $providerDetails = switch ($Provider) {
        'ollama' { 'The Ollama endpoint is enabled. An API key is not required.' }
        'openai' { 'The API key is required. The Ollama endpoint and Azure fields are unavailable.' }
        'anthropic' { 'The API key is required. The Ollama endpoint and Azure fields are unavailable.' }
        'azure' { 'The API key is required. Azure endpoint and deployment fields are visible and required.' }
    }
    $providerStatus = "Selected provider: $providerName. $($models.Count) models available. $providerDetails"
    $providerControlName = switch ($Provider) {
        'ollama'    { 'PrvOllama' }
        'openai'    { 'PrvOpenAI' }
        'anthropic' { 'PrvAnthropic' }
        'azure'     { 'PrvAzure' }
    }
    $providerControl = if ($null -ne $AnnouncementTarget) { $AnnouncementTarget } else { $Controls[$providerControlName] }
    if ($null -eq $providerControl) {
        throw "The launcher could not locate the $providerName provider choice. Close and reopen the launcher."
    }
    $hostStatus = if ($Provider -eq 'ollama') {
        'Enabled. Enter or choose the Ollama endpoint.'
    } else {
        'Disabled. Select Ollama to edit this endpoint.'
    }
    $azureStatus = if ($Provider -eq 'azure') {
        'Visible and required for Azure OpenAI.'
    } else {
        'Available only when Azure OpenAI is selected.'
    }

    $previousModels = @($Controls.CbModel.Items)
    $previousSelection = $Controls.CbModel.SelectedItem
    $previousHostEnabled = [bool]$Controls.CbHost.IsEnabled
    $previousAzureVisibility = @{}
    foreach ($name in 'LblAzEp','TxtAzEp','LblAzDp','TxtAzDp') {
        $previousAzureVisibility[$name] = $Controls[$name].Visibility
    }
    $previousStatuses = @{}
    foreach ($name in 'CbModel','CbHost','TxtAzEp','TxtAzDp','PbApiKey') {
        $previousStatuses[$name] = [System.Windows.Automation.AutomationProperties]::GetItemStatus($Controls[$name])
    }
    $previousLiveSettings = @{}
    foreach ($name in 'CbModel','CbHost','TxtAzEp','TxtAzDp','PbApiKey') {
        $previousLiveSettings[$name] = Get-LaunchGuiLiveSetting -Element $Controls[$name]
    }
    $previousProviderStatus = [System.Windows.Automation.AutomationProperties]::GetItemStatus($providerControl)
    $previousProviderLiveSetting = Get-LaunchGuiLiveSetting -Element $providerControl

    try {
        $Controls.CbModel.Items.Clear()
        foreach ($model in $models) { $null = $Controls.CbModel.Items.Add([string]$model) }
        $Controls.CbModel.SelectedIndex = 0
        foreach ($name in 'LblAzEp','TxtAzEp','LblAzDp','TxtAzDp') {
            $Controls[$name].Visibility = $azureVisibility
        }
        $Controls.CbHost.IsEnabled = ($Provider -eq 'ollama')

        Set-LaunchGuiAutomationState -Element $Controls.CbModel `
            -ItemStatus "Models for $providerName. $($models.Count) choices available." -LiveSetting Polite
        Set-LaunchGuiAutomationState -Element $Controls.CbHost -ItemStatus $hostStatus -LiveSetting Polite
        Set-LaunchGuiAutomationState -Element $Controls.TxtAzEp -ItemStatus "Azure endpoint: $azureStatus" -LiveSetting Polite
        Set-LaunchGuiAutomationState -Element $Controls.TxtAzDp -ItemStatus "Azure deployment: $azureStatus" -LiveSetting Polite
        $apiKeyStatus = if ($Provider -eq 'ollama') { 'Not required for Ollama.' } else { "Required for $providerName." }
        Set-LaunchGuiAutomationState -Element $Controls.PbApiKey -ItemStatus $apiKeyStatus -LiveSetting Polite
        Set-LaunchGuiAutomationState -Element $providerControl -ItemStatus $providerStatus `
            -LiveSetting Polite -Notify:($null -ne $AnnouncementTarget)
    } catch {
        try {
            $Controls.CbModel.Items.Clear()
            foreach ($model in $previousModels) { $null = $Controls.CbModel.Items.Add($model) }
            $Controls.CbModel.SelectedItem = $previousSelection
            $Controls.CbHost.IsEnabled = $previousHostEnabled
            foreach ($name in 'LblAzEp','TxtAzEp','LblAzDp','TxtAzDp') {
                $Controls[$name].Visibility = $previousAzureVisibility[$name]
            }
            foreach ($name in $previousStatuses.Keys) {
                Set-LaunchGuiAutomationState -Element $Controls[$name] `
                    -ItemStatus ([string]$previousStatuses[$name]) `
                    -LiveSetting ([string]$previousLiveSettings[$name])
            }
            Set-LaunchGuiAutomationState -Element $providerControl `
                -ItemStatus ([string]$previousProviderStatus) -LiveSetting $previousProviderLiveSetting
        } catch {
            throw 'Provider controls could not be updated or restored. Close and reopen the launcher before continuing.'
        }
        throw
    }
}

function Update-LaunchGuiScheduleState {
    param(
        [Parameter(Mandatory)][System.Collections.IDictionary]$Controls,
        [Parameter(Mandatory)][ValidateSet('Hourly','Daily','Weekly')][string]$Frequency,
        [System.Windows.DependencyObject]$AnnouncementTarget
    )

    $options = Get-ScheduleTimeOptions -Frequency $Frequency
    $defaultValue = Get-ScheduleTimeDefault -Frequency $Frequency
    if ($options.Count -eq 0 -or $options -notcontains $defaultValue) {
        throw "No valid time choices are available for the $Frequency schedule. Choose another frequency and retry."
    }
    $label = switch ($Frequency) {
        'Hourly' { 'Minute of hour' }
        'Weekly' { 'Day of week' }
        default { 'Time of day (HH:mm, local)' }
    }
    $scheduleStatus = switch ($Frequency) {
        'Hourly' { 'Hourly schedule selected. The time field chooses a minute of the hour.' }
        'Weekly' { 'Weekly schedule selected. The time field chooses a day of the week.' }
        default { 'Daily schedule selected. The time field chooses a local time of day.' }
    }

    $previousItems = @($Controls.CbTime.Items)
    $previousSelection = $Controls.CbTime.SelectedItem
    $previousLabel = [string]$Controls.LblTime.Text
    $previousTimeStatus = [System.Windows.Automation.AutomationProperties]::GetItemStatus($Controls.CbTime)
    $previousFrequencyStatus = if ($null -ne $AnnouncementTarget) {
        [System.Windows.Automation.AutomationProperties]::GetItemStatus($AnnouncementTarget)
    } else { '' }
    $previousTimeLiveSetting = Get-LaunchGuiLiveSetting -Element $Controls.CbTime
    $previousFrequencyLiveSetting = if ($null -ne $AnnouncementTarget) {
        Get-LaunchGuiLiveSetting -Element $AnnouncementTarget
    } else { 'Off' }

    try {
        $Controls.CbTime.SelectedIndex = -1
        $Controls.CbTime.Items.Clear()
        foreach ($option in $options) { $null = $Controls.CbTime.Items.Add([string]$option) }
        $Controls.LblTime.Text = $label
        $index = [array]::IndexOf($options, $defaultValue)
        $Controls.CbTime.SelectedIndex = $index
        Set-LaunchGuiAutomationState -Element $Controls.CbTime `
            -ItemStatus "$scheduleStatus $($options.Count) choices available." -LiveSetting Polite
        $frequencyControl = if ($null -ne $AnnouncementTarget) { $AnnouncementTarget } else { $Controls.CbFreq }
        Set-LaunchGuiAutomationState -Element $frequencyControl `
            -ItemStatus $scheduleStatus -LiveSetting Polite -Notify:($null -ne $AnnouncementTarget)
    } catch {
        try {
            $Controls.CbTime.SelectedIndex = -1
            $Controls.CbTime.Items.Clear()
            foreach ($option in $previousItems) { $null = $Controls.CbTime.Items.Add($option) }
            $Controls.CbTime.SelectedItem = $previousSelection
            $Controls.LblTime.Text = $previousLabel
            Set-LaunchGuiAutomationState -Element $Controls.CbTime `
                -ItemStatus ([string]$previousTimeStatus) -LiveSetting $previousTimeLiveSetting
            if ($null -ne $AnnouncementTarget) {
                Set-LaunchGuiAutomationState -Element $AnnouncementTarget `
                    -ItemStatus ([string]$previousFrequencyStatus) -LiveSetting $previousFrequencyLiveSetting
            }
        } catch {
            throw 'Schedule controls could not be updated or restored. Close and reopen the launcher before continuing.'
        }
        throw
    }
}

function Update-LaunchGuiPolicyState {
    param(
        [Parameter(Mandatory)][System.Collections.IDictionary]$Controls,
        [Parameter(Mandatory)][ValidateSet('Interactive','IdleOnly','Unattended')][string]$Policy,
        [System.Windows.DependencyObject]$AnnouncementTarget
    )

    $info = Get-SchedulerPolicyInfo -Policy $Policy
    $previousSummary = [string]$Controls.TxtPolicySummary.Text
    $previousStatus = [System.Windows.Automation.AutomationProperties]::GetItemStatus($Controls.TxtPolicySummary)
    $previousLiveSetting = Get-LaunchGuiLiveSetting -Element $Controls.TxtPolicySummary
    $previousTargetStatus = if ($null -ne $AnnouncementTarget) {
        [System.Windows.Automation.AutomationProperties]::GetItemStatus($AnnouncementTarget)
    } else { '' }
    $previousTargetLiveSetting = if ($null -ne $AnnouncementTarget) {
        Get-LaunchGuiLiveSetting -Element $AnnouncementTarget
    } else { 'Off' }
    try {
        $Controls.TxtPolicySummary.Text = $info.Summary
        if ($null -ne $AnnouncementTarget) {
            Set-LaunchGuiAutomationState -Element $AnnouncementTarget `
                -ItemStatus "Selected scheduler policy: $Policy." -LiveSetting Polite
        }
        Set-LaunchGuiAutomationState -Element $Controls.TxtPolicySummary `
            -ItemStatus "Scheduler policy: $Policy. $($info.Summary)" -LiveSetting Polite `
            -Notify:($null -ne $AnnouncementTarget)
    } catch {
        try {
            $Controls.TxtPolicySummary.Text = $previousSummary
            Set-LaunchGuiAutomationState -Element $Controls.TxtPolicySummary `
                -ItemStatus ([string]$previousStatus) -LiveSetting $previousLiveSetting
            if ($null -ne $AnnouncementTarget) {
                Set-LaunchGuiAutomationState -Element $AnnouncementTarget `
                    -ItemStatus ([string]$previousTargetStatus) -LiveSetting $previousTargetLiveSetting
            }
        } catch {
            throw 'Scheduler policy details could not be updated or restored. Close and reopen the launcher before continuing.'
        }
        throw
    }
}

function Get-LaunchGuiValidationIssue {
    param([Parameter(Mandatory)][System.Collections.IDictionary]$Snapshot)

    if ([string]$Snapshot.Action -notin @('RunNow','RegisterRun')) { return $null }
    $provider = [string]$Snapshot.Provider
    if (-not $Script:ProviderModels.ContainsKey($provider)) {
        throw 'The selected provider is not supported. Choose a listed provider and retry.'
    }
    $providerName = Get-LaunchGuiProviderDisplayName -Provider $provider
    if ([string]::IsNullOrWhiteSpace([string]$Snapshot.Model)) {
        return [pscustomobject]@{ ControlName = 'CbModel'; Message = "Choose a model for $providerName before continuing." }
    }
    if ($provider -eq 'ollama' -and [string]::IsNullOrWhiteSpace([string]$Snapshot.OllamaHost)) {
        return [pscustomobject]@{ ControlName = 'CbHost'; Message = 'Enter an Ollama base URL before continuing.' }
    }
    if ($provider -ne 'ollama' -and [string]::IsNullOrWhiteSpace([string]$Snapshot.ApiKey)) {
        return [pscustomobject]@{
            ControlName = 'PbApiKey'
            Message = "Enter the $providerName API key before continuing. The key is used only in memory and is not saved."
        }
    }
    if ($provider -eq 'azure' -and [string]::IsNullOrWhiteSpace([string]$Snapshot.AzureEndpoint)) {
        return [pscustomobject]@{ ControlName = 'TxtAzEp'; Message = 'Enter the Azure OpenAI endpoint URL before continuing.' }
    }
    if ($provider -eq 'azure' -and [string]::IsNullOrWhiteSpace([string]$Snapshot.AzureDeployment)) {
        return [pscustomobject]@{ ControlName = 'TxtAzDp'; Message = 'Enter the Azure OpenAI deployment name before continuing.' }
    }
    return $null
}

function Set-LaunchGuiValidationFeedback {
    param(
        [Parameter(Mandatory)][System.Collections.IDictionary]$Controls,
        [Parameter(Mandatory)]$Issue
    )

    if (-not $Controls.Contains([string]$Issue.ControlName) -or $null -eq $Controls[[string]$Issue.ControlName]) {
        throw 'The launcher could not focus the invalid setting. Close and reopen the dialog, then retry.'
    }
    Clear-LaunchGuiValidationFeedback -Controls $Controls
    $control = $Controls[[string]$Issue.ControlName]
    $Controls['_ValidationState'] = [pscustomobject]@{
        Control = $control
        HelpText = [System.Windows.Automation.AutomationProperties]::GetHelpText($control)
        ItemStatus = [System.Windows.Automation.AutomationProperties]::GetItemStatus($control)
        LiveSetting = Get-LaunchGuiLiveSetting -Element $control
    }
    $helpText = [System.Windows.Automation.AutomationProperties]::GetHelpText($control)
    [System.Windows.Automation.AutomationProperties]::SetHelpText(
        $control,
        $(if ([string]::IsNullOrWhiteSpace($helpText)) { "Validation error: $($Issue.Message)" } else { "$helpText Validation error: $($Issue.Message)" })
    )
    Set-LaunchGuiAutomationState -Element $control `
        -ItemStatus "Error: $($Issue.Message)" -LiveSetting Assertive -Notify
    return $control
}

function Clear-LaunchGuiValidationFeedback {
    param([Parameter(Mandatory)][System.Collections.IDictionary]$Controls)

    $state = $Controls['_ValidationState']
    if ($null -eq $state) { return }
    [System.Windows.Automation.AutomationProperties]::SetHelpText($state.Control, [string]$state.HelpText)
    Set-LaunchGuiAutomationState -Element $state.Control `
        -ItemStatus ([string]$state.ItemStatus) -LiveSetting 'Polite' -Notify
    $Controls['_ValidationState'] = $null
}

function Invoke-LaunchGuiValidationFeedback {
    param(
        [Parameter(Mandatory)][System.Collections.IDictionary]$Controls,
        [Parameter(Mandatory)]$Issue,
        [scriptblock]$DialogPresenter
    )

    $invalidControl = Set-LaunchGuiValidationFeedback -Controls $Controls -Issue $Issue
    try {
        if ($null -ne $DialogPresenter) {
            & $DialogPresenter ([string]$Issue.Message)
        } else {
            [void][System.Windows.MessageBox]::Show(
                [string]$Issue.Message,
                'Launcher settings need attention',
                [System.Windows.MessageBoxButton]::OK,
                [System.Windows.MessageBoxImage]::Warning
            )
        }
    } finally {
        $invalidControl.BringIntoView()
        if (-not $invalidControl.Focus() -and -not $invalidControl.IsKeyboardFocusWithin) {
            throw 'The launcher could not move focus to the setting that needs correction. The dialog remains open; try again or reopen the launcher.'
        }
    }
    return $invalidControl
}

function Invoke-LaunchGuiSubmissionValidation {
    param(
        [Parameter(Mandatory)][System.Collections.IDictionary]$Controls,
        [Parameter(Mandatory)][System.Collections.IDictionary]$Snapshot,
        [scriptblock]$DialogPresenter
    )

    $issue = Get-LaunchGuiValidationIssue -Snapshot $Snapshot
    if ($null -ne $issue) {
        $feedbackParameters = @{ Controls = $Controls; Issue = $issue }
        if ($null -ne $DialogPresenter) { $feedbackParameters.DialogPresenter = $DialogPresenter }
        $null = Invoke-LaunchGuiValidationFeedback @feedbackParameters
        return [pscustomobject]@{ Accepted = $false; Issue = $issue }
    }

    Clear-LaunchGuiValidationFeedback -Controls $Controls
    return [pscustomobject]@{ Accepted = $true; Issue = $null }
}

function Read-LaunchDefaults {
    if (-not [string]::IsNullOrWhiteSpace($Script:DefaultsPath) -and
        -not [string]::IsNullOrWhiteSpace($Script:LegacyDefaultsPath) -and
        -not [string]::Equals(
            [System.IO.Path]::GetFullPath($Script:DefaultsPath),
            [System.IO.Path]::GetFullPath($Script:LegacyDefaultsPath),
            [System.StringComparison]::OrdinalIgnoreCase)) {
        $defaultsDirectory = Split-Path -Parent $Script:DefaultsPath
        New-Dir -Path $defaultsDirectory
        Ensure-LauncherDirectoryAcl -Path $defaultsDirectory -Purpose 'per-user launcher configuration directory' | Out-Null
    }
    $paths = @($Script:DefaultsPath)
    if ($Script:LegacyDefaultsPath -and $Script:LegacyDefaultsPath -ne $Script:DefaultsPath) {
        $paths += $Script:LegacyDefaultsPath
    }
    foreach ($path in $paths) {
        if (-not (Test-Path -LiteralPath $path)) { continue }
        $isLegacyPath = $Script:LegacyDefaultsPath -and [string]::Equals(
            [System.IO.Path]::GetFullPath($path),
            [System.IO.Path]::GetFullPath($Script:LegacyDefaultsPath),
            [System.StringComparison]::OrdinalIgnoreCase
        )
        if ($isLegacyPath) {
            $legacyAcl = Test-LauncherDirectoryAcl -Path $path
            if (-not $legacyAcl.IsHardened) {
                $repairStep = if ([string]::Equals(
                    [System.IO.Path]::GetFullPath($Script:DefaultsPath),
                    [System.IO.Path]::GetFullPath($Script:LegacyDefaultsPath),
                    [System.StringComparison]::OrdinalIgnoreCase)) {
                    'Set LOCALAPPDATA for this account and re-enter preferences through the launcher; leave the legacy file unchanged.'
                } else {
                    "Save preferences through the launcher to the protected per-user path '$Script:DefaultsPath'; leave the legacy file unchanged."
                }
                $failureOperation = if ($legacyAcl.FailureOperation) {
                    $legacyAcl.FailureOperation
                } else {
                    'ACL policy verification'
                }
                Write-Warning "Degraded: ignoring legacy launcher configuration '$path' because operation '$failureOperation' did not verify its restrictive ACL: $($legacyAcl.Reason) Repair step: $repairStep"
                continue
            }
        }
        try { return Get-Content -LiteralPath $path -Raw | ConvertFrom-Json } catch { continue }
    }
    return $null
}

function Save-LaunchDefaults {
    param([System.Collections.IDictionary]$Values)
    $persistedKeys = @(
        'Provider', 'Model', 'OllamaHost', 'AzureEndpoint', 'AzureDeployment',
        'LogDir', 'ScheduleFrequency', 'ScheduleTime', 'SchedulerPolicy'
    )
    $persisted = [ordered]@{}
    foreach ($key in $persistedKeys) {
        if ($Values.Contains($key)) {
            $persisted[$key] = $Values[$key]
        }
    }
    if ([string]::IsNullOrWhiteSpace($Script:DefaultsPath)) {
        throw 'Per-user launcher configuration cannot be saved because its path is unavailable.'
    }
    if (-not [string]::IsNullOrWhiteSpace($Script:LegacyDefaultsPath) -and
        [string]::Equals(
            [System.IO.Path]::GetFullPath($Script:DefaultsPath),
            [System.IO.Path]::GetFullPath($Script:LegacyDefaultsPath),
            [System.StringComparison]::OrdinalIgnoreCase)) {
        throw "Refusing to write per-user launcher configuration beside the launcher at '$($Script:DefaultsPath)'. Set LOCALAPPDATA for this account, then rerun so the per-user configuration directory can be restricted."
    }
    $defaultsDirectory = Split-Path -Parent $Script:DefaultsPath
    New-Dir -Path $defaultsDirectory
    Ensure-LauncherDirectoryAcl -Path $defaultsDirectory -Purpose 'per-user launcher configuration directory' | Out-Null
    ($persisted | ConvertTo-Json -Depth 4) | Set-Content -LiteralPath $Script:DefaultsPath -Encoding UTF8
}

function Initialize-LaunchConfig {
    param([System.Collections.IDictionary]$Bound)
    if (-not [string]::IsNullOrWhiteSpace($Script:DefaultsPath) -and
        -not [string]::IsNullOrWhiteSpace($Script:LegacyDefaultsPath) -and
        -not [string]::Equals(
            [System.IO.Path]::GetFullPath($Script:DefaultsPath),
            [System.IO.Path]::GetFullPath($Script:LegacyDefaultsPath),
            [System.StringComparison]::OrdinalIgnoreCase)) {
        $defaultsDirectory = Split-Path -Parent $Script:DefaultsPath
        New-Dir -Path $defaultsDirectory
        Ensure-LauncherDirectoryAcl -Path $defaultsDirectory -Purpose 'per-user launcher configuration directory' | Out-Null
    }
    $hasDefaults = Test-Path -LiteralPath $Script:DefaultsPath
    if (-not $hasDefaults -and $Script:LegacyDefaultsPath -and $Script:LegacyDefaultsPath -ne $Script:DefaultsPath) {
        $hasDefaults = Test-Path -LiteralPath $Script:LegacyDefaultsPath
    }
    if ($hasDefaults) {
        $d = Read-LaunchDefaults
        if ($d) {
            foreach ($k in 'Provider','Model','OllamaHost','AzureEndpoint','AzureDeployment','LogDir','ScheduleFrequency','ScheduleTime','SchedulerPolicy') {
                if (-not $Bound.ContainsKey($k) -and $d.PSObject.Properties[$k] -and $d.$k) {
                    Set-Variable -Name $k -Value $d.$k -Scope 1
                }
            }
        }
    } else {
        Save-LaunchDefaults -Values @{
            Provider=$Provider; Model=$Model; OllamaHost=$OllamaHost
            AzureEndpoint=$AzureEndpoint; AzureDeployment=$AzureDeployment
            LogDir=$LogDir; ScheduleFrequency=$ScheduleFrequency; ScheduleTime=$ScheduleTime
            SchedulerPolicy=$SchedulerPolicy
        }
    }
}

function Show-LaunchGuiErrorDialog {
    param(
        [Parameter(Mandatory)][string]$Message,
        [string]$Title = 'Autoresearch launcher error'
    )

    [void][System.Windows.MessageBox]::Show(
        $Message,
        $Title,
        [System.Windows.MessageBoxButton]::OK,
        [System.Windows.MessageBoxImage]::Error
    )
}

function Invoke-GuiSafe {
    param(
        [Parameter(Mandatory)][string]$Context,
        [Parameter(Mandatory)][scriptblock]$Action
    )
    try {
        & $Action
    } catch {
        $exceptionType = $_.Exception.GetType().FullName
        $msg = "The launcher could not complete $Context. Your current values remain in the dialog. Try the action again. If the problem continues, close and reopen the launcher."
        $safeDetails = @{ context = $Context; exceptionType = $exceptionType }
        try { Write-Json -Level error -Message $msg -Extra $safeDetails } catch {}
        if ($_.Exception.Message -like 'Aggregate launcher log write or rotation failed*') {
            try {
                [void][System.Windows.MessageBox]::Show(
                    $_.Exception.Message,
                    'Autoresearch logging error',
                    [System.Windows.MessageBoxButton]::OK,
                    [System.Windows.MessageBoxImage]::Error
                )
            } catch {
                Write-Host $msg -ForegroundColor Red
            }
        } else {
            try { Show-LaunchGuiErrorDialog -Message $msg } catch { Write-Host $msg -ForegroundColor Red }
        }
        try { Write-DebugLog $msg -Extra $safeDetails } catch {}
    }
}

function Show-LaunchGui {
    Add-Type -AssemblyName PresentationFramework, PresentationCore, WindowsBase
    Write-DebugLog "Show-LaunchGui: begin"
    $d = Read-LaunchDefaults
    Write-DebugLog "Show-LaunchGui: defaults loaded" -Extra @{ hasDefaults = [bool]$d }
    [xml]$xaml = @"
<Window xmlns="http://schemas.microsoft.com/winfx/2006/xaml/presentation"
        xmlns:x="http://schemas.microsoft.com/winfx/2006/xaml"
        Title="autoresearch launcher" Width="640" Height="340" MinWidth="600" MinHeight="320"
        WindowStartupLocation="CenterScreen" ResizeMode="CanResize" SizeToContent="Manual"
        UseLayoutRounding="True" SnapsToDevicePixels="True"
        KeyboardNavigation.TabNavigation="Cycle"
        KeyboardNavigation.DirectionalNavigation="Contained">
  <Grid Margin="10">
    <Grid.RowDefinitions>
      <RowDefinition Height="*"/>
      <RowDefinition Height="Auto"/>
    </Grid.RowDefinitions>
    <ScrollViewer Grid.Row="0" VerticalScrollBarVisibility="Auto" HorizontalScrollBarVisibility="Disabled" Focusable="False">
      <StackPanel>
        <GroupBox Header="Action" Padding="6" Margin="0,0,0,6">
          <StackPanel>
            <RadioButton x:Name="ActPreflight" TabIndex="0" Margin="0,0,0,2"><TextBlock Text="Preflight only" TextWrapping="Wrap"/></RadioButton>
            <RadioButton x:Name="ActRunNow" TabIndex="1" IsChecked="True" Margin="0,0,0,2"><TextBlock Text="Run training now" TextWrapping="Wrap"/></RadioButton>
            <RadioButton x:Name="ActRegister" TabIndex="2" Margin="0,0,0,2"><TextBlock Text="Register scheduled task" TextWrapping="Wrap"/></RadioButton>
            <RadioButton x:Name="ActRegisterRun" TabIndex="3" Margin="0,0,0,2"><TextBlock Text="Register task and run now" TextWrapping="Wrap"/></RadioButton>
            <RadioButton x:Name="ActUnregister" TabIndex="4" Margin="0,0,0,2"><TextBlock Text="Unregister scheduled task" TextWrapping="Wrap"/></RadioButton>
            <RadioButton x:Name="ActUpdate" TabIndex="5"><TextBlock Text="Update toolchain" TextWrapping="Wrap"/></RadioButton>
          </StackPanel>
        </GroupBox>
        <GroupBox Header="AI Provider" Padding="6" Margin="0,0,0,6">
          <StackPanel>
            <WrapPanel Margin="0,0,0,6">
              <RadioButton x:Name="PrvOllama" GroupName="prv" TabIndex="6" IsChecked="True" Margin="0,0,8,4"><TextBlock Text="Ollama (local by default)" TextWrapping="Wrap"/></RadioButton>
              <RadioButton x:Name="PrvOpenAI" GroupName="prv" TabIndex="7" Margin="0,0,8,4"><TextBlock Text="OpenAI" TextWrapping="Wrap"/></RadioButton>
              <RadioButton x:Name="PrvAnthropic" GroupName="prv" TabIndex="8" Margin="0,0,8,4"><TextBlock Text="Anthropic" TextWrapping="Wrap"/></RadioButton>
              <RadioButton x:Name="PrvAzure" GroupName="prv" TabIndex="9" Margin="0,0,8,4"><TextBlock Text="Azure OpenAI" TextWrapping="Wrap"/></RadioButton>
            </WrapPanel>
            <TextBlock x:Name="LblModel" Text="Model" TextWrapping="Wrap" Margin="0,0,0,2"/>
            <ComboBox x:Name="CbModel" TabIndex="10" HorizontalAlignment="Stretch" MinWidth="260" Margin="0,0,0,6" AutomationProperties.LabeledBy="{Binding ElementName=LblModel}" AutomationProperties.HelpText="Choose the model used by the selected provider."/>
            <TextBlock x:Name="LblHost" Text="Ollama endpoint (loopback is local; remote endpoints require preview)" TextWrapping="Wrap" Margin="0,0,0,2"/>
            <ComboBox x:Name="CbHost" TabIndex="11" HorizontalAlignment="Stretch" MinWidth="260" IsEditable="True" Margin="0,0,0,6" AutomationProperties.LabeledBy="{Binding ElementName=LblHost}" AutomationProperties.HelpText="Enter the Ollama base URL. A loopback endpoint is local to this device; a non-loopback or unverified endpoint requires review before prompt data is sent. This makes no claim about data retention.">
          <ComboBoxItem Content="http://127.0.0.1:11434" IsSelected="True"/>
          <ComboBoxItem Content="http://localhost:11434"/>
        </ComboBox>
            <TextBlock x:Name="LblApiKey" Text="API key (OpenAI / Anthropic / Azure)" TextWrapping="Wrap" Margin="0,0,0,2"/>
            <PasswordBox x:Name="PbApiKey" TabIndex="12" HorizontalAlignment="Stretch" MinWidth="260" Margin="0,0,0,6" AutomationProperties.LabeledBy="{Binding ElementName=LblApiKey}" AutomationProperties.HelpText="Enter the provider API key. It is used in memory only and is never persisted."/>
            <TextBlock x:Name="LblAzEp" Text="Azure endpoint" Visibility="Collapsed" TextWrapping="Wrap" Margin="0,0,0,2"/>
            <TextBox x:Name="TxtAzEp" TabIndex="13" HorizontalAlignment="Stretch" MinWidth="260" Visibility="Collapsed" Margin="0,0,0,6" AutomationProperties.LabeledBy="{Binding ElementName=LblAzEp}" AutomationProperties.HelpText="Enter the Azure OpenAI endpoint URL."/>
            <TextBlock x:Name="LblAzDp" Text="Azure deployment" Visibility="Collapsed" TextWrapping="Wrap" Margin="0,0,0,2"/>
            <TextBox x:Name="TxtAzDp" TabIndex="14" HorizontalAlignment="Stretch" MinWidth="260" Visibility="Collapsed" AutomationProperties.LabeledBy="{Binding ElementName=LblAzDp}" AutomationProperties.HelpText="Enter the Azure OpenAI deployment name."/>
          </StackPanel>
        </GroupBox>
        <GroupBox Header="Scheduler policy" Padding="6" Margin="0,0,0,6">
          <StackPanel>
            <RadioButton x:Name="PolInteractive" GroupName="policy" TabIndex="15" Margin="0,0,0,2"><TextBlock Text="Interactive - logged-on session only, no idle wait" TextWrapping="Wrap"/></RadioButton>
            <RadioButton x:Name="PolIdleOnly" GroupName="policy" TabIndex="16" IsChecked="True" Margin="0,0,0,2"><TextBlock Text="Idle-only - waits for 5 minutes idle before starting; activity or unavailable idle state stops the loop" TextWrapping="Wrap"/></RadioButton>
            <RadioButton x:Name="PolUnattended" GroupName="policy" TabIndex="17" Margin="0,0,0,2"><TextBlock Text="Unattended - S4U logon, no active desktop required" TextWrapping="Wrap"/></RadioButton>
            <TextBlock x:Name="TxtPolicySummary" TextWrapping="Wrap" Margin="0,6,0,0" Foreground="DarkSlateGray"/>
          </StackPanel>
        </GroupBox>
        <GroupBox Header="Schedule" Padding="6" Margin="0,0,0,6">
          <StackPanel>
            <TextBlock x:Name="LblFreq" Text="Frequency" TextWrapping="Wrap" Margin="0,0,0,2"/>
            <ComboBox x:Name="CbFreq" TabIndex="18" HorizontalAlignment="Stretch" MinWidth="260" Margin="0,0,0,6" AutomationProperties.LabeledBy="{Binding ElementName=LblFreq}" AutomationProperties.HelpText="Choose how often the task runs. The time field below changes with this selection.">
              <ComboBoxItem Content="Hourly"/>
              <ComboBoxItem Content="Daily" IsSelected="True"/>
              <ComboBoxItem Content="Weekly"/>
            </ComboBox>
            <TextBlock x:Name="LblTime" Text="Time (HH:mm, local)" TextWrapping="Wrap" Margin="0,0,0,2"/>
            <ComboBox x:Name="CbTime" TabIndex="19" HorizontalAlignment="Stretch" MinWidth="260" Margin="0,0,0,6" AutomationProperties.LabeledBy="{Binding ElementName=LblTime}" AutomationProperties.HelpText="Choose the time, minute, or weekday value for the selected frequency."/>
            <CheckBox x:Name="ChkHistory" TabIndex="20" IsChecked="True" Margin="0,6,0,0" AutomationProperties.Name="Enable Task Scheduler history" AutomationProperties.HelpText="Requires elevation to turn on the Task Scheduler Operational log."><TextBlock Text="Enable Task Scheduler history (requires elevation)" TextWrapping="Wrap"/></CheckBox>
          </StackPanel>
        </GroupBox>
      </StackPanel>
    </ScrollViewer>
    <StackPanel Grid.Row="1" Orientation="Horizontal" HorizontalAlignment="Right">
      <Button x:Name="BtnDefaults" TabIndex="21" MinWidth="130" Margin="0,0,6,0" AutomationProperties.Name="Save as Defaults" AutomationProperties.HelpText="Save the current launcher selections without the API key."><TextBlock Text="Save as Defaults" TextWrapping="Wrap"/></Button>
      <Button x:Name="BtnCancel" TabIndex="22" MinWidth="90" Margin="0,0,6,0" IsCancel="True" AutomationProperties.Name="Cancel" AutomationProperties.HelpText="Close the launcher without saving changes."><TextBlock Text="Cancel" TextWrapping="Wrap"/></Button>
      <Button x:Name="BtnOK" TabIndex="23" MinWidth="90" IsDefault="True" AutomationProperties.Name="OK" AutomationProperties.HelpText="Start with the current selections."><TextBlock Text="OK" TextWrapping="Wrap"/></Button>
    </StackPanel>
  </Grid>
</Window>
"@
    $reader = New-Object System.Xml.XmlNodeReader $xaml
    $window = [Windows.Markup.XamlReader]::Load($reader)
    $window.MaxWidth = [System.Windows.SystemParameters]::WorkArea.Width
    $window.MaxHeight = [System.Windows.SystemParameters]::WorkArea.Height
    Write-DebugLog "Show-LaunchGui: XAML loaded"
    $script:C = @{}
    foreach ($n in 'ActPreflight','ActRunNow','ActRegister','ActRegisterRun','ActUnregister','ActUpdate',
        'PrvOllama','PrvOpenAI','PrvAnthropic','PrvAzure','CbModel','CbHost','PbApiKey',
        'LblAzEp','TxtAzEp','LblAzDp','TxtAzDp','PolInteractive','PolIdleOnly','PolUnattended',
        'TxtPolicySummary','CbFreq','LblTime','CbTime','ChkHistory','BtnDefaults','BtnCancel','BtnOK') {
        $script:C[$n] = $window.FindName($n)
        if ($null -eq $script:C[$n]) {
            Write-DebugLog "Show-LaunchGui: FindName returned null for '$n'"
        }
    }
    $script:LaunchGuiInitializing = $true
    $script:LaunchGuiRestoringState = $false
    $script:LaunchGuiProvider = 'ollama'
    $script:LaunchGuiScheduleFrequency = 'Daily'
    $script:LaunchGuiPolicy = 'IdleOnly'

    # Apply Frequency -> Time dropdown rebuild. Defined as a script-scoped
    # function so it can be invoked both directly and from event handlers
    # without scope/marshaling surprises. Uses Items.Clear()/Items.Add()
    # because mixing ItemsSource with later Items.Add throws InvalidOperation
    # under WPF, and the previous null-then-rebind pattern intermittently
    # left CbTime stale on SelectionChanged.
    function script:Update-CbTimeForFrequency {
        param([switch]$Announce)

        if ($script:LaunchGuiRestoringState) { return }

        $freqItem = $script:C.CbFreq.SelectedItem
        $freq = if ($null -ne $freqItem) {
            if ($freqItem -is [System.Windows.Controls.ComboBoxItem]) { [string]$freqItem.Content }
            else { [string]$freqItem }
        } else { 'Daily' }
        Write-DebugLog "Update-CbTimeForFrequency: freq='$freq' (selectedType=$(if ($null -ne $freqItem){$freqItem.GetType().Name}else{'<null>'}))"
        $announcementTarget = if ($Announce -and -not $script:LaunchGuiInitializing) { $script:C.CbFreq } else { $null }
        $previousFrequency = $script:LaunchGuiScheduleFrequency
        try {
            Update-LaunchGuiScheduleState -Controls $script:C -Frequency $freq -AnnouncementTarget $announcementTarget
            $script:LaunchGuiScheduleFrequency = $freq
        } catch {
            $previousItem = @($script:C.CbFreq.Items | Where-Object { [string]$_.Content -eq $previousFrequency } | Select-Object -First 1)
            if ($previousItem.Count -gt 0) {
                $script:LaunchGuiRestoringState = $true
                try {
                    $script:C.CbFreq.SelectedItem = $previousItem[0]
                    $null = $script:C.CbFreq.Focus()
                } finally {
                    $script:LaunchGuiRestoringState = $false
                }
            }
            throw
        }
        Write-DebugLog "Update-CbTimeForFrequency: applied label='$($script:C.LblTime.Text)' selectedIndex=$($script:C.CbTime.SelectedIndex) itemsCount=$($script:C.CbTime.Items.Count)"
    }

    $script:C.CbFreq.add_SelectionChanged({
        Invoke-GuiSafe -Context 'CbFreq.SelectionChanged' -Action {
            Write-DebugLog "CbFreq.SelectionChanged fired"
            script:Update-CbTimeForFrequency -Announce
        }
    })

    function script:Update-ModelsForProvider {
        param([string]$Prv)
        if ($script:LaunchGuiRestoringState) { return }
        Write-DebugLog "Update-ModelsForProvider: prv='$Prv'"
        $previousProvider = $script:LaunchGuiProvider
        $announcementTarget = if ($script:LaunchGuiInitializing) { $null } else {
            switch ($Prv) {
                'ollama'    { $script:C.PrvOllama }
                'openai'    { $script:C.PrvOpenAI }
                'anthropic' { $script:C.PrvAnthropic }
                'azure'     { $script:C.PrvAzure }
                default     { $null }
            }
        }
        try {
            Clear-LaunchGuiValidationFeedback -Controls $script:C
            Update-LaunchGuiProviderState -Controls $script:C -Provider $Prv -AnnouncementTarget $announcementTarget
            $script:LaunchGuiProvider = $Prv
        } catch {
            if ($previousProvider -and $script:C.ContainsKey("Prv$previousProvider")) {
                $script:LaunchGuiRestoringState = $true
                try {
                    $script:C["Prv$previousProvider"].IsChecked = $true
                    $null = $script:C["Prv$previousProvider"].Focus()
                } finally {
                    $script:LaunchGuiRestoringState = $false
                }
            }
            throw
        }
    }

    $script:C.PrvOllama.Add_Checked({ Invoke-GuiSafe -Context 'PrvOllama.Checked' -Action { script:Update-ModelsForProvider 'ollama' } })
    $script:C.PrvOpenAI.Add_Checked({ Invoke-GuiSafe -Context 'PrvOpenAI.Checked' -Action { script:Update-ModelsForProvider 'openai' } })
    $script:C.PrvAnthropic.Add_Checked({ Invoke-GuiSafe -Context 'PrvAnthropic.Checked' -Action { script:Update-ModelsForProvider 'anthropic' } })
    $script:C.PrvAzure.Add_Checked({ Invoke-GuiSafe -Context 'PrvAzure.Checked' -Action { script:Update-ModelsForProvider 'azure' } })

    Invoke-GuiSafe -Context 'initial-populateModels' -Action { script:Update-ModelsForProvider 'ollama' }

    function script:Update-PolicySummary {
        if ($script:LaunchGuiRestoringState) { return }
        $policy = if ($script:C.PolInteractive.IsChecked) { 'Interactive' }
        elseif ($script:C.PolUnattended.IsChecked) { 'Unattended' }
        else { 'IdleOnly' }
        $announcementTarget = if ($script:LaunchGuiInitializing) { $null } else {
            switch ($policy) {
                'Interactive' { $script:C.PolInteractive }
                'Unattended'  { $script:C.PolUnattended }
                default       { $script:C.PolIdleOnly }
            }
        }
        $previousPolicy = $script:LaunchGuiPolicy
        try {
            Update-LaunchGuiPolicyState -Controls $script:C -Policy $policy -AnnouncementTarget $announcementTarget
            $script:LaunchGuiPolicy = $policy
        } catch {
            if ($previousPolicy) {
                $previousControl = switch ($previousPolicy) {
                    'Interactive' { $script:C.PolInteractive }
                    'Unattended'  { $script:C.PolUnattended }
                    default       { $script:C.PolIdleOnly }
                }
                $script:LaunchGuiRestoringState = $true
                try {
                    $previousControl.IsChecked = $true
                    $null = $previousControl.Focus()
                } finally {
                    $script:LaunchGuiRestoringState = $false
                }
            }
            throw
        }
        $info = Get-SchedulerPolicyInfo -Policy $policy
        Write-DebugLog "Update-PolicySummary: policy='$policy' summary='$($info.Summary)'"
    }

    $script:C.PolInteractive.Add_Checked({ Invoke-GuiSafe -Context 'PolInteractive.Checked' -Action { script:Update-PolicySummary } })
    $script:C.PolIdleOnly.Add_Checked({ Invoke-GuiSafe -Context 'PolIdleOnly.Checked' -Action { script:Update-PolicySummary } })
    $script:C.PolUnattended.Add_Checked({ Invoke-GuiSafe -Context 'PolUnattended.Checked' -Action { script:Update-PolicySummary } })

    if ($d) {
        Invoke-GuiSafe -Context 'apply-defaults' -Action {
            switch ($d.Provider) {
                'openai'    { $script:C.PrvOpenAI.IsChecked = $true }
                'anthropic' { $script:C.PrvAnthropic.IsChecked = $true }
                'azure'     { $script:C.PrvAzure.IsChecked = $true }
                default     { $script:C.PrvOllama.IsChecked = $true }
            }
            if ($d.PSObject.Properties['Model']           -and $d.Model)           { $script:C.CbModel.SelectedItem = $d.Model }
            if ($d.PSObject.Properties['OllamaHost']      -and $d.OllamaHost)      { $script:C.CbHost.Text = $d.OllamaHost }
            if ($d.PSObject.Properties['ScheduleFrequency'] -and $d.ScheduleFrequency) {
                $match = $script:C.CbFreq.Items | Where-Object { $_.Content -eq $d.ScheduleFrequency } | Select-Object -First 1
                if ($match) { $script:C.CbFreq.SelectedItem = $match }
            }
            if ($d.PSObject.Properties['AzureEndpoint']   -and $d.AzureEndpoint)   { $script:C.TxtAzEp.Text = $d.AzureEndpoint }
            if ($d.PSObject.Properties['AzureDeployment'] -and $d.AzureDeployment) { $script:C.TxtAzDp.Text = $d.AzureDeployment }
            if ($d.PSObject.Properties['SchedulerPolicy'] -and $d.SchedulerPolicy) {
                switch ($d.SchedulerPolicy) {
                    'Interactive' { $script:C.PolInteractive.IsChecked = $true }
                    'Unattended'  { $script:C.PolUnattended.IsChecked = $true }
                    default       { $script:C.PolIdleOnly.IsChecked = $true }
                }
            }
            Write-DebugLog "apply-defaults: provider=$($d.Provider) freq=$($d.ScheduleFrequency) time=$($d.ScheduleTime)"
        }
    }

    # Force the Time dropdown to align with whatever frequency is now selected
    # (handles both the no-defaults path and any defaults that did not trigger
    # SelectionChanged because the selection did not actually change).
    Invoke-GuiSafe -Context 'initial-applyFreqItems' -Action { script:Update-CbTimeForFrequency }

    if ($d -and $d.PSObject.Properties['ScheduleTime'] -and $d.ScheduleTime) {
        Invoke-GuiSafe -Context 'apply-defaults-scheduleTime' -Action {
            $items = @($script:C.CbTime.Items)
            $idx = [array]::IndexOf($items, [string]$d.ScheduleTime)
            if ($idx -ge 0) { $script:C.CbTime.SelectedIndex = $idx }
            Write-DebugLog "apply-defaults-scheduleTime: target='$($d.ScheduleTime)' index=$idx"
        }
    }

    Invoke-GuiSafe -Context 'initial-policySummary' -Action { script:Update-PolicySummary }
    $script:LaunchGuiInitializing = $false

    $Script:GuiResult = $null
    function script:Get-GuiSnapshot {
        $prv = if ($script:C.PrvOpenAI.IsChecked) { 'openai' }
               elseif ($script:C.PrvAnthropic.IsChecked) { 'anthropic' }
               elseif ($script:C.PrvAzure.IsChecked) { 'azure' }
               else { 'ollama' }
        $policy = if ($script:C.PolInteractive.IsChecked) { 'Interactive' }
                  elseif ($script:C.PolUnattended.IsChecked) { 'Unattended' }
                  else { 'IdleOnly' }
        $freqItem = $script:C.CbFreq.SelectedItem
        $freqStr = if ($null -ne $freqItem) {
            if ($freqItem -is [System.Windows.Controls.ComboBoxItem]) { [string]$freqItem.Content }
            else { [string]$freqItem }
        } else { 'Daily' }
        @{
            Provider          = $prv
            Model             = [string]$script:C.CbModel.SelectedItem
            OllamaHost        = [string]$script:C.CbHost.Text
            ApiKey            = $script:C.PbApiKey.Password
            AzureEndpoint     = $script:C.TxtAzEp.Text
            AzureDeployment   = $script:C.TxtAzDp.Text
            ScheduleFrequency = $freqStr
            ScheduleTime      = [string]$script:C.CbTime.SelectedItem
            SchedulerPolicy   = $policy
            EnableHistory     = [bool]$script:C.ChkHistory.IsChecked
            Action            = if ($script:C.ActPreflight.IsChecked) { 'Preflight' }
                                elseif ($script:C.ActRunNow.IsChecked) { 'RunNow' }
                                elseif ($script:C.ActRegister.IsChecked) { 'Register' }
                                elseif ($script:C.ActRegisterRun.IsChecked) { 'RegisterRun' }
                                elseif ($script:C.ActUnregister.IsChecked) { 'Unregister' }
                                else { 'Update' }
        }
    }

    $script:C.BtnDefaults.Add_Click({
        Invoke-GuiSafe -Context 'BtnDefaults.Click' -Action {
            $vals = script:Get-GuiSnapshot
            $persist = @{} + $vals
            $persist.Remove('ApiKey') | Out-Null
            Save-LaunchDefaults -Values $persist
            Write-DebugLog "BtnDefaults.Click: saved defaults"
        }
    })
    $script:C.BtnCancel.Add_Click({
        Invoke-GuiSafe -Context 'BtnCancel.Click' -Action {
            Write-DebugLog "BtnCancel.Click"
            $window.DialogResult = $false
            $window.Close()
        }
    })
    $script:C.BtnOK.Add_Click({
        Invoke-GuiSafe -Context 'BtnOK.Click' -Action {
            $Script:GuiResult = script:Get-GuiSnapshot
            $submissionValidation = Invoke-LaunchGuiSubmissionValidation -Controls $script:C -Snapshot $Script:GuiResult
            if (-not $submissionValidation.Accepted) {
                Write-DebugLog 'BtnOK.Click: required provider value missing' -Extra @{
                    provider = $Script:GuiResult.Provider
                    field = $submissionValidation.Issue.ControlName
                    action = $Script:GuiResult.Action
                }
                return
            }
            Write-DebugLog "BtnOK.Click: snapshot collected" -Extra @{
                provider = $Script:GuiResult.Provider
                model    = $Script:GuiResult.Model
                freq     = $Script:GuiResult.ScheduleFrequency
                time     = $Script:GuiResult.ScheduleTime
                policy   = $Script:GuiResult.SchedulerPolicy
                action   = $Script:GuiResult.Action
            }
            $window.DialogResult = $true
            $window.Close()
        }
    })
    $window.Add_ContentRendered({
        Invoke-GuiSafe -Context 'Window.ContentRendered' -Action {
            # Put initial focus on the main action so keyboard users can start
            # interacting immediately without tabbing through the chrome.
            if ($script:C.ActRunNow) { $null = $script:C.ActRunNow.Focus() }
        }
    })
    Write-DebugLog "Show-LaunchGui: showing dialog"
    $ok = $window.ShowDialog()
    Write-DebugLog "Show-LaunchGui: dialog closed result=$ok"
    if (-not $ok) { return $null }
    return $Script:GuiResult
}

function Invoke-FromGui {
    param($Gui)
    $Script:Provider = $Gui.Provider
    $Script:Model = $Gui.Model
    if ($Gui.OllamaHost) { $Script:OllamaHost = $Gui.OllamaHost }
    $Script:ApiKey = $Gui.ApiKey
    $Script:AzureEndpoint = $Gui.AzureEndpoint
    $Script:AzureDeployment = $Gui.AzureDeployment
    $Script:ScheduleFrequency = $Gui.ScheduleFrequency
    $Script:ScheduleTime = $Gui.ScheduleTime
    $Script:SchedulerPolicy = $Gui.SchedulerPolicy
    # Mirror back to function-scope params consumed downstream.
    Set-Variable -Name Provider -Value $Gui.Provider -Scope 1
    Set-Variable -Name Model -Value $Gui.Model -Scope 1
    if ($Gui.OllamaHost) { Set-Variable -Name OllamaHost -Value $Gui.OllamaHost -Scope 1 }
    Set-Variable -Name ApiKey -Value $Gui.ApiKey -Scope 1
    Set-Variable -Name AzureEndpoint -Value $Gui.AzureEndpoint -Scope 1
    Set-Variable -Name AzureDeployment -Value $Gui.AzureDeployment -Scope 1
    Set-Variable -Name ScheduleFrequency -Value $Gui.ScheduleFrequency -Scope 1
    Set-Variable -Name ScheduleTime -Value $Gui.ScheduleTime -Scope 1
    Set-Variable -Name SchedulerPolicy -Value $Gui.SchedulerPolicy -Scope 1
}

if (Test-TruthyEnvValue $env:AUTORESEARCH_DOT_SOURCE_ONLY) {
    Write-BootstrapMessage "Import-only mode enabled via AUTORESEARCH_DOT_SOURCE_ONLY; skipping bootstrap and relaunch for target '$Script:CanonicalRepo'."
    return
}

try {
    if ($RunNow -or $RunLoop) {
        $requestedWorkload = if ($RunNow) { 'RunNow' } else { 'RunLoop' }
        $lockExitCode = Acquire-AutoresearchActionLock -Workload $requestedWorkload
        if ($lockExitCode -ne 0) { exit ([int]$lockExitCode) }
    }

    Initialize-LauncherStorage
    if ($Script:DebugEnabled) {
        Write-Json -Level info -Message "Debug logging enabled" -Extra @{
            aggregateLog = $Script:AggregateLog
            logDir       = $LogDir
            pwsh         = $PSVersionTable.PSVersion.ToString()
        }
        Write-DebugLog "Invocation parameters" -Extra @{
            Provider             = $Provider
            Model                = $Model
            OllamaHost           = $OllamaHost
            RepoRoot             = $RepoRoot
            LogDir               = $LogDir
            ScheduleFrequency    = $ScheduleFrequency
            ScheduleTime         = $ScheduleTime
            SchedulerPolicy      = $SchedulerPolicy
            RegisterTask         = [bool]$RegisterTask
            RunNow               = [bool]$RunNow
            RunLoop              = [bool]$RunLoop
            MaxLoopMinutes       = $MaxLoopMinutes
            MaxConsecutiveIterationFailures = $MaxConsecutiveIterationFailures
            PerRunTimeoutMinutes = $PerRunTimeoutMinutes
            NoAiEdit             = [bool]$NoAiEdit
            Unregister           = [bool]$Unregister
            Update               = [bool]$Update
            NoGui                = [bool]$NoGui
            BoundKeys            = @($PSBoundParameters.Keys)
        }
    }
    if ([string]::IsNullOrWhiteSpace($ScheduleTime)) {
        $ScheduleTime = Get-ScheduleTimeDefault -Frequency $ScheduleFrequency
    }
    Initialize-LaunchConfig -Bound $PSBoundParameters
    # Defaults may select a custom log directory, so protect the final path
    # after persisted configuration has been applied as well.
    Initialize-LauncherStorage
    $scheduleOpts = Get-ScheduleTimeOptions -Frequency $ScheduleFrequency
    if ($scheduleOpts -notcontains $ScheduleTime) {
        if ($PSBoundParameters.ContainsKey('ScheduleTime')) {
            Test-ScheduleTime -Frequency $ScheduleFrequency -Value $ScheduleTime
        } else {
            $ScheduleTime = Get-ScheduleTimeDefault -Frequency $ScheduleFrequency
        }
    }
    $actionGiven = ($RegisterTask -or $RunNow -or $RunLoop -or $Unregister -or $Update -or $TaskSupervisor)
    if ($TaskSupervisor -and ($RegisterTask -or $RunNow -or $RunLoop -or $Unregister -or $Update)) {
        throw '-TaskSupervisor cannot be combined with other action switches.'
    }
    if (-not $NoGui -and -not $actionGiven) {
        $gui = Show-LaunchGui
        if (-not $gui) { exit 0 }
        Invoke-FromGui -Gui $gui
        switch ($gui.Action) {
            'Preflight'   { }
            'RunNow'      { $RunNow = $true }
            'Register'    { $RegisterTask = $true }
            'RegisterRun' { $RegisterTask = $true; $RunNow = $true }
            'Unregister'  { $Unregister = $true }
            'Update'      { $Update = $true }
        }
    }
    if (($RunNow -or $RunLoop) -and
        ($null -eq $Script:AutoresearchLoopLock -or -not $Script:AutoresearchLoopLock.Acquired)) {
        $requestedWorkload = if ($RunNow) { 'RunNow' } else { 'RunLoop' }
        $lockExitCode = Acquire-AutoresearchActionLock -Workload $requestedWorkload
        if ($lockExitCode -ne 0) { exit ([int]$lockExitCode) }
    }
    if ($Unregister) {
        Unregister-LauncherTask
        exit 0
    }
    if ($TaskSupervisor) {
        $code = Invoke-TaskLaunchSupervisor
        exit ([int]$code)
    }
    if ($RunNow -and $Script:AutoresearchLoopLock.RecoveredStaleOwner) {
        $recoveryDetails = @{ staleOwnerRecovered = $true }
        if ($null -ne $Script:AutoresearchLoopLock.PreviousOwner) {
            $recoveryDetails.staleOwnerProcessId = $Script:AutoresearchLoopLock.PreviousOwner.ProcessId
            $recoveryDetails.staleOwnerStartTimeUtc = $Script:AutoresearchLoopLock.PreviousOwner.ProcessStartTimeUtc
        }
        Write-Json -Level warn -Message 'Recovered a stale autoresearch repository lock owner' -Extra $recoveryDetails
    }
    Invoke-Preflight
    if ($Update) {
        Invoke-Update
    }
    if ($RegisterTask) {
        Register-LauncherTask
    }
    if ($RunNow) {
        $code = Invoke-Workload
        exit ([int]$code)
    }
    if ($RunLoop) {
        $code = Invoke-AutoresearchLoop
        exit ([int]$code)
    }
    if (-not ($RegisterTask -or $Update)) {
        $scriptPath = if ($PSCommandPath) { $PSCommandPath } else { $Script:CanonicalScript }
        $powerShellCommand = if ($PSVersionTable.PSEdition -eq 'Desktop') { 'powershell.exe' } else { 'pwsh.exe' }
        Write-Json -Level info -Message 'Preflight OK. No action selected; nothing to do.'
        Write-Host ''
        Write-Host 'Preflight OK. Re-run with one of:' -ForegroundColor Cyan
        Write-Host "  $powerShellCommand -File `"$scriptPath`"                 # GUI launcher"
        Write-Host "  $powerShellCommand -File `"$scriptPath`" -NoGui -RunNow  # single training run via ai-powered"
        Write-Host "  $powerShellCommand -File `"$scriptPath`" -NoGui -RunLoop  # autoresearch experiment loop"
        Write-Host "  $powerShellCommand -File `"$scriptPath`" -NoGui -RunLoop -MaxLoopMinutes 120  # loop with 2-hour limit"
        Write-Host "  $powerShellCommand -File `"$scriptPath`" -NoGui -RegisterTask -ScheduleFrequency $ScheduleFrequency -ScheduleTime $ScheduleTime -SchedulerPolicy $SchedulerPolicy"
        Write-Host "  $powerShellCommand -File `"$scriptPath`" -NoGui -RegisterTask -SchedulerPolicy Unattended -ScheduleFrequency $ScheduleFrequency -ScheduleTime $ScheduleTime"
        Write-Host "  $powerShellCommand -File `"$scriptPath`" -NoGui -Unregister"
        Write-Host "  $powerShellCommand -File `"$scriptPath`" -NoGui -Update"
        Write-Host ''
    }
    exit 0
} catch {
    $errMessage = $_.Exception.Message
    try { Write-Json -Level error -Message $errMessage } catch {}
    Write-Error $errMessage -ErrorAction Continue
    exit (Get-LauncherErrorExitCode -ErrorRecord $_)
} finally {
    if ($null -ne $Script:AutoresearchLoopLock) {
        $loopLock = $Script:AutoresearchLoopLock
        $Script:AutoresearchLoopLock = $null
        Exit-AutoresearchLoopLock -Lock $loopLock
    }
}
