## 1. Inspect and scope

- [x] 1.1 Inspect OpenSpec configuration and active changes, then compare the `autoresearch` proposal and all 33 tasks with current source. Record the read-only baseline and the owner decision still needed.
- [x] 1.2 Search Beads for a matching Issue 20 record. `bd.exe prime` ran; ready/list/search returned no match. The create dry run was accepted, but actual creation failed because the Beads database lacks `issue_prefix`. Treat it as unconfigured and do not initialize or reconfigure it.

## 2. Guidance and regression coverage

- [x] 2.1 Add durable OpenSpec context requiring current-source and acceptance-criteria checks, matching change scope, owner confirmation before lifecycle changes, and read-only report work-item handling. Point local agent guidance to the shared context.
- [x] 2.2 Add and run a focused regression check for those guidance rules and the source evidence in this issue-specific proposal.
- [x] 2.3 Re-run read-only OpenSpec status/list and Beads list checks; inspect the final diff to confirm the old `autoresearch` planning artifacts were not changed.

## 3. Owner decision gate

- [ ] 3.1 Ask the change owner whether `autoresearch` remains current or should be recorded as historical. After confirmation, record only the confirmed decision and capture read-only `openspec status --change autoresearch` and `openspec list` results. Do not archive the change or alter its task history without separate authorization.
