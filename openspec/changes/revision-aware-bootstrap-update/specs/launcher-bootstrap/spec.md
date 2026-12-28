# Spec Delta

## Purpose

Controls which repository revision the launcher may check out or update before canonical relaunch, while keeping a prior canonical revision recoverable when an approved update fails.

## ADDED Requirements

### Requirement: Bootstrap requires an exact reviewed target revision

The launcher MUST require an operator or policy supplied full commit ID that exactly matches the fetched `origin/main` target before checking out or advancing canonical code.

#### Scenario: Target matches the supplied full commit ID
- **WHEN** the repository identity is valid and the fetched target matches the supplied full commit ID
- **THEN** bootstrap may check out or fast-forward to that target before relaunch

#### Scenario: Target pin is absent or does not match
- **WHEN** the target pin is absent, malformed, or differs from the fetched target
- **THEN** bootstrap MUST leave the prior canonical revision recoverable, show the observed target SHA and a safe next step, and start no relaunch child

#### Scenario: First install has no matching pin
- **WHEN** a new canonical clone has fetched `main` but the supplied pin is absent or stale
- **THEN** bootstrap MUST keep the clone without checking out its files and MUST allow a later attempt to continue only after the exact target SHA is supplied

### Requirement: Bootstrap preserves repository identity and fast-forward gates

The launcher MUST retain its canonical-root, `main` branch, exact `origin`, clean-tree, and fast-forward checks before changing an existing canonical checkout.

#### Scenario: Existing canonical identity or ancestry is invalid
- **WHEN** the canonical root, branch, origin, clean-tree, or fast-forward check fails
- **THEN** bootstrap MUST stop before updating tracked files or starting a relaunch child

### Requirement: Failed bootstrap updates retain a known-good revision

Before applying an approved update, the launcher MUST record the current full commit ID in a recoverable local reference and restore that revision if applying the target fails.

#### Scenario: Applying the approved target fails
- **WHEN** the update operation fails after the prior commit has been recorded
- **THEN** bootstrap MUST attempt to restore the prior commit, preserve its recovery reference, report rollback success or a manual recovery command, and start no relaunch child

### Requirement: Successful bootstrap preserves safe argument forwarding

After all provenance and update checks pass, the launcher MUST relaunch the verified canonical script with existing non-secret arguments in their original order and return the child exit code.

#### Scenario: Reviewed bootstrap completes
- **WHEN** the verified target is ready and the relaunch child exits
- **THEN** the child receives the existing non-secret arguments unchanged and bootstrap returns its exit code
