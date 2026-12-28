# Spec Delta

## Purpose

Scheduled cloud-provider runs use a persistent credential scoped to the Windows user who owns the task. Registration fails safely when that credential is unavailable or cannot be used by the selected task policy.

## ADDED Requirements

### Requirement: Cloud task registration requires a matching persistent user credential

Before registering or replacing a scheduled task for a cloud provider, the launcher MUST verify a persistent generic Windows Credential Manager entry for that provider and the current Windows user's SID. A GUI-entered key alone MUST NOT satisfy this check.

#### Scenario: Matching credential is provisioned
- **WHEN** a user registers an OpenAI, Anthropic, or Azure task with a persistent generic credential whose target and username match the selected provider and current SID
- **THEN** the launcher may register the task without serializing the credential into task state

#### Scenario: Credential is missing or has the wrong scope
- **WHEN** the selected provider credential is missing, empty, session-only, or tagged for a different Windows SID
- **THEN** registration fails with provider-specific setup steps before an existing task is removed or a new task is registered

### Requirement: Scheduled cloud runs retrieve credentials for the task principal

The scheduled supervisor MUST retrieve the selected provider's credential from the current Windows user's Credential Manager and pass it to the workload child through a current-user-protected, short-lived handoff. If retrieval or handoff fails, the run MUST stop before provider startup and return a nonzero result.

#### Scenario: Scheduled cloud run starts
- **WHEN** a registered cloud task starts under the Windows user whose SID is stored with the matching provider credential
- **THEN** the child receives the key through the protected handoff, and the key is absent from task XML, process arguments, defaults, and logs

#### Scenario: Credential is unavailable at runtime
- **WHEN** a credential is removed, changed to a different SID, or cannot be read or handed off
- **THEN** the scheduled run stops before provider startup and records only a safe actionable error

### Requirement: Cloud tasks cannot use the unattended S4U policy

The launcher MUST reject cloud-provider registration with the Unattended S4U policy because that logon type cannot access the network or encrypted files. The error MUST direct the user to an interactive task policy.

#### Scenario: Cloud provider selected with Unattended policy
- **WHEN** a user registers a cloud-provider task using the Unattended policy
- **THEN** registration fails before task replacement and explains that Interactive or IdleOnly is required

### Requirement: Local provider and immediate GUI runs keep their behavior

The credential gate MUST apply only to scheduled cloud-provider tasks. Ollama scheduling and the existing GUI Run Now credential flow MUST continue to work without requiring a Credential Manager entry.

#### Scenario: Ollama task registration
- **WHEN** a user registers a scheduled task for Ollama
- **THEN** registration does not require a cloud credential

#### Scenario: GUI Run Now with an in-memory key
- **WHEN** a user starts a cloud-provider run immediately from the GUI with a key in the PasswordBox
- **THEN** the current run uses that key without persisting it or requiring a Credential Manager entry
