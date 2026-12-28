# Task Scheduler retry policy disposable-VM check

Status: **NOT RUN**. No task was registered or changed for this check. Run it only in a disposable Windows 10/11 VM with a restorable snapshot. The probe uses one local script that writes a synthetic marker and returns exit code 23; it does not train, access a provider, or use credentials.

## Purpose

Confirm that the generated production task XML omits `RestartOnFailure`, then verify that Task Scheduler runs a controlled failing action once, records the nonzero result in task history, and does not restart it. The check also exports and removes only the unique probe task.

## Procedure

1. Create an isolated disposable VM snapshot and copy the repository into a scratch checkout. Use an interactive test account. Do not use the production task name `Autoresearch-Train`, production data, or provider credentials.
2. In an elevated PowerShell session inside the VM, enable the Task Scheduler Operational history channel and prepare a scratch directory:

   ```powershell
   wevtutil sl Microsoft-Windows-TaskScheduler/Operational /e:true
   $probeName = 'Autoresearch-RetryProbe-' + [guid]::NewGuid().ToString('N')
   $probePath = '\'
   $probeRoot = Join-Path $env:TEMP $probeName
   New-Item -ItemType Directory -Path $probeRoot -Force | Out-Null
   $markerPath = Join-Path $probeRoot 'attempts.jsonl'
   $exportPath = Join-Path $probeRoot 'probe-task.xml'
   $fixturePath = Join-Path (Get-Location) 'tests\fixtures\task-retry-probe.ps1'
   $launchPath = Join-Path (Get-Location) 'scripts\launch.ps1'
   ```

3. Generate task XML in memory through the production function. Import-only mode skips bootstrap, registration, task changes, training, and provider calls:

   ```powershell
   $previousDotSourceOnly = [Environment]::GetEnvironmentVariable('AUTORESEARCH_DOT_SOURCE_ONLY', 'Process')
   try {
       [Environment]::SetEnvironmentVariable('AUTORESEARCH_DOT_SOURCE_ONLY', '1', 'Process')
       . $launchPath -NoBootstrap -NoGui -Provider ollama `
           -SchedulerPolicy Interactive -ScheduleFrequency Daily `
           -ScheduleTime '18:00' -LogDir (Join-Path $probeRoot 'logs')
       [xml]$productionXml = Get-TaskXml
   } finally {
       [Environment]::SetEnvironmentVariable('AUTORESEARCH_DOT_SOURCE_ONLY', $previousDotSourceOnly, 'Process')
   }

   $ns = New-Object System.Xml.XmlNamespaceManager($productionXml.NameTable)
   $ns.AddNamespace('t', 'http://schemas.microsoft.com/windows/2004/02/mit/task')
   $restartNode = $productionXml.SelectSingleNode('/t:Task/t:Settings/t:RestartOnFailure', $ns)
   if ($null -ne $restartNode) { throw "Unexpected RestartOnFailure: $($restartNode.OuterXml)" }
   ```

   The expected count is zero and the interval is absent: there must be no `RestartOnFailure`, `Count`, or `Interval` element in the exported task settings.

4. Clone that in-memory XML for the disposable task. Remove its scheduled trigger, change only its action to the synthetic fixture, and use the scratch directory for its working directory:

   ```powershell
   $probeXml = [xml]$productionXml.OuterXml
   $probeNs = New-Object System.Xml.XmlNamespaceManager($probeXml.NameTable)
   $probeNs.AddNamespace('t', 'http://schemas.microsoft.com/windows/2004/02/mit/task')
   $probeXml.SelectSingleNode('/t:Task/t:Triggers', $probeNs).RemoveAll()
   $probePowerShell = if (Test-Path -LiteralPath (Join-Path $PSHOME 'pwsh.exe')) {
       Join-Path $PSHOME 'pwsh.exe'
   } else {
       Join-Path $PSHOME 'powershell.exe'
   }
   $probeXml.SelectSingleNode('/t:Task/t:Actions/t:Exec/t:Command', $probeNs).InnerText = $probePowerShell
   $probeXml.SelectSingleNode('/t:Task/t:Actions/t:Exec/t:Arguments', $probeNs).InnerText = `
       '-NoProfile -ExecutionPolicy Bypass -File "{0}" -MarkerPath "{1}"' -f $fixturePath, $markerPath
   $probeXml.SelectSingleNode('/t:Task/t:Actions/t:Exec/t:WorkingDirectory', $probeNs).InnerText = $probeRoot
   $probeXml.SelectSingleNode('/t:Task/t:RegistrationInfo/t:Description', $probeNs).InnerText = `
       'Disposable synthetic failure probe; no provider access.'
   ```

