# Spec Delta

## Purpose

The launcher creates and replaces its scheduled task without discarding a working definition when preparation or scheduler registration fails.

## ADDED Requirements

### Requirement: Scheduled task replacement prepares and updates in place

The launcher MUST generate and validate the replacement definition before changing Task Scheduler state. When replacing an existing task, it MUST update the configured task name and path in place and MUST NOT unregister it first. Successful registration MUST retain the configured task identity, principal, trigger, scheduler policy, idle behavior, and multiple-instance settings, and MUST NOT create a duplicate task.

#### Scenario: Replacement XML generation or validation fails

- **WHEN** an existing task is present and generating or validating replacement XML fails
- **THEN** the existing task remains unchanged and registration is not attempted

#### Scenario: Existing task export fails

- **WHEN** an existing task is present but its definition cannot be exported for rollback
- **THEN** the launcher reports that no replacement was made and leaves the existing task unchanged

#### Scenario: Existing task replacement succeeds

- **WHEN** valid replacement XML is registered for an existing task at the configured path
- **THEN** the same task is updated in place with the configured identity and settings, and no unrelated task is changed

### Requirement: Failed task replacement restores the previous definition

Before replacing an existing task, the launcher MUST preserve its exported definition. If replacement registration fails, the launcher MUST attempt to restore that definition. A failure to restore MUST be reported distinctly and MUST return an exit code different from an ordinary registration failure.

#### Scenario: Replacement registration fails and rollback succeeds

- **WHEN** registration of a replacement definition fails but the previous definition can be registered again
- **THEN** the previous action, trigger, principal, and settings remain available, and the failure clearly reports that rollback succeeded

#### Scenario: Replacement registration and rollback both fail

- **WHEN** registration of a replacement definition fails and restoring the previous definition also fails
- **THEN** the launcher reports a distinct rollback failure and returns a distinct nonzero exit code
