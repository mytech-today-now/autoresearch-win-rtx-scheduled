# Proposal

## Why

The launcher requests `StopOnIdleEnd` and performs bounded process-tree cleanup, but the repository explicitly leaves real Task Scheduler descendant behavior unverified. Mocked tests cannot establish whether Task Scheduler stops the supervisor before it can finish cleanup, so the documented disposable-VM matrix is needed before claiming the behavior is verified.

## What Changes

- Add focused Pester coverage for mocked cleanup on idle activity, timeout, and cleanup failure, including no-result and recovery-retention assertions for interrupted work.
- Run the `StopOnIdleEnd=true` procedure using only a disposable Windows VM snapshot and record the Windows version, task XML, Scheduler history, supervisor and worker PIDs, logs, timestamps, and fixture hashes.
- Change supervision only if the VM evidence demonstrates a contract failure. Keep cleanup bounded and fail closed, and retain the worktree/checkpoint recovery state if cleanup cannot be verified.
- Preserve `RunOnlyIfIdle`, the five-minute idle duration, the one-hour wait, the stop request, no scoring for interrupted iterations, and recovery retention.

## Capabilities

### New Capabilities

- `idle-policy-cleanup`: Bounded process-tree cleanup and recovery behavior when IdleOnly work is interrupted, with disposable-VM evidence for Task Scheduler descendant behavior.

### Modified Capabilities

None.

## Impact

The scope covers `scripts/launch.ps1` only if VM evidence proves the current supervision fails, focused tests in `tests/launch.Tests.ps1`, and the existing procedure in `docs/idle-policy-disposable-vm.md` if evidence changes its status. No dependency or live scheduled-task change is intended. This host currently has no accessible disposable-VM runner, so the system matrix remains pending unless such an environment becomes available.
