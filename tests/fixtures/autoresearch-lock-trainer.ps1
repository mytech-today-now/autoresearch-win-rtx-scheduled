#Requires -Version 5.1
[CmdletBinding()]
param(
    [Parameter(Mandatory)][string]$RunId,
    [Parameter(Mandatory)][string]$ResultsPath,
    [Parameter(Mandatory)][string]$ReadyPath,
    [Parameter(Mandatory)][string]$ReleasePath,
    [Parameter(Mandatory)][string]$WritesPath
)

$ErrorActionPreference = 'Stop'
Set-StrictMode -Version Latest
$utf8 = New-Object System.Text.UTF8Encoding($false)
[System.IO.File]::AppendAllText($WritesPath, "$RunId|$PID$([Environment]::NewLine)", $utf8)
[System.IO.File]::WriteAllText($ReadyPath, "$RunId|$PID", $utf8)

$deadline = [DateTime]::UtcNow.AddSeconds(30)
while (-not [System.IO.File]::Exists($ReleasePath)) {
    if ([DateTime]::UtcNow -ge $deadline) {
        throw "Fake trainer $RunId timed out at its release barrier."
    }
    Start-Sleep -Milliseconds 25
}

[System.IO.File]::AppendAllText(
    $ResultsPath,
    "$RunId`t0.100000`t1.0`tkeep`t$RunId$([Environment]::NewLine)",
    $utf8
)
[Console]::Out.WriteLine("FAKE_TRAINER_RESULT=0 RUN_ID=$RunId")
exit 0
