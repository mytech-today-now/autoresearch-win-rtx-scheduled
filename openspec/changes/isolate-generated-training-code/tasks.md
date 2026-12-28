# Tasks

## 1. Windows isolation boundary

- [x] 1.1 Add AppContainer profile, scoped ACL grant/rollback, curated child environment, limited handle inheritance, and creation-time kill-on-close Job Object helpers; verify PowerShell parsing and focused helper tests.
- [x] 1.2 Add an opt-in harmless Windows capability fixture for worktree write, undeclared file read/write, loopback networking, and synthetic credential environment checks; verify it is skipped outside an explicitly disposable Windows context.

## 2. Autoresearch integration and recovery

- [x] 2.1 Route approved and `-NoAiEdit` training through the isolation helper, preserve review/policy gates, retain candidates on refusal/setup failure, and stage then promote checkpoints; verify regression coverage for each path.
- [x] 2.2 Update the `-RunLoop` documentation with the AppContainer access boundary and data-cache requirement; verify it matches the implemented allowlist and failure behavior.
- [x] 2.3 Run `scripts/test-autoresearch-wrapper.ps1`, the supported Pester acceptance suite, `git diff --check`, and OpenSpec validation; report disposable VM and RTX evidence separately.
