# Spec Delta

## Purpose

Defines how IdleOnly interruptions verify process-tree cleanup, avoid scoring interrupted work, preserve recovery artifacts, and record evidence for Task Scheduler descendant behavior.

## ADDED Requirements

### Requirement: IdleOnly cleanup completion is verified and bounded

When idle activity interrupts training, the system SHALL report cleanup complete only after all observed training processes and descendants have exited within 15 seconds. If cleanup cannot be verified within that bound, the system SHALL return an explicit nonzero cleanup result, start no next iteration, and retain recovery state.

#### Scenario: Idle activity stops the process tree
- **WHEN** idle activity interrupts an iteration and the training process tree exits within 15 seconds
- **THEN** cleanup is reported complete only after the process tree is gone

#### Scenario: Cleanup cannot be verified
- **WHEN** the process tree remains or its exit cannot be verified within 15 seconds
- **THEN** the loop returns cleanup failure, does not start another iteration, and retains the candidate worktree and checkpoint recovery data

### Requirement: Interrupted IdleOnly iterations are not scored and retain recovery artifacts

An iteration interrupted by activity or unavailable idle state SHALL not append a result row, and its recoverable checkpoint artifacts SHALL remain available.

#### Scenario: Activity interrupts an iteration with staged checkpoints
- **WHEN** an IdleOnly iteration is interrupted after writing checkpoint artifacts
- **THEN** no result row is added and the checkpoint artifacts remain available for recovery

### Requirement: Scheduler descendant claims require disposable-VM evidence

Documentation SHALL keep Task Scheduler descendant cleanup marked unverified until the disposable-VM procedure passes and records the Windows version and observed behavior.

#### Scenario: Disposable-VM verification is recorded
- **WHEN** the documented temporary-task matrix is run in a disposable Windows VM
- **THEN** the evidence records the Windows version, task XML, Scheduler history, supervisor and worker process IDs, logs, timestamps, and fixture hashes before changing the verification status
