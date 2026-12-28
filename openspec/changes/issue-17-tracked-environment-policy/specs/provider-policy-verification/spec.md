# Spec Delta

## Purpose

Defines the provider verifier's repository policy for environment-named files. It rejects prohibited tracked files while keeping ignored local configuration private and unread.

## ADDED Requirements

### Requirement: Prohibited tracked environment files are rejected
The verifier SHALL inspect Git-index pathnames and return a nonzero result when a tracked environment-named file other than `.env.example` is present. This policy check MUST NOT read the file contents.

#### Scenario: Force-tracked environment file
- **WHEN** the Git index contains a tracked `.env` file with synthetic credential content
- **THEN** verification fails and reports the offending pathname without printing the credential content

### Requirement: Local environment files remain private
The verifier MUST exclude environment-named files from content scanning and MUST NOT read or print ignored, untracked local environment contents.

#### Scenario: Ignored local environment file
- **WHEN** an ignored, untracked `.env` file exists in the repository
- **THEN** verification passes when all other checks pass, the file remains unchanged, and its contents are absent from output

### Requirement: Placeholder environment template remains permitted
The verifier SHALL permit a tracked `.env.example` placeholder template and MUST NOT scan its contents as local configuration.

#### Scenario: Tracked placeholder template
- **WHEN** the Git index contains `.env.example` and no prohibited environment file
- **THEN** verification passes without reading the template contents

### Requirement: Missing Git metadata is reported explicitly
When Git metadata is unavailable, the verifier SHALL report that tracked-path policy could not be evaluated; it MUST fail in CI and MAY continue other checks outside CI.

#### Scenario: Local invocation outside a Git worktree
- **WHEN** verification runs outside a Git worktree and CI is not enabled
- **THEN** it reports the skipped tracked-path policy and continues the remaining provider checks

#### Scenario: CI invocation without a Git worktree
- **WHEN** verification runs in CI without Git worktree metadata
- **THEN** verification fails with an actionable policy-check error
