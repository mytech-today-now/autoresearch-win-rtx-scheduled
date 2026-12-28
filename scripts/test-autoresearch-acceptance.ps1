#Requires -Version 5.1
[CmdletBinding()]
param()

$ErrorActionPreference = "Stop"
$HarnessRoot = Split-Path -Parent $PSScriptRoot
$LaunchPath = Join-Path $PSScriptRoot "launch.ps1"
$PreviousDotSourceOnly = $env:AUTORESEARCH_DOT_SOURCE_ONLY
$env:AUTORESEARCH_DOT_SOURCE_ONLY = "1"
. $LaunchPath

function Assert-True {
    param(
        [bool]$Condition,
        [string]$Message
    )
    if (-not $Condition) { throw $Message }
}

function New-TestRoot {
    param([string]$Name)
    $path = Join-Path $env:TEMP ("autoresearch-$Name-" + [guid]::NewGuid().ToString("N"))
    New-Item -ItemType Directory -Path $path -Force | Out-Null
    return $path
}

function Get-TestGitExecutablePath {
    $gitCommand = Get-Command git.exe -CommandType Application -ErrorAction Stop | Select-Object -First 1
    if ($null -eq $gitCommand -or [string]::IsNullOrWhiteSpace($gitCommand.Source)) {
        throw "Could not resolve a Git executable for the acceptance fixture."
    }
    return [string]$gitCommand.Source
}

function New-DirectoryIfMissing {
    param([Parameter(Mandatory)][string]$Path)
    if (-not (Test-Path -LiteralPath $Path)) {
        New-Item -ItemType Directory -Path $Path -Force | Out-Null
    }
}

function Write-ProviderVerificationFixture {
    param([Parameter(Mandatory)][string]$Root)
    New-Item -ItemType Directory -Path (Join-Path $Root 'scripts') -Force | Out-Null
    New-Item -ItemType Directory -Path (Join-Path $Root 'src') -Force | Out-Null
    Set-Content -LiteralPath (Join-Path $Root '.gitignore') -Value @'
.env
.env.*
!.env.example
'@ -Encoding ASCII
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
    $git = Get-TestGitExecutablePath
    & $git -C $Root init --quiet 2>&1 | Out-Null
    Assert-True ($LASTEXITCODE -eq 0) "Could not initialize the disposable provider-verification repository."
}

function Invoke-LauncherForTest {
    param(
        [string[]]$Arguments,
        [hashtable]$Environment = @{},
        [string]$ScriptPath = $LaunchPath
    )
    if (-not $Environment.ContainsKey("AUTORESEARCH_DOT_SOURCE_ONLY")) {
        $Environment["AUTORESEARCH_DOT_SOURCE_ONLY"] = "0"
    }
    $previous = @{}
    foreach ($key in $Environment.Keys) {
        $previous[$key] = [Environment]::GetEnvironmentVariable($key, "Process")
        [Environment]::SetEnvironmentVariable($key, [string]$Environment[$key], "Process")
    }
    $previousErrorActionPreference = $ErrorActionPreference
    try {
        $ErrorActionPreference = "Continue"
        $output = & powershell -NoProfile -ExecutionPolicy Bypass -File $ScriptPath @Arguments 2>&1
        return [pscustomobject]@{ ExitCode = $LASTEXITCODE; Output = @($output) }
    }
    finally {
        $ErrorActionPreference = $previousErrorActionPreference
        foreach ($key in $Environment.Keys) {
            [Environment]::SetEnvironmentVariable($key, $previous[$key], "Process")
        }
    }
}

function Invoke-ProviderVerificationForTest {
    param(
        [Parameter(Mandatory)][string]$Root,
        [string]$PreloadPath
    )
    Push-Location $Root
    $previousErrorActionPreference = $ErrorActionPreference
    try {
        $ErrorActionPreference = "Continue"
        $nodeArguments = @()
        if (-not [string]::IsNullOrWhiteSpace($PreloadPath)) {
            $preloadUri = ([System.Uri]::new([System.IO.Path]::GetFullPath($PreloadPath))).AbsoluteUri
            $nodeArguments += @('--import', $preloadUri)
        }
        $nodeArguments += (Join-Path $HarnessRoot 'scripts/verify-ai-provider.mjs')
        $output = & node @nodeArguments 2>&1
        return [pscustomobject]@{ ExitCode = $LASTEXITCODE; Output = @($output) }
    }
    finally {
        $ErrorActionPreference = $previousErrorActionPreference
        Pop-Location
    }
}

function ConvertTo-SingleQuotedLiteral {
    param([Parameter(Mandatory)][string]$Value)
    return "'" + ($Value -replace "'", "''") + "'"
}

function New-FakeGitCommand {
    param(
        [Parameter(Mandatory)][string]$Root,
        [Parameter(Mandatory)][string]$LogPath,
        [switch]$DirtyStatus
    )
    $bin = Join-Path $Root "bin"
    New-Item -ItemType Directory -Path $bin -Force | Out-Null
    $statusEcho = if ($DirtyStatus) { "echo  M tracked.txt`r`necho ?? untracked.sentinel" } else { 'echo.' }
    $content = @"
@echo off
setlocal
echo %*>>"$LogPath"
if /i "%1"=="clone" exit /b 81
echo %* | findstr /i "status" >nul
if not errorlevel 1 (
    $statusEcho
)
exit /b 0
"@
    Set-Content -LiteralPath (Join-Path $bin "git.cmd") -Value $content -Encoding ASCII
    return $bin
}

