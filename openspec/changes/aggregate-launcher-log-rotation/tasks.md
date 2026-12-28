# Tasks

## 1. Aggregate Rotation

- [x] 1.1 Add per-path writer coordination, bounded aggregate append, atomic rotation, continuation and retention records; verify with temporary-directory tests for size boundaries, retained valid JSONL, newest records, concurrent writers, and injected handoff failure.
- [x] 1.2 Handle oversized records and pre-existing oversized aggregate files while preserving recent error context; verify each path stays within the test cap and the source remains recoverable when replacement fails.
- [x] 1.3 Keep per-run hybrid pruning unchanged; verify the existing latest-success/latest-failure and pre-delete-summary tests still pass.

## 2. Documentation

- [x] 2.1 Update launcher help and README logging guidance to describe the aggregate cap, archive retention, and continuation behavior; verify no stale claim says the aggregate log is never rotated.

## 3. Integration Verification

- [x] 3.1 Run focused logging tests and the requested acceptance checks with temporary log directories; record pass, fail, or unverified outcomes.
- [x] 3.2 Validate the change with `openspec validate aggregate-launcher-log-rotation --strict --no-interactive` and confirm the active change matches the implementation.

## Verification Notes

- Focused logging Pester tests: 11 passed, 0 failed.
- Acceptance harness: 187 passed, 2 failed, 2 skipped. The two failures are in the unrelated PowerShell executable fallback tests (`Get-PwshExePath` expects a `Source` property missing from the mock results).
- GUI layout/accessibility smoke: not passed; `CbHost` did not expose the help text expected by the existing check.
- OpenSpec strict validation: passed.
