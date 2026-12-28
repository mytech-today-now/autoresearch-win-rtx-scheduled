# Design

## Context

See `proposal.md` for the motivation and `specs/experiment-model-identity/spec.md` for the behavior contract. The launcher already writes JSONL start records for RunNow and RunLoop and stores the selected tag in the RunNow record. OpenSpec has no existing capability specs to extend.

## Goals / Non-Goals

**Goals:**

- Use one bounded helper for the immutable identity lookup and its versioned metadata shape.
- Capture identity before workload execution in both start paths.
- Keep unsupported providers and lookup failures explicit without logging exception text or endpoint credentials.

**Non-Goals:**

- Pin inference to a digest or otherwise alter provider/model routing.
- Pull, refresh, or install a model during capture.
- Resolve immutable identities for cloud providers that the launcher cannot currently inspect.

## Decisions

1. **Read Ollama's model listing endpoint.** Query `GET /api/tags` on the configured Ollama service with a five-second timeout and match the selected tag exactly against each model's `name` or `model` field. The response's 64-character hexadecimal digest is the immutable identity. Do not send the request when the configured endpoint has user information, a query, a fragment, or a custom path. This is a GET-only metadata request; running `ollama pull` or invoking a provider inference endpoint was rejected because either would change availability or use prompt/provider behavior outside this finding.

2. **Use an additive nested JSON field.** Add `modelIdentity` to existing run-start JSON records with `schemaVersion`, `status`, `source`, `id`, and a bounded reason code when unresolved. Keep the existing top-level `model` tag. Status values are `resolved`, `unavailable`, and `not-exposed`; unresolved records use a null `id` rather than a fabricated digest. This leaves older JSONL records and readers that ignore unknown fields intact.

3. **Treat lookup as best-effort, logging as required.** A timeout, malformed response, missing tag/digest, or endpoint containing user information/query credentials produces an unavailable result and a safe warning; the workload continues with its existing selected tag. The raw URI, exception, prompt, and credentials are never copied into metadata. A failure to write the run-start record continues through the launcher's existing error path, so the workload does not start without its start metadata.

4. **Mark other providers without a request.** OpenAI, Anthropic, and Azure records use `not-exposed`; identity capture does not contact their APIs. This avoids adding paid or credentialed provider calls and preserves current routing.

## Risks / Trade-offs

- **The tag could change after startup lookup or before inference** → Record the lookup at run start and preserve both the tag and digest for later comparison; this change does not claim to pin the provider's inference artifact.
- **The Ollama metadata endpoint may be unavailable or require unsupported authentication** → Record `unavailable` with a safe reason code, warn with an actionable message, and continue the existing workload.
- **The response could contain malformed or unexpected data** → Accept only a 64-character hexadecimal digest for the exact selected tag and keep other cases explicitly unresolved.

## Migration Plan

No existing logs are rewritten. New run-start records add an optional, versioned `modelIdentity` object while retaining the existing `model` field. Existing log readers remain valid because the identity field is additive; rollback consists of removing the new field and lookup calls.

## Open Questions

None.
