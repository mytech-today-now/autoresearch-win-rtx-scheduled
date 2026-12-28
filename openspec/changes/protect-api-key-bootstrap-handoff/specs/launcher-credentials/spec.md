# Spec Delta

## Purpose

Protect transient provider credentials while the launcher bootstraps its canonical checkout, without changing the existing provider selection or user-facing launch flow.

## ADDED Requirements

### Requirement: Bootstrap must not expose API keys in forwarded arguments or persisted launcher state

The launcher MUST keep a supplied API key out of arguments it constructs for canonical relaunch, task XML, persisted defaults, debug output, and launcher logs.

#### Scenario: Canonical bootstrap forwards a supplied API key
- **WHEN** a user supplies an API key while launching outside the canonical checkout
- **THEN** the canonical child receives the key only through a protected transient handoff, and the key value is absent from relaunch arguments, task XML, defaults, and logs

### Requirement: The canonical child consumes the protected credential handoff

The canonical child MUST retrieve the supplied key once through a handoff restricted to the current Windows user, and the selected provider MUST receive the key needed for startup.

#### Scenario: Protected credential is consumed for provider startup
- **WHEN** the canonical child starts with a pending protected credential handoff
- **THEN** it retrieves the key, clears the handoff locator and closes the handoff before provider startup completes, while preserving the existing provider flow

### Requirement: Unavailable credential handoff must fail closed

The launcher MUST block provider startup when the protected handoff cannot be created, connected, or consumed, and MUST report a safe actionable error with a nonzero result.

#### Scenario: Secure handoff is unavailable
- **WHEN** creation, access, connection, or reading of the protected handoff fails
- **THEN** no provider starts, the launcher returns a nonzero result, and all created handoff resources are disposed without logging the key
