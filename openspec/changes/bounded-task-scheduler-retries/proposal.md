# Proposal

## Why

The scheduled task currently asks Task Scheduler to restart the supervisor up to three times after five minutes while the supervisor passes through the loop's exit code. Task Scheduler's restart setting applies to task failure generally, so an already bounded loop failure or a stop caused by idle policy or cancellation can relaunch the full GPU workload and consume resources again.

## What Changes

- Keep transient training iteration retries inside the loop, bounded by the existing consecutive-failure limit and backoff.
- Disable Task Scheduler automatic restarts so success, idle-policy stops, cancellation, terminal loop failures, and unexpected child failures do not relaunch the workload.
- Record the supervisor attempt count and terminal exit class/reason using non-secret metadata, while preserving child exit codes.
- Document the retry policy and add mocked scheduler and outcome regression coverage, plus a disposable-VM procedure for the real scheduler behavior.

## Capabilities

### New Capabilities

- `scheduled-task-retry-policy`: bounded in-loop retries and terminal Task Scheduler outcomes for scheduled training runs.

### Modified Capabilities

None. No main OpenSpec specs exist yet; this change introduces the capability contract.

## Impact

The change affects `scripts/launch.ps1` task settings and launch-state logging, `tests/launch.Tests.ps1`, and the scheduler behavior documentation. It adds no dependencies, changes no provider behavior, and does not alter the loop failure limit, idle policy, or nonzero failure signaling.
