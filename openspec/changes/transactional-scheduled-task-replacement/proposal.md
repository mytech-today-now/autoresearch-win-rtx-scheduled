# Proposal

## Why

Registering a replacement scheduled task currently removes the working task before the new definition is ready. A serialization or scheduler error can therefore turn a failed update into a scheduling outage. Replacement should preserve the prior task through preparation and provide an explicit rollback result if recovery also fails.

## What Changes

- Generate and validate replacement task XML before changing Task Scheduler state.
- Update the existing task at its configured name and path without unregistering it first.
- Export and restore the previous task definition if replacement registration fails.
- Return a distinct nonzero result when restoration also fails.
- Add mocked Pester coverage for preparation failure, replacement failure, rollback failure, and successful replacement.

## Capabilities

### New Capabilities

- `scheduled-task-lifecycle`: Safe creation and transactional replacement of the launcher's scheduled task.

### Modified Capabilities

None.

## Impact

The change affects `scripts/launch.ps1`, `tests/launch.Tests.ps1`, and a new OpenSpec capability. It uses the existing ScheduledTasks module and adds no dependencies or task configuration fields.
