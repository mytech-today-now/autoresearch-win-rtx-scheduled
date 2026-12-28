# Proposal

## Why

`RunLoop` already holds a repository-scoped mutex, but `RunNow` starts the trainer without it. Two launchers can therefore train against the same checkout and compete for its GPU, logs, and results. Share the existing coordination policy so one invocation receives a clear busy result before it starts work.

## What Changes

- Acquire the existing repository lock for both `RunNow` and `RunLoop`.
- Record the owner process identity and workload in the lock metadata, and report the active owner when a request is busy.
- Preserve kernel-mutex stale-owner recovery, current-process-only release, loop checkpoints, worktree isolation, and result-file protections.
- Add process integration coverage for both contention orders, stale ownership, and independent repositories using fake training children.
- Update launcher documentation to describe the shared policy.

## Capabilities

### New Capabilities

- `training-workload-coordination`: Coordinates repository-local training workloads and defines busy, owner identity, and stale-lock behavior.

### Modified Capabilities

None. The configured OpenSpec project currently has no canonical capabilities under `openspec/specs/`.

## Impact

Affected code and tests: `scripts/launch.ps1`, `tests/launch.Tests.ps1`, `tests/fixtures/autoresearch-loop-worker.ps1`, and a fake trainer fixture. Update the `RunLoop` locking description in `README.md`. No dependencies or GPU access are required.
