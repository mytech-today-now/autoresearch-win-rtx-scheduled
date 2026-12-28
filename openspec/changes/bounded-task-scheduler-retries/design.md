# Design

## Context

`Get-TaskXml` currently sets `RestartCount=3` and `RestartInterval=PT5M`. The task supervisor propagates the hidden loop's exit code. The loop already retries transient iteration failures with an exponential delay capped at 60 seconds and stops after `MaxConsecutiveIterationFailures`; it also records a terminal status and attempted iteration count. The supervisor state currently records its child PID and exit code but not its own attempt count or terminal reason.

## Goals / Non-Goals

**Goals:**
- Prevent Task Scheduler from rerunning a completed supervisor for any exit class.
- Keep transient retries bounded inside the existing loop behavior.
- Record a safe supervisor attempt count and terminal exit class/reason.
- Preserve the existing task replacement safeguards and child exit code.

**Non-Goals:**
- Changing loop limits, idle behavior, cancellation behavior, or provider flow.
- Registering or modifying the user's live task.
- Running training, contacting a paid provider, or proving Windows scheduler behavior on the development host.

## Decisions

### Disable scheduler-level restarts

Task Scheduler exposes restart-on-failure as a general setting, not a predicate over application exit codes. Omit `RestartOnFailure` by setting the generated task's restart count to zero and leaving the interval unset. Keep transient iteration retries in the loop's existing failure threshold and 5/10/20/40/60-second capped backoff. Success, idle stops, cancellation, lock-busy, terminal failure, containment failure, and unknown child exits therefore receive no outer task retry.

### Record explicit terminal classes

Map child exit code 0 to `success-or-policy-stop`, 1 to `child-failure`, 2 to `already-running`, 3 to `process-cleanup-failure`, 4 to `loop-terminal-failure` (failure threshold or deadline with no success), 5 to `isolation-failure`, and all other values to `unexpected-child-exit`. The supervisor state records one attempted child launch when it reaches process startup, zero if credential setup prevents the launch, the child exit code, the mapped reason, and `schedulerRetryCount=0`. The loop's existing terminal record remains the source of the more specific idle/cancellation reason and iteration count. Metadata added for this policy contains no credentials.

### Verify real scheduler behavior separately

Mocked tests parse generated XML and exercise success, transient failure, idle stop, and cancellation without registering tasks. A separate disposable-VM procedure uses one synthetic failing child, inspects task history and exported XML/count/interval, then exports and removes only its uniquely named probe task. No live task is changed as part of implementation.

## Risks / Trade-offs

- A task already registered with three restarts retains that configuration until an authorized re-registration. The implementation does not modify it automatically.
- Windows Task Scheduler XML serialization of a zero restart count must be checked on the supported Windows VM. The VM check remains unverified until run.
- Disabling scheduler retries means a transient failure that escapes the loop's own retry boundary waits for the next scheduled trigger; this avoids an unbounded second retry layer and avoids retrying intentional stops.
