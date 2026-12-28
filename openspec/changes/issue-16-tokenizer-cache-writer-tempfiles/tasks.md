# Tasks

## 1. Regression Coverage

- [x] 1.1 Add a socket-barrier subprocess test for two simultaneous writes to one isolated cache path; verify distinct sibling temporary files, successful or clearly reported replacement-race outcomes, and a complete final JSON payload.
- [x] 1.2 Add a synchronized failing-writer test plus serialization, flush, and replacement fault tests; verify only the failing writer's file is cleaned, the other writer can finish, previous cache bytes survive failure, and replacement uses the destination directory.

## 2. Cache Writer Fix

- [x] 2.1 Replace the shared suffix path in `_write_json_cache` with an exclusively created unique same-directory temporary file, flush and close before replacement, and clean only the owned path on every failure; verify all cache-writer regressions and existing schema/fingerprint tests pass.

## 3. Integration Verification

- [x] 3.1 Run the locked Python unittest suite and strict OpenSpec validation; record actual results and any environment limitations.
