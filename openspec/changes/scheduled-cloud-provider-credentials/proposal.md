# Proposal

## Why

The launcher accepts a cloud API key in the GUI for the current process, while a scheduled task runs later as a separate process. Registering that task without a durable credential source leaves a cloud run unable to authenticate, and storing the GUI key in task state would expose it.

## What Changes

- Require a persistent Windows Credential Manager entry for the selected cloud provider and current Windows user before registering or replacing a scheduled task.
- Reject unattended S4U cloud tasks with guidance to use an interactive task policy.
- Retrieve the current user's provider credential when a scheduled task runs and hand it to the workload child over the existing protected, short-lived pipe.
- Keep credentials out of task XML, command-line arguments, defaults, logs, and GUI Run Now behavior.
- Document exact per-provider Credential Manager setup steps and add synthetic-key regression coverage.

## Capabilities

### New Capabilities

- `scheduled-provider-credentials`: Secure lifecycle for cloud credentials used by Windows Scheduled Tasks.

### Modified Capabilities

None.

## Impact

The change affects `scripts/launch.ps1`, its Pester tests, and launcher credential guidance in `README.md`. It uses the built-in Windows Credential Manager API and existing protected named-pipe handoff; no package dependency or persistent launcher configuration format is added.
