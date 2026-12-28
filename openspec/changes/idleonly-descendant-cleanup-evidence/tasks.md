# Tasks

## 1. Mocked regression coverage

- [x] 1.1 Add mocked process-tree cleanup coverage for training timeout and retain the iteration-level IdleOnly regression proving interruption adds no result row and preserves its checkpoint; both focused Issue10 tests pass under Windows PowerShell 5.1 and PowerShell 7+.
- [x] 1.2 Run the full suite with Pester 5 under both supported hosts. Before the latest focused regressions, PowerShell 7 reported 180 passed, 1 failed (`-NoBootstrap`), 2 skipped; Windows PowerShell 5.1 reported 163 passed, 18 failed, 2 skipped before the test-specific native-stderr guard. The latest focused Issue10 run passed 2 tests under each host. Full-suite failures included worktree Git stderr handling, cleanup exit mismatch, JSON assertion differences, and `-NoBootstrap`; the full suite was not rerun after the latest focused regressions.

## 2. Disposable-VM system evidence

- [ ] 2.1 Run `docs/idle-policy-disposable-vm.md` in a disposable Windows VM snapshot using only unique temporary task names and harmless worker processes; record the Windows version, task XML/history, process IDs, logs, timestamps, and fixture hashes.
- [ ] 2.2 If the VM matrix demonstrates a contract failure, make the smallest launcher supervision change and rerun Pester plus the VM matrix; verify cleanup is bounded and explicit, interrupted iterations are unscored, and recovery data remains.
- [ ] 2.3 Update the procedure with observed evidence and verification status, and confirm it remains NOT VERIFIED unless the pass criteria are met.
