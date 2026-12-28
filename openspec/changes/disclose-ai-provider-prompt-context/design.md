# Design

## Context

See `proposal.md` and `specs/ai-provider-prompt-disclosure/spec.md`. `Invoke-AiPoweredEdit` currently reads `program.md`, `train.py`, and the configured tail of `results.tsv`, builds one prompt string, then exports the selected provider credential and invokes `ai-powered`. A declined request must stop before the existing iteration commit, isolated training child, and `results.tsv` append.

## Goals / Non-Goals

**Goals:**

- Keep one source of truth for the provider prompt and the data shown in its preview.
- Require explicit approval before a cloud or potentially remote request.
- Preserve current automatic behavior for loopback Ollama and background local runs.
- Stop cleanly on cancellation, and fail closed with a nonzero result if disclosure preparation or presentation fails.

**Non-Goals:**

- Change prompt wording, provider routing, or which files and result rows the prompt currently contains.
- Make claims about cloud-provider or local Ollama retention.
- Add a provider SDK, dependency, or persistent consent setting.

## Decisions

1. **Return structured prompt inputs alongside the unchanged prompt string.** The builder will retain the exact existing prompt format and return the included source names, result-file name, and exact result excerpt from those same captured values. The preview will not reread files or independently reconstruct the request.
2. **Gate only destinations that may be remote.** OpenAI, Anthropic, and Azure OpenAI always require approval. Ollama requires approval unless its configured absolute URI is a loopback endpoint. This preserves local noninteractive automation while treating non-loopback or unparseable Ollama destinations as unverified and potentially remote.
3. **Use a labelled, keyboard-operable WPF preview for GUI mode and a plain-text preview plus explicit `Read-Host` confirmation for interactive CLI mode.** The result excerpt is read-only and scrollable in WPF. A redirected or unavailable confirmation surface fails closed. Only the selected provider credential is made available to `ai-powered`, after approval.
4. **Represent decline separately from “no model edit.”** The iteration returns a cancellation status before staging or running training. The loop recognizes it as a clean stop and does not append a result row. Disclosure preparation/presentation failures are marked separately, logged with a safe message, and terminate with a nonzero result.
5. **Keep preview and diagnostics free of credentials and full prompt text.** The preview lists file names and displays only the existing results excerpt. It does not print or log the complete prompt, API key, Azure endpoint, or raw Ollama URI with userinfo, path, query, or fragment.

## Risks / Trade-offs

- [Risk] A prompt may contain sensitive source or result data. → Show the exact recent-results excerpt and the source filenames before remote transmission; do not make retention claims.
- [Risk] A valid Ollama service can be hosted off-device. → Require approval unless the configured URI is positively classified as loopback; unknown destinations fail closed or require review.
- [Risk] GUI or CLI interaction may be unavailable for a cloud request. → Do not send the request; return a safe actionable nonzero failure.
- [Risk] Requiring approval before every remote model edit adds interaction to cloud runs. → Keep the decision adjacent to each actual request so the preview reflects the current worktree and results tail.
