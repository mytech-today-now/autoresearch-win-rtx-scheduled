# Proposal

## Why

The launcher sends `program.md`, the current `train.py`, and recent `results.tsv` rows through `ai-powered` without showing the user that content boundary first. A provider-aware preview and cancellation gate let users review the actual request before cloud transmission while keeping local Ollama distinct and making no unsupported retention claims.

## What Changes

- Build the prompt and its disclosure summary from the same captured source and results data.
- Show an accessible preview of included file names and the exact results excerpt before cloud requests; cancellation prevents the request and stops the iteration without changing source or results.
- Identify loopback Ollama as local by endpoint and require the same review when an Ollama endpoint is not verified as loopback.
- Keep provider credentials out of the preview, prompt logs, and diagnostics. Fail closed with a safe actionable error if the preview cannot be prepared or displayed.
- Add synthetic-only provider mock regressions and run the AI provider verifier.

## Capabilities

### New Capabilities

- `ai-provider-prompt-disclosure`: User review, provider scope, cancellation, and safe failure behavior for prompt context sent through `ai-powered`.

### Modified Capabilities

None.

## Impact

- `scripts/launch.ps1` prompt construction, provider disclosure, and iteration cancellation handling.
- `tests/launch.Tests.ps1` and `scripts/test-autoresearch-acceptance.ps1` synthetic provider mock coverage.
- No provider SDK, dependency, routing, or prompt-content change.
