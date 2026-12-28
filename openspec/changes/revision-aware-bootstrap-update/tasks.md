# Tasks

## 1. Revision-aware bootstrap

- [x] 1.1 Add the full-SHA `-BootstrapRevision` / `AUTORESEARCH_BOOTSTRAP_REVISION` input, fetch-only revision checks, no-checkout initial clone, fast-forward application, known-good ref, verified rollback, and safe actionable messages; verify by running the focused bootstrap Pester cases.
- [x] 1.2 Add disposable Git fixture regressions for a moved target, missing or wrong pin, wrong origin/branch, valid pin, no relaunch before provenance checks, child argument/exit-code forwarding, and failed-update recovery; verify the targeted Pester tests pass without network access.
- [x] 1.3 Update the launcher parameter help and README bootstrap instructions with how to inspect and provide the exact SHA; verify both document the parameter and environment policy input.

## 2. Acceptance coverage and integration checks

- [x] 2.1 Add a local bare-remote security acceptance scenario in `scripts/test-autoresearch-acceptance.ps1` that asserts an unapproved moved `main` does not launch and a failed approved update restores the prior commit; verify it runs only against disposable local repositories and a fake child.
- [x] 2.2 Run `npm run test:wrapper`, `npm run test:powershell`, `npm run test:acceptance`, and `openspec validate revision-aware-bootstrap-update --type change`; record each result and inspect final Git status to confirm no canonical install or unrelated user work was changed.
  - Results: `test:wrapper` passed; focused bootstrap Pester passed 12/12; `test:powershell` reported 134 passed, 51 failed, and 2 skipped; `test:acceptance` ran the local bootstrap scenario successfully, then its full Pester suite reported 133 passed, 52 failed, and 2 skipped; OpenSpec validation passed. Full-suite failures include unavailable `Get-FileHash` and PowerShell ACL cmdlets/modules, plus a JSON whitespace assertion. Fixtures used disposable temporary repositories and fake children; final Git status showed the repository's existing unrelated work still present.
