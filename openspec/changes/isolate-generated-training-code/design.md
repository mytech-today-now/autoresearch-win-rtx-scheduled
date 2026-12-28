# Design

## Context

`Invoke-AutoresearchIteration` already creates a separate Git worktree and exact-phrase review gate, but starts `uv run train.py` as an ordinary user process. Training writes checkpoints to the source checkout and uses a per-user autoresearch cache. See `proposal.md` and `specs/generated-training-isolation/spec.md` for the behavior contract.

## Goals / Non-Goals

**Goals:**

- Keep approved code inside a Windows AppContainer with no declared network capabilities.
- Grant filesystem access only to the current worktree and the existing Python runtime and autoresearch cache required to preserve training behavior.
- Keep inherited handles and environment variables allowlisted, and terminate descendants with the iteration.
- Keep checkpoint recovery at `artifacts/checkpoints` while denying the child direct access to the source checkout.

**Non-Goals:**

- Sandboxing direct `-RunNow` execution of the user's current `train.py`.
- Changing the model, Python dependency set, scheduler policy, or AI provider workflow.
- Claiming CUDA or RTX compatibility without a disposable Windows GPU test.

## Decisions

1. **Use a regular Windows AppContainer with zero optional capabilities.** Windows exposes AppContainer process creation through `STARTUPINFOEX` and `PROC_THREAD_ATTRIBUTE_SECURITY_CAPABILITIES`. An empty capability list avoids granting the public or private network capabilities. A regular AppContainer is preferred to an LPAC because Python, `uv`, and Windows/NVIDIA runtime files need normal system-package access; it still requires explicit ACL grants for the user's worktree, Python environment, and data cache. A restricted token or Job Object alone does not provide the required filesystem and network boundary.

2. **Use temporary, exact-SID ACL grants.** Create a fresh per-loop AppContainer profile. Grant read/execute access to the existing `.venv` and base Python runtime, modify access to the dedicated autoresearch cache, and modify access to only the current iteration worktree. Record each successful grant and remove only that AppContainer SID's ACEs during rollback and cleanup. Any grant or cleanup failure blocks training; it never falls back to an ordinary process. The worktree is preserved when access cleanup fails.

3. **Create the process with only required handles and a curated environment.** Pass only standard input/output/error handles, direct logs to files inside the worktree, and pass an allowlisted environment with `USERPROFILE`, temp paths, and uv cache paths scoped to the worktree. Point `UV_PROJECT_ENVIRONMENT` at the existing read-only project `.venv`, and use `--offline --no-sync` so the launcher does not install or fetch packages in the child. Provider keys, general user environment, and user configuration paths are omitted.

4. **Assign the child to a kill-on-close Job Object at process creation.** Use `PROC_THREAD_ATTRIBUTE_JOB_LIST` together with `JOB_OBJECT_LIMIT_KILL_ON_JOB_CLOSE`, so descendants inherit the boundary and the OS terminates the job if the launcher exits unexpectedly. If the current Windows version or job nesting restrictions prevent creation, keep the candidate and fail closed.

5. **Stage checkpoints inside the worktree and promote them after shutdown.** Pass the iteration worktree's `artifacts/checkpoints` path to `train.py`. After the root process exits and the Job Object has no active descendants, move only newly created `run-*` directories to the existing source checkpoint root. Refuse collisions, preserve partial checkpoint output on failure, and retain the worktree if promotion fails.

## Risks / Trade-offs

- [AppContainer may not support a particular Python/CUDA/NVIDIA runtime operation] → Keep the boundary mandatory and fail closed; run the harmless AppContainer capability probe in a disposable Windows VM, then verify actual RTX training separately.
- [Recursive ACL setup may be slow or an ACL may block grant/removal] → Perform runtime/cache grants once per loop, scope worktree access per iteration, log safe actionable failures, and preserve recoverable worktrees.
- [The dataset may not be cached while network access is denied] → Keep the dedicated autoresearch cache as an explicit capability and document that data preparation must happen through the existing trusted preparation flow before isolated training.
- [The launcher may be forcibly terminated before ACL rollback completes] → Close the kill-on-close job handle and log the temporary profile, SID, and granted paths for cleanup. A later run uses a new identity and never trusts the prior session or falls back to an ordinary process; a forced termination may still require manual removal of the stale ACL entries.

## Migration Plan

No persisted configuration or dependency migration is required. On first loop execution, the launcher creates a temporary per-user AppContainer profile and scoped ACL grants. Normal exit removes the grants and profile. Setup, process-creation, or rollback errors return nonzero and keep the candidate worktree; a later loop creates a new identity and starts only after all new grants succeed.
