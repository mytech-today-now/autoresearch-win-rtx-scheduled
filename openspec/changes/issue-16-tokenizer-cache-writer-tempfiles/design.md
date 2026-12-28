# Design

## Context

`prepare._write_json_cache` serializes cache payloads before calling `os.replace`; its current fixed sibling name is shared by all writers. See [proposal.md](proposal.md) and [the tokenizer cache integrity spec](specs/tokenizer-cache-integrity/spec.md).

## Goals / Non-Goals

**Goals:**

- Give each writer exclusive ownership of a unique temporary file in the destination directory.
- Preserve atomic replacement and remove only the current writer's temporary file after any failure.
- Keep current cache data and error contracts.

**Non-Goals:**

- Change cache schemas, fingerprints, callers, or user cache files.
- Add locking, dependencies, retries, or broader cache refactoring.

## Decisions

- Use the standard-library `tempfile.NamedTemporaryFile` with `delete=False`, a destination-derived prefix, and the destination directory. Its exclusive creation prevents writers from sharing a name; placing the file beside the target keeps `os.replace` on the same filesystem.
- Flush and close the temporary file before `os.replace`. Keep its path local to the call and clear it after successful replacement. A `finally` cleanup removes only that path, including when serialization or replacement raises an unexpected exception. Continue wrapping `OSError` and `TypeError` in `TokenizerCacheError` as today.
- Use subprocess barriers and isolated temporary directories for concurrency tests. Fault injection will hold one writer's temporary file while the other fails, then verify the remaining writer can replace the destination.

## Risks / Trade-offs

- A process crash can leave its uniquely named temporary file behind. This is limited to an unpromoted sibling file; stale-file sweeping is outside this change.
- If the operating system refuses to remove a failed writer's temporary file, the existing cleanup helper's behavior remains authoritative; that cleanup error must not delete another writer's file.

## Migration Plan

No migration is required. Existing cache files and readers remain compatible.
