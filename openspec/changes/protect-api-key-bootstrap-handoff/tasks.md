# Tasks

## 1. Protected handoff

- [x] 1.1 Add current-user-scoped named-pipe creation and bounded credential send/receive helpers; verify ACLs, payload limits, and disposal with focused Pester tests using synthetic values.
- [x] 1.2 Add fail-closed timeout and transport errors with safe actionable messages; verify unavailable storage starts no child/provider and returns nonzero without exposing the synthetic value.

## 2. Bootstrap and provider integration

- [x] 2.1 Exclude `ApiKey` from `ConvertTo-ForwardArgs` and connect the one-use handoff to canonical relaunch; verify non-secret argument order and a disposable child's command line, task XML, and logs omit the synthetic value.
- [x] 2.2 Consume and clear the inherited handoff before provider setup, preserving existing GUI and provider behavior; verify the child receives the synthetic value once and handoff state is gone after startup.

## 3. Regression and baseline verification

- [x] 3.1 Run `npm run test:wrapper`, `npm run test:powershell`, and the locked Python unittest command from Windows CI; record each result and any platform limitation. `test:wrapper` passed. Python ran 57 tests and passed. PowerShell ran 138 tests: 95 passed and 43 failed in existing nested fixture/ACL tests because `Get-FileHash` was unavailable and `Microsoft.PowerShell.Security` could not load; the `-NoBootstrap` integration case also exited 1 before its expected operation. All eight protected-handoff tests passed in the full run and focused runs on Windows PowerShell 5.1 and PowerShell 7.
- [x] 3.2 Strict OpenSpec validation passed. Final diff and Git status review preserved the pre-existing README, pyproject, test, LICENSE, and report changes; no unrelated files were staged or edited.
