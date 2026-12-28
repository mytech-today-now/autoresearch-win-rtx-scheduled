# Tasks

## 1. Test Scope Regression

- [x] 1.1 Import Utility and Security from the active shell's `$PSHOME` through the dedicated runner and add a command-resolution/hash-helper regression; the regression passed in focused Windows PowerShell 5.1 and PowerShell 7 probes.
- [x] 1.2 Add the dedicated Pester runner, route npm and acceptance through it, and keep the bootstrap in the runner process before tests load; verify it reports engine, summary, and failed names and returns nonzero on failure. `npm run test:powershell` returned a complete summary and nonzero status when the suite had failures.

## 2. Suite and Baseline Verification

- [x] 2.1 Run the launch Pester suite independently under Windows PowerShell 5.1 and PowerShell 7, then run acceptance through its npm entry point; capture each full summary and exit code. Windows PowerShell 5.1: 193 total, 175 passed, 16 failed, 2 skipped, exit 1. PowerShell 7: 193 total, 191 passed, 0 failed, 2 skipped, exit 0. Both skips are the TTY-only CLI confirmation case and the opt-in disposable AppContainer probe. Acceptance reached the isolated Pester runner and returned 1 because the Windows PowerShell suite reported the same 16 failures; the duplicate type-data failure was resolved.
- [x] 2.2 Run `verify:clean-archive`, `verify:ai-provider`, and `test:wrapper` independently; record each exit code.
- [x] 2.3 Compare local results with the Windows CI workflow and the latest accessible run; state what the remote result does and does not establish. Latest accessible run #11 targets commit `4be652b`, failed with a displayed duration of 0 seconds, and exposes no test log or artifact, so it does not establish a Pester outcome.
