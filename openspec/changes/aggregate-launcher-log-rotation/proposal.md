# Proposal

## Why

The launcher appends operational events to `autoresearch.jsonl` without a size limit, while per-run logs already have hybrid retention. Repeated scheduled runs can grow the aggregate file indefinitely; disk exhaustion has not been observed and remains a testable assumption.

## What Changes

- Bound aggregate storage with a 10 MiB active JSONL file and at most three retained rotated segments.
- Coordinate writers and use same-directory atomic handoff, a continuation marker, and a retention outcome record.
- Report rotation failures while preserving the prior diagnostic copy; leave per-run log content and hybrid pruning behavior unchanged.
- Document and test aggregate rotation using temporary log directories.

## Capabilities

### New Capabilities
- `launcher-logging`: Bounded aggregate launcher diagnostics with recoverable rotation and retained recent records.

### Modified Capabilities
- None.

## Impact

The change affects `scripts/launch.ps1`, its Pester coverage in `tests/launch.Tests.ps1`, and the logging description in `README.md`. It adds no dependency and does not change launcher parameters or per-run pruning.
