# Design

## Context

See `proposal.md` for the motivation. The workflow currently has one Windows job, a fixed Python 3.11 setup step, and locked dependency installation and unittest discovery. The repository's `.python-version` is `3.10`, so uv must receive an explicit interpreter selection for each matrix entry.

## Goals / Non-Goals

**Goals:**

- Exercise the declared Python lower bound and retain Python 3.11 coverage on Windows.
- Make the effective interpreter verifiable and keep dependency installation locked.
- Detect drift between the manifest minimum, lock minimum, and CI matrix without adding a test dependency.

**Non-Goals:**

- Changing `requires-python`, dependency versions, or the CUDA 12.8 Torch index.
- Running the non-Python PowerShell and Node checks twice.

## Decisions

- Put the locked Python sync and unittest suites in a focused Windows job with a `3.10` / `3.11` matrix. Keep the existing script-verification job on Python 3.11 for workflow parsing and its other checks. This avoids duplicating unrelated Node and PowerShell work.
- Pass the matrix version to both `uv sync --locked` and `uv run --locked --no-sync`. The explicit selection overrides `.python-version` and keeps the runtime aligned with setup-python.
- Add a stdlib-only unittest contract check. It reads the manifest and lock lower bounds and extracts the small workflow matrix declaration; it also checks the locked sync/test commands and the runtime selected for the job. The existing workflow syntax validation remains responsible for general YAML parsing.
- Treat `uv sync --locked` under the Python 3.10 matrix entry as the lock-resolution check. Do not regenerate or modify `uv.lock` to make the test pass.

## Risks / Trade-offs

- [CUDA-enabled Torch makes two matrix syncs slower] → Keep the existing uv cache and CPU-only test environment; both entries are needed to establish interpreter compatibility.
- [A static matrix parser can become sensitive to formatting] → Keep the matrix as a small inline version list and validate the whole workflow with the existing PyYAML step.

## Migration Plan

No migration is required. The next Windows CI run will exercise both versions. If Python 3.10 fails, keep the failure visible and fix only evidence-backed compatibility issues; do not raise the manifest minimum without an explicit decision.

## Open Questions

None.
