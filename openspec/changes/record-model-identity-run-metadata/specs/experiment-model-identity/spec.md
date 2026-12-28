# Spec Delta

## Purpose

Run metadata identifies the selected model artifact when a provider exposes an immutable identity, while preserving the friendly model tag and remaining compatible with older logs.

## ADDED Requirements

### Requirement: Record selected model and immutable identity

Each new workload start record MUST retain the selected model tag and include an optional, versioned identity object whose status distinguishes a resolved identity, an unavailable identity, and a provider identity that the launcher does not expose.

#### Scenario: Ollama exposes an immutable model digest
- **WHEN** an Ollama workload starts and provider metadata contains the selected model tag with a digest
- **THEN** the run record retains the selected tag and records the digest with resolved status

#### Scenario: Ollama identity is unavailable
- **WHEN** an Ollama workload starts and its metadata cannot provide a digest for the selected tag
- **THEN** the run record retains the selected tag and records an explicit unavailable status without inventing an identity

#### Scenario: Provider identity is not exposed by the launcher
- **WHEN** a workload starts with a provider for which the launcher has no immutable identity source
- **THEN** the run record retains the selected tag and marks identity as not exposed

### Requirement: Keep identity capture safe and non-disruptive

Identity capture MUST use model metadata only, MUST NOT include credentials or prompt content in identity records, and MUST NOT change model selection, routing, or model availability.

#### Scenario: Identity capture runs for an Ollama workload
- **WHEN** the launcher captures model identity
- **THEN** it reads provider metadata without sending prompt content, changing the selected tag, or pulling a model

#### Scenario: Older run logs are read
- **WHEN** a reader processes a run log written before identity metadata was added
- **THEN** the reader continues to process the log without requiring the optional identity object
