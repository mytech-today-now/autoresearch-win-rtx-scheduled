# Design

## Context

See `proposal.md` for the motivation and `specs/scheduled-provider-credentials/spec.md` for the behavior contract. The launcher already creates task XML without API keys and has a current-user ACL-protected named-pipe handoff for short-lived child-process startup. Windows Credential Manager reads credentials from the current token's credential set.

## Goals / Non-Goals

**Goals:**

- Reuse only a persistent generic credential for the selected provider and current user SID.
- Validate before unregistering or registering a task, preserving any working task when setup is incomplete.
- Retrieve the credential again at run time and use the existing protected pipe to transfer it to the workload child.
- Preserve Ollama scheduling, GUI Run Now, provider environment scoping, and secret omission from serialized state.

**Non-Goals:**

- Add a credential provisioning UI or package dependency.
- Support cloud credentials with the Unattended S4U policy.
- Store the GUI key in defaults, task XML, arguments, environment variables, or logs.

## Decisions

1. **Use the native Windows Credential Manager API.** Read a generic credential using `CredReadW` under the current Windows token. Require the provider-specific target, username equal to the current SID, a non-empty secret, and persistent local-machine or enterprise persistence. This binds the entry to the current user's vault and checks the explicit principal tag. No credential-writing API is added; provisioning remains in the standard Windows Credential Manager UI.

2. **Validate before task mutation and read again at runtime.** Registration checks the credential before querying/replacing an existing task. Scheduled execution reads the credential again because users can remove or change it after registration. A missing or invalid entry returns safe setup guidance without logging the value.

3. **Use the existing protected pipe for the workload child.** The task supervisor uses the current-user ACL-protected, one-client handoff already used during canonical bootstrap. The pipe name is transient, the key stays out of child arguments and task state, and cleanup follows the existing fail-closed path.

4. **Reject cloud tasks using S4U.** Task Scheduler's S4U logon has no network access and cannot access encrypted files. Require Interactive or IdleOnly so the task uses the same logged-in Windows account that owns the Credential Manager entry.

5. **Provision through Credential Manager's generic credential form.** Use a stable target per provider under `myTech.Today/autoresearch-win-rtx-scheduled/`, set the username to the current SID from `whoami /user`, and enter the provider key in the password field with persistent storage enabled. The registration error and README carry the exact target and steps.

## Risks / Trade-offs

- [Risk] Credential Manager may be unavailable in a task logon session or a user may remove the entry after registration. → Runtime lookup fails closed before provider startup, and the log contains only setup guidance.
- [Risk] The credential is a managed secret available to code running as the same Windows user. → The target is provider-specific, the username is checked against the current SID, and transfer uses the protected short-lived pipe; this does not isolate against code already running as that user.
- [Risk] Users who need a task to run while logged out cannot use the cloud provider through S4U. → Registration explains the network restriction and offers Interactive or IdleOnly; Ollama remains available under existing policies.

## Migration Plan

1. Add a persistent generic credential for each cloud provider used by a scheduled task.
2. Register or re-register the task using Interactive or IdleOnly.
3. If registration or runtime lookup fails, keep any existing task intact, provision/fix the entry, and retry.

No existing defaults or task XML migration is required.
