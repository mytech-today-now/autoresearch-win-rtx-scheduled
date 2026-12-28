# Proposal

## Why

Run logs currently identify the model by its selected tag, which can be mutable and therefore cannot uniquely identify the model artifact used for an experiment. Recording an immutable provider identity where the launcher can resolve one makes later comparisons reproducible while keeping the existing friendly model selection.

## What Changes

- Capture Ollama's installed model digest at the start of RunNow and RunLoop workloads when the configured tag appears in the provider metadata.
- Record the selected model tag and a versioned identity status in the run-start log, including explicit unavailable or not-exposed states.
- Keep provider selection, model defaults and options unchanged; do not pull models as part of identity lookup or tests.
- Keep identity metadata optional so existing run logs remain readable.

## Capabilities

### New Capabilities

- `experiment-model-identity`: run metadata records the selected model tag and an immutable provider identity when available, or an explicit status when it is not.

### Modified Capabilities

None.

## Impact

- `scripts/launch.ps1` adds a bounded, read-only Ollama metadata lookup and records a versioned identity object in workload start logs.
- `tests/launch.Tests.ps1` adds mocked provider metadata coverage and verifies safe log fields.
- No dependency, provider routing, or model-selection changes.
