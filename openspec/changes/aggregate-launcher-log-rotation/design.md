# Design

## Context

`Write-Json` serializes each launcher event once and appends it to the aggregate file before the active per-run file. Per-run pruning already records its plan and outcome in the aggregate stream. The new path must preserve that order and leave the existing per-run policy untouched.

## Goals / Non-Goals

**Goals:**
- Bound each aggregate segment at 10 MiB and normally retain the active segment plus three archives.
- Coordinate writers across processes and Windows sessions that share the same log path.
- Keep recent valid JSONL records, a continuation marker, and explicit retention outcomes.
- Fail closed when handoff or cleanup cannot be completed, retaining the source or a recoverable archive.

**Non-Goals:**
- Add public launcher parameters or configurable per-run retention.
- Rotate task-supervisor state or per-run logs.
- Change event timestamps, serialization order, or per-run hybrid pruning.

## Decisions

1. **Use a per-path named Windows mutex.** Normalize the aggregate path, hash it, and use the hash in a global mutex name. Hold it across size checks, append, handoff, and archive cleanup. This serializes cooperating GUI, CLI, and scheduled-task writers while keeping different log directories independent. If the lock cannot be obtained, report the failure and do not append.

2. **Rotate within the log directory.** Keep `autoresearch.jsonl` as the active file and name archives with a UTC timestamp plus a unique suffix. Prepare a continuation marker in a same-directory temporary file, atomically move the active file to its archive, then atomically move the marker file into the active path. If the second move fails, restore the archive to the active path when possible; if restoration also fails, retain the archive and report its recoverable state. Apply oldest-first retention only after the new active file exists.

3. **Record retention intent and outcome.** Put the previous segment name and planned retention actions in the continuation marker. After cleanup, append a JSONL summary with deleted and failed archive names. If cleanup leaves an archive over the normal count, do not perform another rotation until that excess can be cleaned; this prevents repeated failures from allowing unbounded growth.

4. **Bound oversized records and legacy files.** Before writing, use the exact UTF-8 byte count including the platform newline. If an event cannot fit in an empty segment, write a compact valid JSONL summary to the aggregate stream and retain the full event in the active per-run file. If a pre-existing active aggregate is already over the cap, stream its lines into a bounded tail, preserve the most recent error record or a compact error summary, prepend a continuation record, and atomically replace the oversized file before appending.

## Risks / Trade-offs

- A writer from an older launcher process does not use the new mutex. Same-directory moves will fail safely if its open handle blocks the move; no cross-version writer coordination is guaranteed.
- A filesystem that does not honor atomic same-directory rename semantics can weaken handoff guarantees. Keep temporary and archive files in the same directory and report move errors without deleting the source.
- If permissions or disk errors also prevent rollback, the old segment remains under its archive name. The error must identify the recovery state without including event contents or credentials.

## Migration Plan

The first new write checks and compacts an already oversized active aggregate before normal rotation. Archive naming is additive; existing per-run filenames and retention are not migrated. Rollback requires no external state change: stop the launcher and restore the most recent archived JSONL segment to `autoresearch.jsonl` if needed.
