# Design

## Context

See `proposal.md` for the motivation and `specs/launcher-credentials/spec.md` for the behavior contract. The launcher supports Windows PowerShell 5.1 and PowerShell 7. Its canonical bootstrap currently starts the child with `Start-Process`; the API key must not enter that argument list or any persistent storage.

## Goals / Non-Goals

**Goals:**

- Carry the key to the canonical child over a bounded, one-client local channel protected by the current Windows user's access control.
- Make all handoff creation, read, timeout, process-start, and cleanup failures fail closed with a safe actionable message.
- Keep the implementation self-contained and compatible with both supported PowerShell editions.

**Non-Goals:**

- Change how a caller initially supplies `-ApiKey`, how the GUI masks its entry, or how the selected provider consumes the key.
- Persist credentials, change task registration, or protect process memory from a fully privileged process running as the same user.

## Decisions

1. **Use a local named pipe for the transient handoff.** The server uses a cryptographically random name, accepts one client, and applies a DACL for the current Windows user only. Both supported PowerShell editions use an explicit `PipeSecurity` ACL through the ACL factory or compatible stream constructor available in that runtime. A child-specific process environment variable carries only the short-lived pipe locator; it is not added to the parent environment or process arguments, and the child clears it before provider startup. A pipe avoids writing the key to disk and adds no dependency. A credential-manager entry would add persistent state and cleanup complexity for a single bootstrap.

2. **Use a bounded length-prefixed UTF-8 payload and one connection deadline.** The receiver rejects empty or oversized payloads, reads exactly the announced byte count, and closes its client in `finally`. The sender clears its byte buffer, closes the server, and drops its local key reference after writing. The child must complete retrieval before continuing into provider setup. A connection timeout terminates the child before it can start a provider.

3. **Do not restore argument forwarding as a fallback.** If pipe support, ACL setup, connection, or payload transfer fails, the bootstrap returns nonzero and reports how to retry or check local pipe access. Existing non-secret arguments retain their order and values. Rollback keeps this fail-closed boundary.

## Risks / Trade-offs

- A process with sufficient same-user or administrator rights to inspect launcher memory may still observe the credential while it is in use. The handoff removes the key from process command-line metadata and limits the pipe to the current user; it does not create an isolation boundary against a fully privileged process in that account.
- If a caller starts PowerShell with `-ApiKey <value>`, that original parent command line contains the value before the launcher runs. This change removes the key from arguments created for canonical relaunch; it cannot erase the caller's already-started process command line. The masked GUI path does not put the entered key in process arguments.
- PowerShell process-environment handling and named-pipe ACL APIs differ between 5.1 and 7. Both runtime paths require regression coverage on Windows.
- A timeout may leave a child alive if process termination itself fails. The parent must attempt termination, wait for exit, report failure, and never continue provider startup in the child without a valid handoff.

## Migration Plan

No persisted data migration is needed. Deploy the helper and regression tests together. If secure handoff creation or retrieval fails, keep the prior task/config state, return a nonzero result, and ask the user to retry after restoring local named-pipe access. Never roll back to forwarding the key in process arguments.
