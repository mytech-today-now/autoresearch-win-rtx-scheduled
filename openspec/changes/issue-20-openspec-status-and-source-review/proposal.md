# Proposal

## Why

The active `autoresearch` OpenSpec change has 33 unchecked tasks and planning artifacts dated May 2026, but its target contract does not match the current launcher documented in `README.md` and implemented in `scripts/launch.ps1`. Agents need to compare a finding with current source and get the change owner's decision before assigning current or historical status to that planning record.

## What Changes

- Add durable OpenSpec project context requiring inspection of configuration, active changes, planning artifacts, current source, and tests before reusing a change; link local agent guidance to that context.
- Require issue-specific OpenSpec work to cite current source and observable acceptance criteria, using a scoped change when no existing change matches.
- Require owner confirmation before changing an existing change's lifecycle status or task history, syncing its specifications, or archiving it.
- Keep report generation and review read-only with respect to Beads and OpenSpec work-item lifecycle operations.
- Add a focused regression check for the guidance and this issue's source evidence.
- Preserve `openspec/changes/autoresearch` and its task history. Its current or historical status remains undecided until its owner responds.

### Acceptance Criteria

- No current or historical status is recorded for the legacy `autoresearch` change without its owner's confirmation.
- After that confirmation, agents capture read-only `openspec status --change autoresearch` and `openspec list` results.
- Future issue-specific changes cite the current source paths they inspected and observable acceptance criteria.
- Report generation and review create, update, close, and archive no work items.
- The existing legacy OpenSpec planning artifacts and task history remain intact; only this scoped change, its guidance, and its regression check are edited.

## Capabilities

### New Capabilities

None.

### Modified Capabilities

None. This is agent guidance and regression coverage; it does not change application behavior or an existing capability requirement. `.openspec.yaml` opts out of specification deltas for this documentation-only change.

## Impact

The change affects `openspec/config.yaml`, local root `AGENTS.md`, this OpenSpec change, and a focused PowerShell regression script. It adds no runtime code or dependencies. The status of the older `autoresearch` change remains pending an owner decision.