5. Register and start only the unique probe task. Record the start time and let the controlled action finish:

   ```powershell
   $runStartedUtc = [DateTime]::UtcNow
   try {
       Register-ScheduledTask -TaskName $probeName -TaskPath $probePath `
           -Xml $probeXml.OuterXml -ErrorAction Stop | Out-Null
       Start-ScheduledTask -TaskName $probeName -TaskPath $probePath -ErrorAction Stop

       $deadline = [DateTime]::UtcNow.AddMinutes(2)
       do {
           Start-Sleep -Seconds 1
           $currentTask = Get-ScheduledTask -TaskName $probeName -TaskPath $probePath -ErrorAction Stop
           $markerExists = Test-Path -LiteralPath $markerPath -PathType Leaf
       } while ((-not $markerExists -or $currentTask.State -ne 'Ready') -and [DateTime]::UtcNow -lt $deadline)
       if (-not $markerExists -or $currentTask.State -ne 'Ready') {
           throw 'The synthetic probe task did not finish within two minutes.'
       }

       $attempts = @(Get-Content -LiteralPath $markerPath | ForEach-Object { $_ | ConvertFrom-Json })
       $taskInfo = Get-ScheduledTaskInfo -TaskName $probeName -TaskPath $probePath -ErrorAction Stop
       if ($taskInfo.LastTaskResult -ne 23) { throw "Expected exit code 23, received $($taskInfo.LastTaskResult)." }
       if ($attempts.Count -ne 1) { throw "Expected one launch marker, received $($attempts.Count)." }

       # Wait longer than the former PT5M interval to catch a delayed restart.
       Start-Sleep -Seconds 360
       $attempts = @(Get-Content -LiteralPath $markerPath | ForEach-Object { $_ | ConvertFrom-Json })
       if ($attempts.Count -ne 1) { throw "Task Scheduler relaunched the probe; observed $($attempts.Count) launches." }
       foreach ($attempt in $attempts) {
           if (Get-Process -Id ([int]$attempt.processId) -ErrorAction SilentlyContinue) {
               throw "Probe process $($attempt.processId) remains after task completion."
           }
       }

       $history = @(Get-WinEvent -FilterHashtable @{
           LogName = 'Microsoft-Windows-TaskScheduler/Operational'
           StartTime = $runStartedUtc.ToLocalTime()
       } -ErrorAction Stop | Where-Object { $_.Message -like "*$probeName*" })
       if ($history.Count -eq 0) { throw 'Task Scheduler history contains no events for the probe task.' }
       $history | Sort-Object TimeCreated | Select-Object TimeCreated, Id, Message | Format-Table -Wrap

       $exportedXml = Export-ScheduledTask -TaskName $probeName -TaskPath $probePath -ErrorAction Stop
       [System.IO.File]::WriteAllText($exportPath, $exportedXml, [System.Text.UTF8Encoding]::new($false))
       [xml]$exportedTask = $exportedXml
       $exportedNs = New-Object System.Xml.XmlNamespaceManager($exportedTask.NameTable)
       $exportedNs.AddNamespace('t', 'http://schemas.microsoft.com/windows/2004/02/mit/task')
       if ($null -ne $exportedTask.SelectSingleNode('/t:Task/t:Settings/t:RestartOnFailure', $exportedNs)) {
           throw 'Exported probe XML contains an unexpected restart policy.'
       }
   } finally {
       $registeredTaskObject = Get-ScheduledTask -TaskName $probeName -TaskPath $probePath -ErrorAction SilentlyContinue
       if ($null -ne $registeredTaskObject) {
           $cleanupExport = Export-ScheduledTask -TaskName $probeName -TaskPath $probePath -ErrorAction Stop
           [System.IO.File]::WriteAllText($exportPath, $cleanupExport, [System.Text.UTF8Encoding]::new($false))
           Unregister-ScheduledTask -TaskName $probeName -TaskPath $probePath -Confirm:$false -ErrorAction Stop
       }
       if (Get-ScheduledTask -TaskName $probeName -TaskPath $probePath -ErrorAction SilentlyContinue) {
           throw 'The unique probe task still exists after cleanup.'
       }
   }
   ```

   Keep the XML and history evidence inside the disposable VM, then revert its snapshot after inspection. Do not remove or edit any other task.

## Pass criteria

- Production-generated and exported probe XML contain no `RestartOnFailure`, `Count`, or `Interval` elements.
- Task Scheduler history records one completed run with the controlled nonzero result.
- The fixture marker contains exactly one launch after the former five-minute retry interval has elapsed.
- The exported probe task is removed, no probe process remains, and no other task was changed.

If a disposable VM is unavailable, leave this check **NOT RUN**. Mocked Pester coverage and in-memory XML generation do not prove registered-task history or Windows restart behavior.
