# Design

## Context

See `proposal.md` for the motivation and `specs/launcher-bootstrap/spec.md` for the behavior contract. `scripts/launch.ps1` supports Windows PowerShell 5.1 and PowerShell 7, and its bootstrap already checks a clean canonical checkout, expected repository root, `main` branch, and exact `origin` before pulling and relaunching. Tests already use disposable PowerShell processes and Git repositories.

## Goals / Non-Goals

**Goals:**

- Make the exact commit SHA an explicit operator or policy input.
- Keep remote code out of the working tree until its SHA, repository identity, and fast-forward status pass.
- Preserve a full known-good commit ref before updating and verify restoration after failure.
- Keep CLI/GUI entry points, existing identity checks, and non-secret argument forwarding intact.
- Exercise update and rollback behavior with local-only Git fixtures and a fake child process.

**Non-Goals:**

- Add commit-signature verification or a new release service.
- Fetch from a real remote or update the user's canonical installation in tests.
- Change scheduler, provider, training, or unrelated launcher behavior.

## Decisions

1. **Require `-BootstrapRevision` or `AUTORESEARCH_BOOTSTRAP_REVISION`.** The value is a full 40- or 64-character hexadecimal object ID and must exactly match the fetched `origin/main` commit. An interactive approval prompt was rejected because it cannot provide a reproducible policy input for headless launches and would change GUI startup behavior. If no matching value is supplied, bootstrap reports the current and target SHA and stops before checkout, update, or relaunch.

2. **Fetch first, then apply the exact SHA.** Existing installations use `git fetch --no-tags --no-recurse-submodules origin main`, resolve `FETCH_HEAD`, and verify ancestry before `git merge --ff-only`. New installations clone `main` without checking out files and write a local Git config marker while the checkout awaits a reviewed pin. A missing or mismatched pin leaves the files out of the worktree; a later attempt may resume that clone only while the marker is present, the launcher is still absent, and status contains only the deletions caused by the no-checkout clone. After a matching pin and clean checkout are verified, the marker is removed. This retains fast-forward-only semantics and leaves unapproved target files outside the worktree.

3. **Keep one durable recovery ref.** Before an approved update, write the current full SHA to `refs/autoresearch/bootstrap/known-good`; on a first install, record the approved target there before checkout. If merge reports failure or post-update verification fails, reset tracked files to the saved SHA when a prior checkout exists, verify `HEAD`, retain the ref, and do not relaunch. If restoration itself fails, report the saved SHA and a manual recovery command. A later successful bootstrap may replace this single-level rollback point with its own prior revision.

4. **Use local Git as the integration boundary.** Regression fixtures create a bare local remote and disposable clones. A controlled Git wrapper can report an update failure after applying a local fast-forward, proving rollback and recovery without network access or executing candidate code. The relaunch boundary remains a fake child that records arguments and returns a chosen exit code.

## Risks / Trade-offs

- **A full SHA does not establish author identity or signature validity.** The security decision comes from the operator or configured policy selecting the expected SHA; signed-release verification remains out of scope.
- **A missing or stale pin stops bootstrap.** README guidance will show how to inspect and provide the exact target SHA before launching.
- **Filesystem failures can prevent rollback from restoring the worktree.** The saved Git ref remains available, and the error will include a safe manual reset command; no child will start.

## Migration Plan

1. Fetch `origin/main` in a reviewed local checkout, resolve the full target SHA, inspect that commit, and launch with `-BootstrapRevision <sha>` or set `AUTORESEARCH_BOOTSTRAP_REVISION` in the invoking policy environment.
2. If `origin/main` advances, review the new commit and supply its full SHA on the next bootstrap.
3. If an update fails, bootstrap restores the prior commit automatically; if restoration fails, use the reported `refs/autoresearch/bootstrap/known-good` target for manual recovery.

## Open Questions

None.
