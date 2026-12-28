# Design

## Current source evidence

- `openspec/changes/autoresearch/tasks.md` contains 33 unchecked tasks, and `openspec list` reports the change at 0/33 tasks. `openspec status --change autoresearch` reports its four planning artifacts complete.
- `openspec/changes/autoresearch/proposal.md` and `refactor-autoresearch.md` describe an `autoresearch-karpathy` wrapper and task.
- `README.md` documents the current `autoresearch-win-rtx-scheduled` install root and `Autoresearch-Train` task. `scripts/launch.ps1` defines the same current task name and canonical repository path.
- `openspec/config.yaml` selects the `spec-driven` schema, and `openspec list --specs` found no canonical capability specifications.

These differences establish that the old change should not be reused for new work without review. They do not establish whether its owner wants it kept current or declared historical.

## Decisions

1. Add durable OpenSpec artifact-generation context to `openspec/config.yaml`. Point the local root `AGENTS.md` section to that context so the guidance has one authoritative source.
2. Keep lifecycle status and task-history edits behind the change owner's explicit decision. Do not archive the old change as part of this work.
3. Treat report generation and report review as read-only operations on work-item stores. A separately requested tracker update remains a distinct, intentional action.
4. Use a standalone PowerShell contract check so regression coverage needs no new package or runtime dependency.

## Verification

The regression check validates that `openspec/config.yaml` states the OpenSpec review gates, owner-confirmation boundary, report/tracker boundary, and source/acceptance requirement. It also checks that this issue-specific proposal contains current source evidence and acceptance criteria. Read-only OpenSpec status/list commands are run now as a baseline and must be run again after the owner decides the old change's status.

## Unresolved owner decision

The owner must choose whether the existing `autoresearch` change remains current or is recorded as historical. No status or task-history change is authorized before that answer.
