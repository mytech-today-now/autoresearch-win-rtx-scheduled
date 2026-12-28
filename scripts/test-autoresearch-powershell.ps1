#Requires -Version 5.1

[CmdletBinding()]
param()

$ErrorActionPreference = 'Stop'

# Keep module auto-loading and child processes aligned with the active shell.
# Windows PowerShell can inherit PowerShell 7's versioned module root through
# cmd.exe/npm, which makes its default Security module selection ambiguous.
$activeModuleRoot = [System.IO.Path]::GetFullPath((Join-Path $PSHOME 'Modules')).TrimEnd([char[]]@('\', '/'))
$modulePathEntries = [System.Collections.Generic.List[string]]::new()
foreach ($entry in @($env:PSModulePath -split [System.IO.Path]::PathSeparator | Where-Object { -not [string]::IsNullOrWhiteSpace($_) })) {
    try {
        $normalizedEntry = [System.IO.Path]::GetFullPath($entry).TrimEnd([char[]]@('\', '/'))
    } catch {
        $normalizedEntry = $entry.TrimEnd([char[]]@('\', '/'))
    }

    $isForeignCoreRoot = $PSVersionTable.PSEdition -eq 'Desktop' -and $normalizedEntry -match '[\\/]PowerShell[\\/][^\\/]+[\\/]Modules$'
    if ($isForeignCoreRoot -and -not [string]::Equals($normalizedEntry, $activeModuleRoot, [System.StringComparison]::OrdinalIgnoreCase)) {
        continue
    }

    $alreadyIncluded = $false
    foreach ($includedEntry in $modulePathEntries) {
        if ([string]::Equals($includedEntry, $entry, [System.StringComparison]::OrdinalIgnoreCase)) {
            $alreadyIncluded = $true
            break
        }
    }
    if (-not $alreadyIncluded) {
        $modulePathEntries.Add($entry)
    }
}

$activeRootIncluded = $false
foreach ($entry in $modulePathEntries) {
    try { $normalizedEntry = [System.IO.Path]::GetFullPath($entry).TrimEnd([char[]]@('\', '/')) } catch { $normalizedEntry = $entry.TrimEnd([char[]]@('\', '/')) }
    if ([string]::Equals($normalizedEntry, $activeModuleRoot, [System.StringComparison]::OrdinalIgnoreCase)) {
        $activeRootIncluded = $true
        break
    }
}
if (-not $activeRootIncluded) {
    $modulePathEntries.Insert(0, $activeModuleRoot)
}

if ($PSVersionTable.PSEdition -eq 'Desktop') {
    $myDocumentsRoot = [System.Environment]::GetFolderPath([System.Environment+SpecialFolder]::MyDocuments)
    if (-not [string]::IsNullOrWhiteSpace($myDocumentsRoot)) {
        $desktopUserModuleRoot = Join-Path $myDocumentsRoot 'WindowsPowerShell\Modules'
        $desktopUserModuleRootNormalized = [System.IO.Path]::GetFullPath($desktopUserModuleRoot).TrimEnd([char[]]@('\', '/'))
        $desktopUserRootIncluded = $false
        foreach ($entry in $modulePathEntries) {
            try { $normalizedEntry = [System.IO.Path]::GetFullPath($entry).TrimEnd([char[]]@('\', '/')) } catch { $normalizedEntry = $entry.TrimEnd([char[]]@('\', '/')) }
            if ([string]::Equals($normalizedEntry, $desktopUserModuleRootNormalized, [System.StringComparison]::OrdinalIgnoreCase)) {
                $desktopUserRootIncluded = $true
                break
            }
        }
        if (-not $desktopUserRootIncluded) {
            $modulePathEntries.Insert(0, $desktopUserModuleRoot)
        }
    }
}

$env:PSModulePath = $modulePathEntries -join [System.IO.Path]::PathSeparator

$requiredPesterVersion = [version]'5.0.0'
$bootstrapPath = Join-Path $PSScriptRoot 'install-pester.ps1'
$testPath = Join-Path $PSScriptRoot '..\tests\launch.Tests.ps1'
$stage = 'Pester bootstrap'

if (-not (Test-Path -LiteralPath $bootstrapPath -PathType Leaf)) {
    Write-Output "Pester runner cannot find its bootstrap script: $bootstrapPath"
    exit 1
}
if (-not (Test-Path -LiteralPath $testPath -PathType Leaf)) {
    Write-Output "Pester runner cannot find its test file: $testPath"
    exit 1
}

try {
    & $bootstrapPath -RequiredVersion $requiredPesterVersion

    $stage = 'Pester module import'
    Import-Module Pester -RequiredVersion $requiredPesterVersion -Force -ErrorAction Stop

    $moduleRoot = Join-Path $PSHOME 'Modules'
    $utilityManifest = Join-Path $moduleRoot 'Microsoft.PowerShell.Utility\Microsoft.PowerShell.Utility.psd1'
    $securityManifest = Join-Path $moduleRoot 'Microsoft.PowerShell.Security\Microsoft.PowerShell.Security.psd1'
    foreach ($manifest in @($utilityManifest, $securityManifest)) {
        if (-not (Test-Path -LiteralPath $manifest -PathType Leaf)) {
            throw "The active PowerShell installation is missing a required inbox module manifest: $manifest"
        }
    }

    $stage = 'Utility module import'
    Import-Module $utilityManifest -Global -ErrorAction Stop
    $stage = 'Security module import'
    Import-Module $securityManifest -Global -ErrorAction Stop
    Write-Output ('Pester engine: {0} {1}; Pester {2}; PID={3}; Security preloaded={4}' -f $PSVersionTable.PSVersion, $PSVersionTable.PSEdition, (Get-Module Pester).Version, $PID, [bool](Get-Module Microsoft.PowerShell.Security))

    $stage = 'Pester execution'
    $result = Invoke-Pester -Path $testPath -PassThru -Output None
    if ($null -eq $result -or $null -eq $result.PSObject.Properties['TotalCount'] -or [int]$result.TotalCount -lt 1) {
        throw 'Pester returned no test summary.'
    }

    Write-Output ('Pester summary: total={0} passed={1} failed={2} skipped={3} not-run={4}' -f $result.TotalCount, $result.PassedCount, $result.FailedCount, $result.SkippedCount, $result.NotRunCount)
    foreach ($failed in $result.Failed) {
        Write-Output ('Failed test: ' + $failed.ExpandedName)
        $errorRecordProperty = $failed.PSObject.Properties['ErrorRecord']
        if ($null -eq $errorRecordProperty -or $null -eq $errorRecordProperty.Value) {
            continue
        }

        $failureRecord = $errorRecordProperty.Value
        $failureException = $failureRecord.Exception
        $failureMessage = if ($null -ne $failureException) { [string]$failureException.Message } else { [string]$failureRecord }
        $failureMessage = ($failureMessage -split "`r?`n", 2)[0]
        $failureMessage = $failureMessage -replace '(?i)(api[_-]?key|token|secret|password)\s*[:=]\s*\S+', '$1=<redacted>'
        $failurePath = [string]$failureRecord.InvocationInfo.ScriptName
        $failureFile = if ([string]::IsNullOrWhiteSpace($failurePath)) { '<unknown>' } else { [System.IO.Path]::GetFileName($failurePath) }
        $failureLine = [int]$failureRecord.InvocationInfo.ScriptLineNumber
        $failureType = if ($null -ne $failureException) { $failureException.GetType().FullName } else { '<unknown>' }
        Write-Output ('Failure detail: {0}:{1} {2}: {3}' -f $failureFile, $failureLine, $failureType, $failureMessage)
    }

    if ($result.FailedCount -gt 0) {
        exit 1
    }
    exit 0
} catch {
    $detail = ([string]$_.Exception.Message -split "`r?`n", 2)[0]
    $detail = $detail -replace '(?i)(api[_-]?key|token|secret|password)\s*[:=]\s*\S+', '$1=<redacted>'
    Write-Output ('Pester runner failed during {0}: {1}: {2}' -f $stage, $_.Exception.GetType().FullName, $detail)
    exit 1
}
