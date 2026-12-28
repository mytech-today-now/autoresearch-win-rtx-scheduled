# Design

## Context

`Register-LauncherTask` currently unregisters the existing task before generating its XML. `Get-TaskXml` builds the action, principal, trigger, and settings from the current launcher configuration. `Get-RegisteredLauncherTask` also searches by name outside the configured path as a legacy fallback.

## Goals

- Keep the existing task registered while the replacement is prepared.
- Restore the exported old definition if an in-place update reports failure.
- Keep the existing task name, configured path, scheduler policy, idle and multiple-instance settings, and secret-free action.
- Distinguish a rollback failure from an ordinary registration failure at the CLI boundary.
- Keep routine tests mocked and avoid live task mutation.

## Decisions

1. Generate replacement XML and parse it as XML with a `Task` root before calling a mutating scheduler command.
2. If an existing task is found, require it to match the configured task name and path. A same-named task in a different folder cannot be moved transactionally without either a duplicate interval or risking loss, so fail without mutation and give an actionable message.
3. Export the existing task XML before registration. Call `Register-ScheduledTask` with the configured name and path, the new XML, and `-Force`; this updates the same task rather than first deleting it.
4. If registration fails, call `Register-ScheduledTask` again with the exported XML and `-Force`. Report restoration success separately from restoration failure. Tag rollback failure in the exception data and map it to exit code 2; ordinary failures continue to return exit code 1.
5. Do not include task XML or raw scheduler exception details in logs. Report safe recovery guidance through the existing top-level error logger.

Microsoft documents `-Force` for the XML registration parameter set and `TASK_CREATE_OR_UPDATE` as an in-place task update. The task security descriptor is separate from exported task XML, so updating the same task avoids the explicit ACL reset inherent in deleting and recreating it. The exact DACL behavior of the ScheduledTasks cmdlet still needs disposable-VM verification. See [Register-ScheduledTask](https://learn.microsoft.com/powershell/module/scheduledtasks/register-scheduledtask) and [ITaskFolder::RegisterTaskDefinition](https://learn.microsoft.com/windows/win32/api/taskschd/nf-taskschd-itaskfolder-registertaskdefinition).

## Risks and Verification Limits

- Mocked tests establish command ordering and rollback behavior, but cannot prove Task Scheduler preserves a real task ACL or that Windows accepts all generated XML. Verify those details with an exported disposable task in a disposable Windows VM and restore the VM checkpoint. That VM verification is separate from routine tests.
- If rollback itself is rejected by Task Scheduler, the task may be in an uncertain state. Exit code 2 and the actionable error tell the caller to inspect and restore the scheduled task before relying on it.
- A legacy same-named task found outside the configured folder will now fail safely and require manual migration rather than risking duplicate scheduling.
