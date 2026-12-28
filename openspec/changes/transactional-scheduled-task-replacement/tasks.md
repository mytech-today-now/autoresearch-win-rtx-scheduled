# Tasks

## 1. Transactional replacement

- [x] 1.1 Add XML validation and a distinct rollback-failure exit-code mapping.
- [x] 1.2 Prepare and export definitions before mutation; update the configured task in place and restore the old XML on registration failure.
- [x] 1.3 Add mocked Pester coverage for XML generation/validation failure, export failure, replacement rollback success/failure, and successful target-only replacement.

## 2. Verification

- [x] 2.1 Run focused `Register-LauncherTask` Pester tests and the complete launcher Pester suite; record failures.
- [x] 2.2 Run `npm run test:acceptance` in an isolated disposable Windows checkout; record the result.
- [ ] 2.3 Record disposable VM Task Scheduler and ACL verification separately; do not register a live task in routine tests.

## Verification Record

- Focused Pester 5.0.0 registration and unregister tests: 12 passed, 0 failed.
- `npm run test:acceptance` ran in a disposable Windows checkout. Its launcher Pester suite completed with 134 passed and 21 failed. The failures were in existing process/worktree and PowerShell runtime fixtures; the scheduled-task focused tests passed separately.
- `openspec validate transactional-scheduled-task-replacement` passed.
- Disposable VM Task Scheduler/ACL verification was not run. No live task was registered.
