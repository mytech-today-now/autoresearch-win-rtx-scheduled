# Design

## Context

See `proposal.md` for the motivation and `specs/training-workload-coordination/spec.md` for observable behavior. `scripts/launch.ps1` already derives a repository identity, holds a named Windows mutex for `RunLoop`, writes an owner sidecar with process start identity, recovers abandoned mutexes, and releases the lock in the outer `finally`. The main launcher acquires this lock before storage initialization for command-line `RunLoop`; `RunNow` currently reaches `Invoke-Workload` without it. The GUI determines its action only after displaying the window.

## Goals / Non-Goals

**Goals:**

- Reuse one repository lock and owner record for both training actions.
- Report the requested and current workload, with process identity when available.
- Keep rejection fail-fast and ensure cleanup releases only a lock owned by this process.
- Exercise contention through real launcher worker processes and a fake trainer child.

**Non-Goals:**

- Queueing or waiting for a busy repository.
- Coordinating different repository roots or changing the experiment/checkpoint flow.
- Adding a global GPU registry, dependency, or persistent run-state format.

## Decisions

1. **Reuse the existing named mutex and repository hash.** Add the workload to the diagnostic owner record and keep the current PID plus process-start-time check. A second mutex or lock-file protocol would create competing authorities and complicate abandoned-owner recovery.

2. **Reject contention with the existing exit code 2.** Keep the loop's nonblocking policy so scheduled and interactive callers get a prompt, truthful result. Include the requested action and recorded owner action/PID/start time in the message; use a generic busy message if the owner sidecar is missing or unreadable. Waiting or queueing would change caller timing and complicate cancellation.

3. **Acquire once at the launcher boundary.** Explicit command-line training actions acquire before storage initialization and preflight. A GUI `RunNow` acquires immediately after the user selects it and before preflight or workload execution. `RunLoop` continues to use the existing lock, and its internal entry point continues to acquire when called without an already-held launcher lock.

4. **Keep the kernel mutex authoritative.** Never take a lock from a process that still owns the mutex, regardless of owner-record age or PID state. Preserve abandonment recovery and delete diagnostic metadata only when its PID and process-start identity match the current owner. Retain the outer `finally` release path for success, returned errors, and thrown errors.

5. **Use disposable process fixtures.** Extend the existing loop worker to run either workload and add a fake child that waits at a barrier before writing one row to fixture `results.tsv`. Process tests can then assert that a rejected contender starts no child, leaves the active results/log unchanged, and reports the actual owner. Existing stale-owner and independent-root tests remain in place.

## Risks / Trade-offs

- [Owner metadata is unreadable while the kernel lock is still held] → Treat the mutex as authoritative and return a generic busy message without touching run data.
- [Older launcher copies do not coordinate `RunNow`] → The guarantee applies to invocations using this shared policy; the new launcher does not terminate or steal work from older processes.
- [The GUI reads configuration before the selected action is known] → Acquire immediately after selection and before preflight or training, while keeping the existing interactive configuration flow.

## Migration Plan

No user data migration is required. Existing owner records without a workload field remain readable and produce a generic owner-action label. If rollback is needed, restore the launcher and tests; the mutex name and owner-file location remain unchanged, so an active process can finish and release its lock normally.
