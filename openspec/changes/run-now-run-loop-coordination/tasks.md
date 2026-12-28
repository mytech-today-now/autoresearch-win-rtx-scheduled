# Tasks

## 1. Shared lock behavior

- [x] 1.1 Record the workload alongside the existing process and repository identity, and make busy messages identify requester and owner; verify owner-format and legacy-metadata cases in Pester.
- [x] 1.2 Acquire the shared lock for command-line and GUI `RunNow` before preflight or workload execution, retaining the outer `finally` release; verify fail-fast exit and the existing `RunLoop` behavior in Pester.

## 2. Process regression coverage

- [x] 2.1 Add a fake trainer child and exercise `RunLoop` then `RunNow` and `RunNow` then `RunLoop`; verify one trainer writes results, the contender starts none, results/logs are preserved, and both statuses identify the actual outcome.
- [x] 2.2 Verify live ownership is not stolen, an abandoned owner is recoverable, and separate repository roots can run concurrently using disposable process fixtures.

## 3. Documentation and acceptance

- [x] 3.1 Update the README's locking description for both actions and verify it matches the CLI's busy policy and exit status.
- [x] 3.2 Run the launcher Pester suite and acceptance wrapper with fake children; record the outcome and confirm no physical GPU is used.
