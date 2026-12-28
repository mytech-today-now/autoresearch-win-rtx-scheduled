# Design

## Context

See `proposal.md` for the motivation and scope. The launcher has a bounded process-tree stop helper and exposes injectable idle/process wait providers for Pester. Its IdleOnly task policy continues to request `RunOnlyIfIdle`, a five-minute idle duration, a one-hour wait, and `StopOnIdleEnd`. The repository procedure says real Task Scheduler descendant behavior is not verified. This host has no accessible VM manager, so mocked results cannot close that evidence gap.

## Goals / Non-Goals

**Goals:**

- Exercise the idle activity, timeout cleanup, and cleanup failure paths with deterministic process and idle-state providers.
- Assert interrupted work does not produce a score and that checkpoint/worktree recovery remains available.
- Use the existing disposable-VM procedure to determine whether Task Scheduler permits bounded cleanup to finish.

**Non-Goals:**

- Change scheduler settings or launcher supervision without a failing disposable-VM observation.
- Register or modify a production scheduled task, add dependencies, or run training/provider code in the VM probe.

## Decisions

- Keep Pester tests isolated with fake processes, provider scriptblocks, and temporary Git fixtures. Use direct timeout cleanup mocks where the iteration layer invokes the process-tree helper.
- Run the real Scheduler probe only from a disposable Windows VM snapshot with a unique temporary task name, harmless supervisor/worker processes, and fixture data outside the repository's results and checkpoint paths.
- Treat successful process termination as verified only when recorded PIDs are gone and fixture/recovery assertions pass. A failed or unavailable cleanup result remains explicit, nonzero, bounded, and fail closed.
- If the VM demonstrates that Task Scheduler stops the supervisor before its children, make only the smallest supervision adjustment that restores the stated contract, then repeat the disposable-VM matrix. Otherwise preserve the current runtime behavior and record the evidence in the existing procedure.

## Risks / Trade-offs

- [Risk] Task Scheduler may terminate the supervisor before its cleanup code can finish. → The disposable-VM probe records the supervisor and worker PIDs and treats any surviving descendant as a failure.
- [Risk] A mocked process provider could make launcher behavior appear correct while host Scheduler behavior still differs. → Keep the VM matrix as a separate required verification layer and leave documentation marked unverified until it passes.
- [Risk] This host cannot run the VM procedure. → Complete local Pester coverage here, leave the VM task pending, and report the system result as NOT RUN.