function Invoke-LauncherDotSourceForTest {
    param(
        [string[]]$Arguments,
        [hashtable]$Environment = @{},
        [string]$ScriptPath = $LaunchPath
    )
    if (-not $Environment.ContainsKey("AUTORESEARCH_DOT_SOURCE_ONLY")) {
        $Environment["AUTORESEARCH_DOT_SOURCE_ONLY"] = "1"
    }
    $previous = @{}
    foreach ($key in $Environment.Keys) {
        $previous[$key] = [Environment]::GetEnvironmentVariable($key, "Process")
        [Environment]::SetEnvironmentVariable($key, [string]$Environment[$key], "Process")
    }
    try {
        $quotedArgs = @()
        foreach ($arg in $Arguments) {
            $quotedArgs += (ConvertTo-SingleQuotedLiteral $arg)
        }
        $argText = if ($quotedArgs.Count -gt 0) { ' ' + ($quotedArgs -join ' ') } else { '' }
        $command = @"
`$ErrorActionPreference = 'Stop'
. $(ConvertTo-SingleQuotedLiteral $ScriptPath)$argText
if (-not (Get-Command Invoke-Bootstrap -ErrorAction SilentlyContinue)) {
    throw 'Invoke-Bootstrap was not loaded.'
}
"@
        $output = & powershell -NoProfile -ExecutionPolicy Bypass -Command $command 2>&1
        return [pscustomobject]@{ ExitCode = $LASTEXITCODE; Output = @($output) }
    }
    finally {
        foreach ($key in $Environment.Keys) {
            [Environment]::SetEnvironmentVariable($key, $previous[$key], "Process")
        }
    }
}

function Test-ProviderAndManifests {
    Write-Host "Acceptance: provider manifests"
    $package = Get-Content -LiteralPath (Join-Path $HarnessRoot "package.json") -Raw | ConvertFrom-Json
    $lockText = Get-Content -LiteralPath (Join-Path $HarnessRoot "package-lock.json") -Raw
    Assert-True (-not [string]::IsNullOrWhiteSpace($package.dependencies."ai-powered")) "package.json must include ai-powered."
    Assert-True ($lockText.Contains('"":') -and $lockText.Contains('"ai-powered"')) "package-lock.json must include ai-powered at the root."
    Push-Location $HarnessRoot
    try {
        & node scripts/verify-ai-provider.mjs
        Assert-True ($LASTEXITCODE -eq 0) "Provider verification failed."
    }
    finally { Pop-Location }
}

function Test-ImportOnlyBootstrapBoundary {
    Write-Host "Acceptance: import-only bootstrap boundary"
    $root = New-TestRoot "import-only-bootstrap"
    $fakeGitLog = Join-Path $root "git-invocations.log"
    $fakeGitBin = New-FakeGitCommand -Root $root -LogPath $fakeGitLog
    $checkout = Join-Path $root "checkout"
    New-DirectoryIfMissing $checkout
    $scriptCopy = Join-Path $checkout "launch.ps1"
    Copy-Item -LiteralPath $LaunchPath -Destination $scriptCopy
    $result = Invoke-LauncherDotSourceForTest -Environment @{ PATH = "$fakeGitBin;$env:PATH" } -ScriptPath $scriptCopy
    Assert-True ($result.ExitCode -eq 0) "Import-only dot-source should succeed."
    Assert-True (-not (Test-Path -LiteralPath $fakeGitLog)) "Import-only dot-source must not invoke git."
}

function Test-DirtyCanonicalBootstrapRefusal {
    Write-Host "Acceptance: dirty canonical bootstrap refusal"
    $root = New-TestRoot "dirty-canonical"
    $fakeGitLog = Join-Path $root "git-invocations.log"
    $fakeGitBin = New-FakeGitCommand -Root $root -LogPath $fakeGitLog -DirtyStatus
    # The launcher uses this fixed canonical directory name in every checkout.
    $repoName = 'autoresearch-win-rtx-scheduled'
    $canonicalRepo = Join-Path (Join-Path $root "myTech.Today") $repoName
    New-DirectoryIfMissing $canonicalRepo
    New-DirectoryIfMissing (Join-Path $canonicalRepo ".git")
    $trackedSentinel = Join-Path $canonicalRepo "tracked.txt"
    $untrackedSentinel = Join-Path $canonicalRepo "untracked.sentinel"
    $ignoredSentinel = Join-Path $canonicalRepo "ignored.sentinel"
    Set-Content -LiteralPath $trackedSentinel -Value "tracked user edit" -Encoding ASCII
    Set-Content -LiteralPath $untrackedSentinel -Value "untracked user data" -Encoding ASCII
    Set-Content -LiteralPath $ignoredSentinel -Value "ignored user data" -Encoding ASCII
    $checkout = Join-Path $root "checkout"
    New-DirectoryIfMissing $checkout
    $scriptCopy = Join-Path $checkout "launch.ps1"
    Copy-Item -LiteralPath $LaunchPath -Destination $scriptCopy
    $envMap = @{
        HOMEDRIVE = $root
        PATH      = "$fakeGitBin;$env:PATH"
    }
    $result = Invoke-LauncherForTest -Arguments @("-NoGui") -Environment $envMap -ScriptPath $scriptCopy
    Assert-True ($result.ExitCode -ne 0) "Dirty canonical install should be refused."
    Assert-True ((Get-Content -LiteralPath $trackedSentinel -Raw) -eq "tracked user edit`r`n") "Tracked user edit was not preserved."
    Assert-True ((Get-Content -LiteralPath $untrackedSentinel -Raw) -eq "untracked user data`r`n") "Untracked user data was not preserved."
    Assert-True ((Get-Content -LiteralPath $ignoredSentinel -Raw) -eq "ignored user data`r`n") "Ignored user data was not preserved."
    $output = $result.Output -join "`n"
    Assert-True ($output -match '(?s)Refusing to bootstrap canonical install at .*because it has local changes') "Refusal message missing."
    Assert-True ($output -match 'tracked.txt') "Tracked status entry missing."
    Assert-True ($output -match 'untracked.sentinel') "Untracked status entry missing."
    $logText = if (Test-Path -LiteralPath $fakeGitLog) { Get-Content -LiteralPath $fakeGitLog -Raw } else { '' }
    Assert-True ($logText -match '\bstatus\b') "Bootstrap safety check did not query git status."
    Assert-True ($logText -notmatch '\bpull\b') "Dirty install must not pull."
    Assert-True ($logText -notmatch '\bclone\b') "Dirty install must not clone."
}

function Test-RevisionPinnedBootstrapRecovery {
    Write-Host "Acceptance: revision-pinned bootstrap and rollback against local bare remote"
    $root = New-TestRoot "revision-pinned-bootstrap"
    $tempRoot = [System.IO.Path]::GetFullPath($env:TEMP).TrimEnd([System.IO.Path]::DirectorySeparatorChar, [System.IO.Path]::AltDirectorySeparatorChar)
    $fullRoot = [System.IO.Path]::GetFullPath($root)
    $tempPrefix = $tempRoot + [System.IO.Path]::DirectorySeparatorChar
    if (-not $fullRoot.StartsWith($tempPrefix, [System.StringComparison]::OrdinalIgnoreCase)) {
        throw "Refusing to create the bootstrap acceptance fixture outside the temporary directory."
    }

    try {
        $git = Get-TestGitExecutablePath
        $remote = Join-Path $root "remote.git"
        $seed = Join-Path $root "seed"
        $canonical = Join-Path (Join-Path $root "myTech.Today") "autoresearch-win-rtx-scheduled"
        $childLog = Join-Path $root "fake-child.log"
        $runnerPath = Join-Path $root "invoke-bootstrap-fixture.ps1"
        $bootstrapSourcePath = Join-Path $root "bootstrap-source.ps1"

        $bootstrapSource = [System.IO.File]::ReadAllText($LaunchPath)
        $publicRepoUrl = "'https://github.com/mytech-today-now/autoresearch-win-rtx-scheduled.git'"
        $bootstrapSource = $bootstrapSource.Replace($publicRepoUrl, (ConvertTo-SingleQuotedLiteral $remote))
        [System.IO.File]::WriteAllText($bootstrapSourcePath, $bootstrapSource)

        & $git init --bare $remote 2>$null | Out-Null
        Assert-True ($LASTEXITCODE -eq 0) "Could not initialize the disposable local bare remote."
        & $git -C $remote symbolic-ref HEAD refs/heads/main
        Assert-True ($LASTEXITCODE -eq 0) "Could not select main on the disposable local bare remote."
        & $git init $seed 2>$null | Out-Null
        Assert-True ($LASTEXITCODE -eq 0) "Could not initialize the disposable seed repository."
        & $git -C $seed branch -M main
        Assert-True ($LASTEXITCODE -eq 0) "Could not set the disposable seed branch to main."
        & $git -C $seed config user.name BootstrapAcceptance
        & $git -C $seed config user.email bootstrap-acceptance@example.invalid
        New-Item -ItemType Directory -Path (Join-Path $seed "scripts") -Force | Out-Null
        Copy-Item -LiteralPath $bootstrapSourcePath -Destination (Join-Path $seed "scripts\launch.ps1")
        Set-Content -LiteralPath (Join-Path $seed "tracked.txt") -Value "baseline" -Encoding ASCII
        & $git -C $seed add -- tracked.txt scripts/launch.ps1
        Assert-True ($LASTEXITCODE -eq 0) "Could not stage the disposable baseline commit."
        & $git -C $seed commit --quiet -m baseline
        Assert-True ($LASTEXITCODE -eq 0) "Could not create the disposable baseline commit."
        & $git -C $seed remote add origin $remote
        Assert-True ($LASTEXITCODE -eq 0) "Could not connect the seed repository to its local bare remote."
        & $git -C $seed push --quiet --set-upstream origin main
        Assert-True ($LASTEXITCODE -eq 0) "Could not publish the disposable baseline to the local bare remote."
        & $git clone --quiet --branch main $remote $canonical
        Assert-True ($LASTEXITCODE -eq 0) "Could not create the disposable canonical checkout."
        $priorRevision = (& $git -C $canonical rev-parse --verify "HEAD^{commit}").Trim()
        Assert-True ($LASTEXITCODE -eq 0) "Could not capture the disposable checkout's baseline revision."

        Set-Content -LiteralPath (Join-Path $seed "tracked.txt") -Value "approved target" -Encoding ASCII
        & $git -C $seed add -- tracked.txt
        Assert-True ($LASTEXITCODE -eq 0) "Could not stage the disposable target revision."
        & $git -C $seed commit --quiet -m moved-main
        Assert-True ($LASTEXITCODE -eq 0) "Could not create the disposable target revision."
        & $git -C $seed push --quiet origin main
        Assert-True ($LASTEXITCODE -eq 0) "Could not move main on the local bare remote."
        $targetRevision = (& $git -C $seed rev-parse --verify "HEAD^{commit}").Trim()
        Assert-True ($LASTEXITCODE -eq 0) "Could not capture the disposable target revision."

        $runner = @"
param(
    [Parameter(Mandatory)][string]`$BootstrapSourcePath,
    [Parameter(Mandatory)][string]`$BootstrapRoot,
    [Parameter(Mandatory)][string]`$ApprovedRevision,
    [Parameter(Mandatory)][string]`$ChildLogPath,
    [switch]`$FailAfterMerge
)
`$ErrorActionPreference = 'Continue'
`$env:AUTORESEARCH_DOT_SOURCE_ONLY = '1'
function Start-Process {
    [CmdletBinding()]
    param([string]`$FilePath, [object[]]`$ArgumentList, [switch]`$NoNewWindow, [switch]`$PassThru, [switch]`$Wait)
    [System.IO.File]::AppendAllText(`$ChildLogPath, (`$FilePath + '|' + (`$ArgumentList -join '|') + [Environment]::NewLine))
    return [pscustomobject]@{ ExitCode = 0 }
}
function git {
    `$gitArguments = @(`$args)
    & git.exe @gitArguments 2>`$null
    `$commandExitCode = `$LASTEXITCODE
    if (`$FailAfterMerge -and `$gitArguments.Count -ge 3 -and `$gitArguments[0] -ieq '-C' -and `$gitArguments[2] -ieq 'merge' -and `$commandExitCode -eq 0) {
        `$commandExitCode = 86
    }
    `$global:LASTEXITCODE = `$commandExitCode
}
`$env:HOMEDRIVE = `$BootstrapRoot
. `$BootstrapSourcePath -NoBootstrap
Invoke-Bootstrap -ForwardArgs @('-NoGui') -BootstrapRevision `$ApprovedRevision
"@
        Set-Content -LiteralPath $runnerPath -Value $runner -Encoding ASCII

        $childArguments = @(
            "-BootstrapSourcePath", $bootstrapSourcePath,
            "-BootstrapRoot", $root,
            "-ApprovedRevision", $priorRevision,
            "-ChildLogPath", $childLog
        )
        $previousErrorActionPreference = $ErrorActionPreference
        try {
            $ErrorActionPreference = "Continue"
            $unapprovedOutput = & powershell -NoProfile -ExecutionPolicy Bypass -File $runnerPath @childArguments 2>&1
            $unapprovedExitCode = $LASTEXITCODE
        }
        finally { $ErrorActionPreference = $previousErrorActionPreference }
        Assert-True ($unapprovedExitCode -ne 0) "A moved main was accepted with the stale revision pin."
        Assert-True (($unapprovedOutput -join "`n") -match "does not match origin/main") "The stale pin refusal did not explain the origin/main mismatch. Output: $($unapprovedOutput -join "`n")"
        $observedRevision = (& $git -C $canonical rev-parse --verify "HEAD^{commit}").Trim()
        Assert-True ($observedRevision -ceq $priorRevision) "The unapproved moved main changed the canonical HEAD."
        Assert-True (-not (Test-Path -LiteralPath $childLog)) "The unapproved moved main launched the fake child."

        $targetPinIndex = [Array]::IndexOf($childArguments, $priorRevision)
        $childArguments[$targetPinIndex] = $targetRevision
        $childArguments += "-FailAfterMerge"
        try {
            $ErrorActionPreference = "Continue"
            $failedUpdateOutput = & powershell -NoProfile -ExecutionPolicy Bypass -File $runnerPath @childArguments 2>&1
            $failedUpdateExitCode = $LASTEXITCODE
        }
        finally { $ErrorActionPreference = $previousErrorActionPreference }
        Assert-True ($failedUpdateExitCode -ne 0) "The injected post-merge update failure unexpectedly succeeded."
        Assert-True (($failedUpdateOutput -join "`n") -match "Restored prior\s+commit") "The failed update did not report its verified rollback. Output: $($failedUpdateOutput -join "`n")"
        $observedRevision = (& $git -C $canonical rev-parse --verify "HEAD^{commit}").Trim()
        Assert-True ($observedRevision -ceq $priorRevision) "The failed approved update did not restore the prior HEAD."
        $knownGoodRevision = (& $git -C $canonical rev-parse --verify refs/autoresearch/bootstrap/known-good).Trim()
        Assert-True ($knownGoodRevision -ceq $priorRevision) "The known-good reference does not retain the prior revision."
        Assert-True ((Get-Content -LiteralPath (Join-Path $canonical "tracked.txt") -Raw).Trim() -ceq "baseline") "The failed update did not restore the prior working tree."
        Assert-True (-not (Test-Path -LiteralPath $childLog)) "The failed approved update launched the fake child."
    }
    finally {
        if (Test-Path -LiteralPath $fullRoot -PathType Container) {
            Remove-Item -LiteralPath $fullRoot -Recurse -Force -ErrorAction Stop
        }
    }
}

function Test-ProviderVerificationFixtures {
    Write-Host "Acceptance: provider verification fixtures"

    $launcherRoot = New-TestRoot "provider-launcher"
    Write-ProviderVerificationFixture -Root $launcherRoot
    Set-Content -LiteralPath (Join-Path $launcherRoot "scripts\launch.ps1") -Value @'
param([string]$ApiKey)
if ($ApiKey) {
    [Environment]::SetEnvironmentVariable('OPENAI_API_KEY', $ApiKey, 'Process')
    [Environment]::SetEnvironmentVariable('ANTHROPIC_API_KEY', $ApiKey, 'Process')
    [Environment]::SetEnvironmentVariable('AZURE_OPENAI_API_KEY', $ApiKey, 'Process')
}
'@ -Encoding ASCII
    $launcherResult = Invoke-ProviderVerificationForTest -Root $launcherRoot
    Assert-True ($launcherResult.ExitCode -eq 0) "Launcher env forwarding should pass verification."
    Assert-True (($launcherResult.Output -join "`n") -match 'Provider verification passed') "Launcher verification should report success."

    $directRoot = New-TestRoot "provider-direct"
    Write-ProviderVerificationFixture -Root $directRoot
    $providerPackage = "open" + "ai"
    Set-Content -LiteralPath (Join-Path $directRoot "src\sample.mjs") -Value @"
import OpenAI from "$providerPackage";
export const client = new OpenAI({ apiKey: process.env.OPENAI_API_KEY });
"@ -Encoding ASCII
    $directResult = Invoke-ProviderVerificationForTest -Root $directRoot
    Assert-True ($directResult.ExitCode -ne 0) "Direct provider imports must fail verification."
    Assert-True (($directResult.Output -join "`n") -match 'disallowed direct provider usage') "Direct provider failure message missing."

    $copyRoot = New-TestRoot "provider-launch-copy"
    Write-ProviderVerificationFixture -Root $copyRoot
    $providerPackage = "open" + "ai"
    Set-Content -LiteralPath (Join-Path $copyRoot "scripts\launch copy 2.ps1") -Value @"
# import OpenAI from "$providerPackage";
"@ -Encoding ASCII
    $copyResult = Invoke-ProviderVerificationForTest -Root $copyRoot
    Assert-True ($copyResult.ExitCode -ne 0) "Copied launchers must be scanned for direct provider usage."
    Assert-True (($copyResult.Output -join "`n") -match 'disallowed direct provider usage') "Copied launcher failure message missing."

    $pythonRoot = New-TestRoot "provider-python"
    Write-ProviderVerificationFixture -Root $pythonRoot
    Set-Content -LiteralPath (Join-Path $pythonRoot "train.py") -Value @'
provider_name = "openai"
'@ -Encoding ASCII
    $pythonResult = Invoke-ProviderVerificationForTest -Root $pythonRoot
    Assert-True ($pythonResult.ExitCode -ne 0) "Python provider literals must fail verification."
    Assert-True (($pythonResult.Output -join "`n") -match 'disallowed direct provider usage') "Python provider failure message missing."

    $envRoot = New-TestRoot "provider-env"
    Write-ProviderVerificationFixture -Root $envRoot
    Set-Content -LiteralPath (Join-Path $envRoot ".env") -Value @'
OPENAI_API_KEY=local-secret
ANTHROPIC_API_KEY=local-secret
AZURE_OPENAI_API_KEY=local-secret
'@ -Encoding ASCII
    $envResult = Invoke-ProviderVerificationForTest -Root $envRoot
    Assert-True ($envResult.ExitCode -eq 0) "Local .env files should not fail verification."
    Assert-True (($envResult.Output -join "`n") -match 'Provider verification passed') "Local .env verification should report success."
}

function Test-ProviderTrackedEnvironmentPolicy {
    Write-Host "Acceptance: tracked and local environment-file policy"
    $root = New-TestRoot "provider-env-policy"
    $fullRoot = [System.IO.Path]::GetFullPath($root)
    $tempRoot = [System.IO.Path]::GetFullPath($env:TEMP).TrimEnd([System.IO.Path]::DirectorySeparatorChar, [System.IO.Path]::AltDirectorySeparatorChar)
    $tempPrefix = $tempRoot + [System.IO.Path]::DirectorySeparatorChar
    $previousIndexPath = [Environment]::GetEnvironmentVariable('GIT_INDEX_FILE', 'Process')
    $hadPreviousIndexPath = Test-Path Env:GIT_INDEX_FILE

    if (-not $fullRoot.StartsWith($tempPrefix, [System.StringComparison]::OrdinalIgnoreCase)) {
        throw "Refusing to create the provider-verification fixture outside the temporary directory."
    }

    try {
        Write-ProviderVerificationFixture -Root $root
        $git = Get-TestGitExecutablePath
        $environmentPath = Join-Path $root '.env'
        $environmentExamplePath = Join-Path $root '.env.example'
        $readGuardPath = Join-Path $root 'scripts\issue17-env-read-guard.mjs'
        $syntheticMarker = 'ISSUE17_SYNTHETIC_CREDENTIAL_MARKER'
        Set-Content -LiteralPath $environmentPath -Value "OPENAI_API_KEY=$syntheticMarker" -Encoding ASCII
        Set-Content -LiteralPath $readGuardPath -Value @'
import fs from "node:fs";
import path from "node:path";
import { syncBuiltinESMExports } from "node:module";

function isEnvironmentPath(value) {
  const filePath = typeof value === "string" ? value : Buffer.isBuffer(value) ? value.toString() : "";
  return filePath.length > 0 && path.basename(filePath).toLowerCase().startsWith(".env");
}

for (const name of ["readFileSync", "readFile", "openSync", "open", "createReadStream"]) {
  const original = fs[name];
  fs[name] = function (filePath, ...args) {
    if (isEnvironmentPath(filePath)) {
      throw new Error("Issue 17 test guard blocked environment-file content access.");
    }
    return original.call(this, filePath, ...args);
  };
}

syncBuiltinESMExports();
'@ -Encoding ASCII

        $fixtureContentsBefore = [System.IO.File]::ReadAllText($environmentPath, [System.Text.Encoding]::ASCII)
        $localIndexPath = Join-Path $root 'issue17-local.index'
        $env:GIT_INDEX_FILE = $localIndexPath
        & $git -C $root read-tree --empty 2>&1 | Out-Null
        Assert-True ($LASTEXITCODE -eq 0) "Could not create the temporary empty Git index for the local environment fixture."
        & $git -C $root check-ignore --quiet -- .env 2>&1 | Out-Null
        Assert-True ($LASTEXITCODE -eq 0) "The synthetic local .env fixture is not ignored."
        $localResult = Invoke-ProviderVerificationForTest -Root $root -PreloadPath $readGuardPath
        Assert-True ($localResult.ExitCode -eq 0) "An ignored untracked .env file should pass verification. Output: $($localResult.Output -join "`n")"
        Assert-True (($localResult.Output -join "`n") -notmatch 'test guard blocked') "The verifier attempted to read ignored local environment contents."
        Assert-True (-not (($localResult.Output -join "`n").Contains($syntheticMarker))) "Verifier output exposed the synthetic environment marker."
        Assert-True ([string]::Equals([System.IO.File]::ReadAllText($environmentPath, [System.Text.Encoding]::ASCII), $fixtureContentsBefore, [System.StringComparison]::Ordinal)) "Verification changed the ignored local .env fixture."

        Set-Content -LiteralPath $environmentExamplePath -Value 'OPENAI_API_KEY=replace-me' -Encoding ASCII
        $templateIndexPath = Join-Path $root 'issue17-template.index'
        $env:GIT_INDEX_FILE = $templateIndexPath
        & $git -C $root read-tree --empty 2>&1 | Out-Null
        Assert-True ($LASTEXITCODE -eq 0) "Could not create the temporary Git index for the .env.example fixture."
        & $git -C $root add --force -- .env.example 2>&1 | Out-Null
        Assert-True ($LASTEXITCODE -eq 0) "Could not add the placeholder template to the temporary Git index."
        $templateResult = Invoke-ProviderVerificationForTest -Root $root -PreloadPath $readGuardPath
        Assert-True ($templateResult.ExitCode -eq 0) "Tracked .env.example should remain permitted. Output: $($templateResult.Output -join "`n")"
        Assert-True (($templateResult.Output -join "`n") -notmatch 'test guard blocked') "The verifier attempted to read the tracked .env.example template."

        $trackedIndexPath = Join-Path $root 'issue17-tracked.index'
        $env:GIT_INDEX_FILE = $trackedIndexPath
        & $git -C $root read-tree --empty 2>&1 | Out-Null
        Assert-True ($LASTEXITCODE -eq 0) "Could not create the temporary Git index for the tracked .env fixture."
        & $git -C $root add --force -- .env 2>&1 | Out-Null
        Assert-True ($LASTEXITCODE -eq 0) "Could not force-add the synthetic .env file to the temporary Git index."
        $trackedResult = Invoke-ProviderVerificationForTest -Root $root -PreloadPath $readGuardPath
        $trackedOutput = $trackedResult.Output -join "`n"
        Assert-True ($trackedResult.ExitCode -ne 0) "A tracked synthetic .env file must fail provider verification."
        Assert-True ($trackedOutput -match 'tracked environment file is prohibited') "The tracked .env failure did not explain the policy. Output: $trackedOutput"
        Assert-True (-not $trackedOutput.Contains($syntheticMarker)) "Verifier output exposed the synthetic environment marker."
        Assert-True ($trackedOutput -notmatch 'test guard blocked') "The verifier attempted to read tracked environment contents instead of rejecting the tracked path."

        if ($hadPreviousIndexPath) {
            [Environment]::SetEnvironmentVariable('GIT_INDEX_FILE', $previousIndexPath, 'Process')
        }
        else {
            Remove-Item Env:GIT_INDEX_FILE -ErrorAction SilentlyContinue
        }
        $workspaceResult = Invoke-ProviderVerificationForTest -Root $HarnessRoot -PreloadPath $readGuardPath
        $workspaceOutput = $workspaceResult.Output -join "`n"
        Assert-True ($workspaceResult.ExitCode -eq 0) "The active checkout should verify while a read guard rejects all environment-file content access. Output: $workspaceOutput"
        Assert-True ($workspaceOutput -notmatch 'test guard blocked') "The verifier attempted to open a real environment-named file in the active checkout."
    }
    finally {
        if ($hadPreviousIndexPath) {
            [Environment]::SetEnvironmentVariable('GIT_INDEX_FILE', $previousIndexPath, 'Process')
        }
        else {
            Remove-Item Env:GIT_INDEX_FILE -ErrorAction SilentlyContinue
        }
        if (Test-Path -LiteralPath $fullRoot -PathType Container) {
            if (-not $fullRoot.StartsWith($tempPrefix, [System.StringComparison]::OrdinalIgnoreCase)) {
                throw 'Refusing to remove the provider-verification fixture outside the temporary directory.'
            }
            Remove-Item -LiteralPath $fullRoot -Recurse -Force -ErrorAction Stop
        }
    }
}

function Test-AiProviderPromptDisclosure {
    Write-Host "Acceptance: synthetic AI provider prompt disclosure"

    $root = New-TestRoot 'issue05-provider-disclosure'
    $originalTemp = $env:TEMP
    $repoRoot = Join-Path $root 'synthetic-repository'
    $binRoot = Join-Path $root 'bin'
    $tempRoot = Join-Path $root 'temp'
    New-Item -ItemType Directory -Path $repoRoot,$binRoot,$tempRoot -Force | Out-Null

    try {
        $utf8 = New-Object System.Text.UTF8Encoding($false)
        [System.IO.File]::WriteAllText((Join-Path $repoRoot 'program.md'), 'ISSUE05_ACCEPTANCE_PROGRAM', $utf8)
        [System.IO.File]::WriteAllText((Join-Path $repoRoot 'train.py'), "print('ISSUE05_ACCEPTANCE_TRAIN')", $utf8)
        $resultsText = 'commit' + [char]9 + 'val_bpb' + [char]9 + 'status' + [char]9 + 'description' + [char]10 +
            'ISSUE05_ACCEPTANCE_RESULT' + [char]9 + '0.123000' + [char]9 + 'keep' + [char]9 + 'synthetic acceptance run'
        [System.IO.File]::WriteAllText((Join-Path $repoRoot 'results.tsv'), $resultsText, $utf8)
        [System.IO.File]::WriteAllText((Join-Path $repoRoot '.env'), 'OPENAI_API_KEY=ISSUE05_ACCEPTANCE_SECRET_FILE', $utf8)
        [System.IO.File]::WriteAllText((Join-Path $repoRoot 'unrelated.md'), 'ISSUE05_ACCEPTANCE_UNRELATED_FILE', $utf8)

        $mockScriptPath = Join-Path $root 'fake-ai-powered.cjs'
        $mockScript = @'
const fs = require("fs");
let prompt = "";
process.stdin.setEncoding("utf8");
process.stdin.on("data", chunk => { prompt += chunk; });
process.stdin.on("end", () => {
  const capture = {
    prompt: prompt.trim(),
    openaiKeyPresent: Boolean(process.env.OPENAI_API_KEY),
    otherProviderKeysPresent: Boolean(process.env.ANTHROPIC_API_KEY || process.env.AZURE_OPENAI_API_KEY)
  };
  fs.writeFileSync(process.env.AUTORESEARCH_AI_EDIT_MOCK_CAPTURE, JSON.stringify(capture), "utf8");
  const fence = String.fromCharCode(96).repeat(3);
  process.stdout.write("DESCRIPTION: synthetic acceptance edit\n" + fence + "python\nprint('synthetic edit')\n" + fence + "\n");
});
'@
        [System.IO.File]::WriteAllText($mockScriptPath, $mockScript, $utf8)
        $shimPath = Join-Path $binRoot 'ai-powered.cmd'
        $nodeExecutable = (Get-Command node.exe -ErrorAction Stop).Source
        [System.IO.File]::WriteAllText(
            $shimPath,
            "@echo off`r`n`"$nodeExecutable`" `"%AUTORESEARCH_AI_EDIT_MOCK_SCRIPT%`" %*`r`n",
            [System.Text.Encoding]::ASCII
        )

        $capturePath = Join-Path $root 'mock-capture.json'
        $disclosurePath = Join-Path $root 'mock-disclosure.json'
        $childScriptPath = Join-Path $root 'run-provider-disclosure-fixture.ps1'
        $childScript = @'
param(
    [Parameter(Mandatory)][string]$RepoRoot,
    [Parameter(Mandatory)][string]$LaunchPath,
    [Parameter(Mandatory)][string]$DisclosurePath
)
$ErrorActionPreference = 'Stop'
$env:AUTORESEARCH_DOT_SOURCE_ONLY = '1'
$fixtureRepoRoot = $RepoRoot
$fixtureLaunchPath = $LaunchPath
. $fixtureLaunchPath
$script:AggregateLog = Join-Path ([System.IO.Path]::GetTempPath()) 'issue05-acceptance-noop.jsonl'
Set-Item Function:\Write-Json -Value { param($Level, $Message, $Extra) }
$script:Provider = 'openai'
$script:ProviderApiKeyForAi = 'ISSUE05_SYNTHETIC_API_KEY'
$script:ApiKey = $null
$cliCommand = Get-Command ai-powered -ErrorAction SilentlyContinue
$nodeCommand = Get-Command node.exe -ErrorAction SilentlyContinue
if ($null -eq $cliCommand) { throw 'The local fake ai-powered command was not found in the child PATH.' }
if ($null -eq $nodeCommand) { throw 'node.exe was not found in the child PATH.' }
$fixtureRepoPath = [System.IO.Path]::GetFullPath($fixtureRepoRoot)
if ([System.IO.Path]::GetFileName($fixtureRepoPath) -cne 'synthetic-repository' -or
    [System.IO.File]::ReadAllText((Join-Path $fixtureRepoPath 'program.md')) -cne 'ISSUE05_ACCEPTANCE_PROGRAM' -or
    [System.IO.File]::ReadAllText((Join-Path $fixtureRepoPath 'train.py')) -cne "print('ISSUE05_ACCEPTANCE_TRAIN')" -or
    -not [System.IO.File]::ReadAllText((Join-Path $fixtureRepoPath 'results.tsv')).Contains('ISSUE05_ACCEPTANCE_RESULT')) {
    throw 'The AI provider acceptance fixture is not the expected synthetic repository.'
}
Set-Item Function:\Show-AiPromptDisclosure -Value {
    param([Parameter(Mandatory)][psobject]$Disclosure)
    $safeDisclosure = [ordered]@{
        ProviderName = $Disclosure.ProviderName
        RequiresApproval = $Disclosure.RequiresApproval
        ScopeText = $Disclosure.ScopeText
        SourceFiles = @($Disclosure.SourceFiles)
        ResultsFile = $Disclosure.ResultsFile
        ResultsExcerpt = $Disclosure.ResultsExcerpt
    }
    [System.IO.File]::WriteAllText(
        $env:AUTORESEARCH_AI_DISCLOSURE_CAPTURE,
        (ConvertTo-Json -InputObject $safeDisclosure -Depth 6),
        (New-Object System.Text.UTF8Encoding($false))
    )
    return $true
}
$edit = Invoke-AiPoweredEdit -RepoRootPath $fixtureRepoRoot
if (-not (Test-Path -LiteralPath $env:AUTORESEARCH_AI_EDIT_MOCK_CAPTURE -PathType Leaf)) { throw 'The fake CLI did not capture its prompt.' }
if ($null -eq $edit -or $edit -isnot [System.Collections.IDictionary] -or
    -not $edit.Contains('NewContent') -or $edit['NewContent'] -cne "print('synthetic edit')") {
    throw 'The fake CLI did not return the expected synthetic edit.'
}
'@
        [System.IO.File]::WriteAllText($childScriptPath, $childScript, $utf8)

        $promptData = New-AiPoweredEditPromptData -RepoRootPath $repoRoot
        $shellPath = if ($PSVersionTable.PSEdition -eq 'Desktop') {
            Join-Path $PSHOME 'powershell.exe'
        } else {
            Join-Path $PSHOME 'pwsh.exe'
        }
        $startInfo = New-Object System.Diagnostics.ProcessStartInfo
        $startInfo.FileName = $shellPath
        $startInfo.Arguments = '-NoLogo -NoProfile -ExecutionPolicy Bypass -File "' + $childScriptPath + '"' +
            ' -RepoRoot "' + $repoRoot + '" -LaunchPath "' + $LaunchPath + '" -DisclosurePath "' + $disclosurePath + '"'
        $startInfo.WorkingDirectory = $root
        $startInfo.UseShellExecute = $false
        $startInfo.RedirectStandardOutput = $true
        $startInfo.RedirectStandardError = $true
        foreach ($name in @(
            'OPENAI_API_KEY', 'ANTHROPIC_API_KEY', 'AZURE_OPENAI_API_KEY', 'AUTORESEARCH_API_KEY_PIPE',
            'AZURE_OPENAI_ENDPOINT', 'AZURE_OPENAI_DEPLOYMENT', 'OLLAMA_HOST'
        )) {
            [void]$startInfo.EnvironmentVariables.Remove($name)
        }
        $startInfo.EnvironmentVariables['PATH'] = $binRoot + ';' + [Environment]::GetEnvironmentVariable('PATH', 'Process')
        $startInfo.EnvironmentVariables['TEMP'] = $tempRoot
        $startInfo.EnvironmentVariables['TMP'] = $tempRoot
        $startInfo.EnvironmentVariables['AI_PROVIDER'] = 'openai'
        $startInfo.EnvironmentVariables['AI_MODEL'] = 'issue05-synthetic-model'
        $startInfo.EnvironmentVariables['AI_POWERED_MODEL'] = 'issue05-synthetic-model'
        $startInfo.EnvironmentVariables['AUTORESEARCH_DOT_SOURCE_ONLY'] = '1'
        $startInfo.EnvironmentVariables['AUTORESEARCH_AI_EDIT_MOCK_SCRIPT'] = $mockScriptPath
        $startInfo.EnvironmentVariables['AUTORESEARCH_AI_EDIT_MOCK_CAPTURE'] = $capturePath
        $startInfo.EnvironmentVariables['AUTORESEARCH_AI_DISCLOSURE_CAPTURE'] = $disclosurePath

        $child = New-Object System.Diagnostics.Process
        $child.StartInfo = $startInfo
        [void]$child.Start()
        $childOutput = $child.StandardOutput.ReadToEnd()
        $childError = $child.StandardError.ReadToEnd()
        $child.WaitForExit()
        Assert-True ($child.ExitCode -eq 0) "The synthetic disclosure child failed with exit code $($child.ExitCode): $childOutput $childError"
        Assert-True (Test-Path -LiteralPath $capturePath -PathType Leaf) "The fake AI CLI did not capture a prompt."
        Assert-True (Test-Path -LiteralPath $disclosurePath -PathType Leaf) "The provider preview was not captured."
        $capture = [System.IO.File]::ReadAllText($capturePath, $utf8) | ConvertFrom-Json
        $disclosure = [System.IO.File]::ReadAllText($disclosurePath, $utf8) | ConvertFrom-Json
        Assert-True ($disclosure.ProviderName -eq 'OpenAI' -and $disclosure.RequiresApproval) "The cloud provider scope was not disclosed."
        Assert-True (($disclosure.SourceFiles -join ',') -eq 'program.md,train.py') "The preview listed unexpected source files."
        Assert-True ($disclosure.ResultsFile -eq 'results.tsv') "The preview omitted the results file name."
        Assert-True ([string]::Equals([string]$disclosure.ResultsExcerpt, [string]$promptData.ResultsExcerpt, [System.StringComparison]::Ordinal)) "The displayed results excerpt differs from the prompt builder output."
        Assert-True ($capture.prompt -eq $promptData.PromptText.Trim()) "The captured mock prompt differs from the exact prompt builder output."
        Assert-True ($capture.prompt.Contains($disclosure.ResultsExcerpt)) "The captured prompt does not contain the disclosed results excerpt."
        Assert-True ($capture.prompt.Contains('ISSUE05_ACCEPTANCE_PROGRAM')) "The prompt omitted the synthetic program marker."
        Assert-True ($capture.prompt.Contains('ISSUE05_ACCEPTANCE_TRAIN')) "The prompt omitted the synthetic train marker."
        Assert-True (-not $capture.prompt.Contains('ISSUE05_ACCEPTANCE_SECRET_FILE')) "The prompt included a synthetic .env secret."
        Assert-True (-not $capture.prompt.Contains('ISSUE05_ACCEPTANCE_UNRELATED_FILE')) "The prompt included an unrelated synthetic file."
        Assert-True ($capture.openaiKeyPresent -and -not $capture.otherProviderKeysPresent) "The fake CLI did not receive only the selected provider key."
        $displayed = @($disclosure.ScopeText,$disclosure.SourceFiles,$disclosure.ResultsFile,$disclosure.ResultsExcerpt) -join "`n"
        Assert-True (-not $displayed.Contains('ISSUE05_SYNTHETIC_API_KEY')) "The disclosure exposed the synthetic provider key."
        Assert-True (-not $displayed.Contains('ISSUE05_ACCEPTANCE_TRAIN')) "The disclosure displayed full source contents."
    }
    finally {
        if (Test-Path -LiteralPath $root -PathType Container) {
            $tempBase = [System.IO.Path]::GetFullPath([string]$originalTemp)
            $fullRoot = [System.IO.Path]::GetFullPath($root)
            $tempPrefix = $tempBase.TrimEnd([System.IO.Path]::DirectorySeparatorChar, [System.IO.Path]::AltDirectorySeparatorChar) +
                [System.IO.Path]::DirectorySeparatorChar
            if (-not $fullRoot.StartsWith($tempPrefix, [System.StringComparison]::OrdinalIgnoreCase)) {
                throw 'Refusing to remove the synthetic acceptance fixture outside the original temporary directory.'
            }
            Remove-Item -LiteralPath $fullRoot -Recurse -Force -ErrorAction SilentlyContinue
        }
    }
}

function Test-LaunchGuiPolicyLayout {
    Write-Host "Acceptance: launcher GUI policy layout"
    $guiTestPath = Join-Path $PSScriptRoot "test-launch-gui-layout.ps1"
    Assert-True (Test-Path -LiteralPath $guiTestPath) "GUI layout smoke test is missing."
    & $guiTestPath
}

function Test-LaunchPesterSuite {
    Write-Host "Acceptance: launch.ps1 Pester suite"
    $pesterRunnerPath = Join-Path $HarnessRoot "scripts\test-autoresearch-powershell.ps1"
    Assert-True (Test-Path -LiteralPath $pesterRunnerPath) "The PowerShell Pester runner is missing."

    $shell = if ($PSVersionTable.PSEdition -eq 'Core') { 'pwsh' } else { 'powershell' }
    Write-Host ('Acceptance Pester parent: {0} {1}; PID={2}; launching {3}' -f $PSVersionTable.PSVersion, $PSVersionTable.PSEdition, $PID, $shell)
    & $shell -NoProfile -ExecutionPolicy Bypass -File $pesterRunnerPath
    $pesterExitCode = $LASTEXITCODE
    Assert-True ($pesterExitCode -eq 0) "The Pester suite failed in isolated $shell session with exit code $pesterExitCode."
}

function Get-AcceptanceScenarioNames {
    return @(
        'Test-ProviderAndManifests'
        'Test-ProviderVerificationFixtures'
        'Test-ProviderTrackedEnvironmentPolicy'
        'Test-AiProviderPromptDisclosure'
        'Test-ImportOnlyBootstrapBoundary'
        'Test-DirtyCanonicalBootstrapRefusal'
        'Test-RevisionPinnedBootstrapRecovery'
        'Test-LaunchPesterSuite'
        'Test-LaunchGuiPolicyLayout'
    )
}

function Assert-AcceptanceScenarioCoverage {
    param([Parameter(Mandatory)][string[]]$ScenarioNames)

    $scriptPath = if ($PSCommandPath) { $PSCommandPath } else { $MyInvocation.MyCommand.Path }
    Assert-True (-not [string]::IsNullOrWhiteSpace($scriptPath)) "Unable to resolve the acceptance harness path."

    $tokens = $null
    $errors = $null
    $ast = [System.Management.Automation.Language.Parser]::ParseFile($scriptPath, [ref]$tokens, [ref]$errors)
    Assert-True ($errors.Count -eq 0) "Acceptance harness has parser errors."
    $scriptText = Get-Content -LiteralPath $scriptPath -Raw
    # Build the stale identity at runtime so this guard does not match itself.
    $staleRepoIdentity = @('autoresearch', 'karpathy') -join '-'
    Assert-True ($scriptText -notmatch [regex]::Escape($staleRepoIdentity)) "Acceptance harness still contains stale repo identity strings."

    $definedScenarios = @(
        $ast.FindAll({
            param($node)
            $node -is [System.Management.Automation.Language.FunctionDefinitionAst] -and $node.Name -like 'Test-*'
        }, $true) | ForEach-Object { $_.Name }
    )
    $missingFromRunner = @($definedScenarios | Where-Object { $_ -notin $ScenarioNames })
    $missingDefinitions = @($ScenarioNames | Where-Object { $_ -notin $definedScenarios })

    Assert-True ($missingFromRunner.Count -eq 0) "Acceptance harness defines scenario function(s) that are not reachable from the main entry point: $($missingFromRunner -join ', ')."
    Assert-True ($missingDefinitions.Count -eq 0) "Acceptance harness lists scenario function(s) that are not defined: $($missingDefinitions -join ', ')."
}

try {
    $scenarios = @(Get-AcceptanceScenarioNames)
    Assert-AcceptanceScenarioCoverage -ScenarioNames $scenarios
    foreach ($scenario in $scenarios) {
        & $scenario
    }
    Write-Host "Acceptance validation passed."
}
finally {
    $env:AUTORESEARCH_DOT_SOURCE_ONLY = $PreviousDotSourceOnly
}
