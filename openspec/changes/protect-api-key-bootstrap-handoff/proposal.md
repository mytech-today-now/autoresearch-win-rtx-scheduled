# Proposal

## Why

The launcher currently includes `-ApiKey` in the canonical PowerShell relaunch arguments. That exposes the credential through live process command-line metadata even though persisted task state is redacted. A short-lived protected handoff removes that exposure without changing provider selection or the masked GUI flow.

## What Changes

- Exclude `ApiKey` from all serialized bootstrap arguments.
- Transfer a supplied key to the canonical child through a one-use local named pipe restricted to the current Windows user; keep the pipe locator non-secret and transient.
- Fail closed with a safe actionable error if the protected handoff cannot be created, connected, or consumed, and dispose resources on success and failure.
- Add synthetic-credential regression coverage for argument vectors, process command lines, logs, task XML, child retrieval, cleanup, and secure-handoff failure.

## Capabilities

### New Capabilities

- `launcher-credentials`: Protect transient provider credentials during launcher bootstrap and provider startup.

### Modified Capabilities

None.

## Impact

The change is limited to `scripts/launch.ps1` and its Pester tests. It uses Windows named-pipe access control available to the supported Windows PowerShell 5.1 and PowerShell 7 runtimes and adds no dependency. Persisted defaults, task XML redaction, provider selection, and GUI behavior remain unchanged.
