# Tasks

## 1. Credential Manager access and validation

- [x] 1.1 Add a Windows Credential Manager generic-credential reader and validate provider target, current SID, non-empty secret, and persistent scope; verify with mocked native-reader tests for valid, missing, wrong-SID, and session-only entries.
- [x] 1.2 Add cloud-policy validation for Unattended/S4U and actionable provider-specific setup guidance; verify that S4U is rejected and Interactive/IdleOnly pass the policy gate.

## 2. Registration and scheduled execution

- [x] 2.1 Gate cloud task registration before existing-task removal or registration; use synthetic credentials and mocked ScheduledTasks commands to verify valid registration and no mutation on missing credentials.
- [x] 2.2 Load the matching credential in the scheduled supervisor and hand it to the workload child through the protected pipe; verify with a mocked child that the secret is absent from process arguments and logs and that runtime lookup failures stop before child startup.
- [x] 2.3 Preserve Ollama scheduling, GUI Run Now, provider environment scoping, and secret omission from defaults; verify with focused regression tests and document Credential Manager targets and setup in README.md.

## 3. Integration verification

- [x] 3.1 Run the wrapper and acceptance suites in their disposable fixtures and the focused credential Pester tests; record failures and Windows/runtime limitations without registering a live task.

## Verification record

- `npm run test:wrapper` passed.
- `npm run test:acceptance` ran 148 checks: 104 passed and 44 failed because this host could not resolve `Get-FileHash` and could not load `Microsoft.PowerShell.Security` (including the dependent ACL commands); the PowerShell runtime fallback check also did not receive a candidate with `Source` metadata.
- Focused Pester checks passed under Windows PowerShell 5.1 and PowerShell 7: all 10 `Issue02` tests and all 8 protected API-key handoff tests in each runtime.
- These checks used synthetic credentials and disposable fixtures. No real key or live scheduled task was used.
