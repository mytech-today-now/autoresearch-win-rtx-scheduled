#Requires -Version 5.1
[CmdletBinding()]
param(
    [string]$RepositoryRoot
)

$ErrorActionPreference = 'Stop'
Set-StrictMode -Version Latest

if ([string]::IsNullOrWhiteSpace($RepositoryRoot)) {
    $RepositoryRoot = Split-Path -Parent $PSScriptRoot
}

$repositoryRoot = [System.IO.Path]::GetFullPath($RepositoryRoot)
$guidancePath = Join-Path $repositoryRoot 'openspec/config.yaml'
$proposalPath = Join-Path $repositoryRoot 'openspec/changes/issue-20-openspec-status-and-source-review/proposal.md'
$designPath = Join-Path $repositoryRoot 'openspec/changes/issue-20-openspec-status-and-source-review/design.md'
$tasksPath = Join-Path $repositoryRoot 'openspec/changes/issue-20-openspec-status-and-source-review/tasks.md'
$legacyChangePath = Join-Path $repositoryRoot 'openspec/changes/autoresearch'

function Assert-ContainsText {
    param(
        [Parameter(Mandatory)][string]$Content,
        [Parameter(Mandatory)][string]$Text,
        [Parameter(Mandatory)][string]$Check
    )

    if (-not $Content.Contains($Text)) {
        throw "FAIL: $Check (missing text: $Text)"
    }

    Write-Output "PASS: $Check"
}

foreach ($path in @($guidancePath, $proposalPath, $designPath, $tasksPath)) {
    if (-not (Test-Path -LiteralPath $path -PathType Leaf)) {
        throw "Required Issue 20 workflow file is missing: $path"
    }
}

foreach ($path in @('proposal.md', 'design.md', 'tasks.md')) {
    if (-not (Test-Path -LiteralPath (Join-Path $legacyChangePath $path) -PathType Leaf)) {
        throw "Legacy OpenSpec planning history is missing: $path"
    }
}

$guidance = Get-Content -LiteralPath $guidancePath -Raw
$proposal = Get-Content -LiteralPath $proposalPath -Raw
$design = Get-Content -LiteralPath $designPath -Raw
$tasks = Get-Content -LiteralPath $tasksPath -Raw

Assert-ContainsText $guidance 'For any issue derived from a report, inspect this configuration' 'OpenSpec context requires checking configuration and current sources'
Assert-ContainsText $guidance 'openspec status --change <change-id>' 'guidance requires recording read-only status after owner confirmation'
Assert-ContainsText $guidance 'openspec list' 'guidance requires recording the read-only active change list'
Assert-ContainsText $guidance 'current source paths and observable acceptance criteria' 'guidance requires source evidence and acceptance criteria'
Assert-ContainsText $guidance 'Reuse an existing change only when its scope and acceptance criteria match' 'guidance forbids reusing a mismatched change'
Assert-ContainsText $guidance 'Ask the change owner before recording a change as current or historical' 'guidance gates lifecycle changes on owner confirmation'
Assert-ContainsText $guidance 'Report generation and report review never create, update, close, or archive' 'report workflows cannot mutate work-item lifecycle state'
Assert-ContainsText $guidance 'Never initialize an unconfigured tracker' 'guidance preserves the no-initialization boundary'

foreach ($sourcePath in @('README.md', 'scripts/launch.ps1')) {
    Assert-ContainsText $proposal $sourcePath "Issue 20 proposal cites current or historical source path $sourcePath"
}
Assert-ContainsText $design 'refactor-autoresearch.md' 'Issue 20 design records the historical source document it reconciled'
Assert-ContainsText $proposal '### Acceptance Criteria' 'Issue 20 proposal defines observable acceptance criteria'
Assert-ContainsText $tasks 'After confirmation, record only the confirmed decision' 'owner-decision follow-up preserves the status gate'
Assert-ContainsText $tasks 'read-only `openspec status --change autoresearch` and `openspec list`' 'owner-decision follow-up requires read-only OpenSpec verification'
Assert-ContainsText $tasks 'Do not archive the change or alter its task history without separate authorization' 'owner-decision follow-up preserves the no-archive boundary'

Write-Output 'Issue 20 OpenSpec workflow regression checks passed.'
