[CmdletBinding()]
param(
    [Parameter(Mandatory)]
    [ValidateNotNullOrEmpty()]
    [string]$MarkerPath
)

try {
    $entry = [ordered]@{
        timestampUtc = [DateTime]::UtcNow.ToString('o')
        processId = $PID
        exitCode = 23
    }
    $line = (ConvertTo-Json -InputObject $entry -Compress) + [Environment]::NewLine
    [System.IO.File]::AppendAllText(
        $MarkerPath,
        $line,
        [System.Text.UTF8Encoding]::new($false)
    )
} catch {
    Write-Error 'The synthetic Task Scheduler probe could not write its marker.'
    exit 24
}

exit 23
