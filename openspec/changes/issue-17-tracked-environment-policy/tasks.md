# Tasks

## 1. Regression coverage

- [x] 1.1 Add a disposable Git-backed acceptance fixture with an ignored synthetic `.env`, a temporary Git index, a read guard, and a tracked `.env.example` case; verify output, exit codes, and fixture preservation.
- [x] 1.2 Register the regression in the acceptance scenario list and confirm it fails against the current verifier because the tracked `.env` is not rejected.

## 2. Verifier policy

- [x] 2.1 Reject tracked `.env`-prefixed paths from Git-index pathnames, allow `.env.example`, and report Git-metadata failures according to local and CI policy; verify the targeted acceptance scenario passes.
- [x] 2.2 Skip environment-named filesystem entries before metadata or content reads while preserving existing manifest and source checks; verify the provider fixture scenarios pass.

## 3. Integration verification

- [x] 3.1 Run `npm run verify:ai-provider`, `npm run verify:clean-archive`, the acceptance harness, and OpenSpec validation; record exact results and remaining limits.

## Verification results

- The regression failed before the verifier fix because a force-tracked synthetic `.env` passed.
- `npm run verify:ai-provider`: passed in the active checkout.
- `npm run verify:clean-archive`: passed against the current Git index archive tree.
- `npm run test:acceptance`: all provider policy and preceding acceptance scenarios passed. The later Pester phase reported 204 total, 186 passed, 16 failed, and 2 skipped, so the acceptance command exited nonzero.
- No-Git local skip, CI fail-closed behavior, and unexpected Git-error handling passed in disposable or intercepted checks.
- `openspec validate --strict`: passed.
