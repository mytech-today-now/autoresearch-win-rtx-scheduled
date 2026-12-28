# Spec Delta

## Purpose

Defines how scheduled training runs bound transient iteration retries and record terminal outcomes without restarting intentional stops or exposing credentials.

## ADDED Requirements

### Requirement: Transient iteration retries remain bounded inside the loop

The training loop MUST retry transient iteration failures only within the active loop, using its configured consecutive-failure limit and capped backoff. Reaching that limit MUST leave a terminal nonzero failure result for the supervisor.

#### Scenario: Transient iteration failure is retried within the configured limit
- **WHEN** a training iteration fails transiently and the consecutive-failure limit has not been reached
- **THEN** the loop records the failed attempt and waits using its bounded backoff before the next iteration

#### Scenario: Consecutive iteration-failure limit is reached
- **WHEN** consecutive transient iteration failures reach the configured limit
- **THEN** the loop records the terminal failure and returns its existing nonzero failure result without starting another iteration

### Requirement: Task Scheduler does not restart a completed supervisor

Registered autoresearch tasks MUST NOT configure Task Scheduler automatic restart-on-failure. This applies to every scheduler policy and every child exit class; transient iteration retry remains the loop's responsibility.

#### Scenario: Task XML is generated for each scheduler policy
- **WHEN** task XML is generated for Interactive, IdleOnly, or Unattended policy
- **THEN** the XML omits the RestartOnFailure setting and cannot relaunch a completed supervisor

#### Scenario: Supervisor exits with a failure
- **WHEN** the child returns a nonzero exit code after its bounded loop or reports another terminal failure
- **THEN** the supervisor preserves that exit code and Task Scheduler does not restart the task

### Requirement: Intentional stops remain terminal

Successful completion, idle-policy stops, and cancellation MUST remain terminal outcomes that do not cause a redundant task launch. Their existing loop policy and exit signaling MUST be preserved.

#### Scenario: Idle policy stops or skips work
- **WHEN** the idle gate expires, activity resumes, or idle detection is unavailable
- **THEN** the loop records the specific idle stop reason and the completed task is not restarted

#### Scenario: User cancels before another iteration
- **WHEN** cancellation is received during a loop run
- **THEN** the loop records cancellation, starts no further iteration, and the task is not restarted

### Requirement: Final task state records safe attempt and terminal metadata

The supervisor MUST record its child launch attempt count, terminal exit class, and terminal reason in task state and logs. Retry metadata MUST contain only non-secret values and MUST NOT include provider credentials.

#### Scenario: Child exits successfully or by policy stop
- **WHEN** the child returns exit code zero
- **THEN** the final task state records the attempt count and a zero-exit terminal class while the loop log retains the specific terminal reason and iteration count

#### Scenario: Child exits nonzero or cannot be started
- **WHEN** a child exits nonzero or credential/process setup prevents child startup
- **THEN** the final task state records the attempt count and terminal failure reason without changing failure signaling or logging credential values
