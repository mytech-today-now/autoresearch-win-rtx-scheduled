# Spec Delta

## Purpose

Allows users to review repository and experiment data before the launcher sends it to a provider, while keeping local Ollama distinct and preventing credentials or prompt contents from leaking into logs.

## ADDED Requirements

### Requirement: Review prompt context before remote provider requests
Before sending a prompt to OpenAI, Anthropic, Azure OpenAI, or an Ollama endpoint not verified as loopback, the launcher MUST present an accessible provider-aware summary generated from the exact prompt inputs. It MUST identify included source files and show the exact recent-results excerpt. The user MUST be able to cancel before transmission.

#### Scenario: User approves a cloud-provider preview
- **WHEN** the user starts a prompt request for OpenAI, Anthropic, or Azure OpenAI
- **THEN** an accessible preview identifies the provider, `program.md`, `train.py`, the recent `results.tsv` rows included, and requires an explicit approval before the provider call

#### Scenario: User cancels the preview
- **WHEN** the user declines or cancels a remote-provider preview
- **THEN** no provider request is made, the iteration stops before training, and existing source and result data remain unchanged

#### Scenario: Preview is used from the command line
- **WHEN** a remote-provider request runs in CLI mode with interactive input available
- **THEN** the same included-file and exact results excerpt are displayed as text and the request proceeds only after explicit approval

### Requirement: Describe Ollama destination accurately
The launcher MUST identify a loopback Ollama endpoint as local to the device and MUST treat a non-loopback or unverified endpoint as a possible network destination requiring preview and approval. Provider retention behavior MUST NOT be asserted.

#### Scenario: Ollama uses a loopback endpoint
- **WHEN** the configured Ollama endpoint is a loopback URI
- **THEN** the launcher describes it as a local service without making a retention claim

#### Scenario: Ollama uses a non-loopback or unverified endpoint
- **WHEN** the configured Ollama endpoint is not verified as loopback
- **THEN** the launcher presents the provider-aware preview and requires approval before sending prompt content

### Requirement: Fail closed and keep sensitive values out of disclosure logs
If the launcher cannot construct or present a complete prompt summary, it MUST stop before the provider call and report a safe actionable failure. Logs and diagnostics MUST NOT contain provider credentials or full prompt text.

#### Scenario: Prompt summary cannot be prepared or displayed
- **WHEN** prompt inputs cannot be read or the disclosure cannot be shown
- **THEN** the provider is not called, the run returns a nonzero failure result, and the message tells the user to verify the inputs and retry without exposing their contents

#### Scenario: Provider request is declined or fails
- **WHEN** the user declines the preview or the provider invocation fails
- **THEN** logs contain neither the full prompt nor any provider credential
