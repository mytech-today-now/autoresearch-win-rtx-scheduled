# Proposal

## Why

Reviewed AI-generated `train.py` currently runs with the launcher user's file and network access. Manual review and exact approval reduce risk but do not isolate the training process, so the launcher needs an operating-system boundary that limits what approved code can reach.

## What Changes

- Run every autoresearch-loop training child in a Windows AppContainer with no network capabilities and user-file access limited to its approved worktree plus explicitly required training runtime, data cache, and per-run outputs.
- Keep human review, the exact approval phrase, and the noninteractive and non-Interactive policy blocks. Refusal or unavailable isolation keeps the candidate worktree available and starts no training process.
- Give the child a sanitized environment without provider credentials or inherited user configuration, and ensure its descendant processes remain contained and are terminated with the iteration.
- Add regression coverage for approval/refusal, fail-closed isolation setup, worktree access, denied undeclared file and network access, and recovery. Update the user-facing launcher documentation.

## Capabilities

### New Capabilities

- `generated-training-isolation`: Least-privilege execution of autoresearch-loop training children while retaining review and recovery behavior.

### Modified Capabilities

None. The repository has no main OpenSpec capability inventory yet.

## Impact

The change affects `scripts/launch.ps1`, `tests/launch.Tests.ps1`, and the `-RunLoop` documentation in `README.md`. It uses Windows AppContainer process creation and temporary ACL grants without adding a package dependency. Interactive `-RunNow`, scheduled-task creation, and training code remain outside this change.
