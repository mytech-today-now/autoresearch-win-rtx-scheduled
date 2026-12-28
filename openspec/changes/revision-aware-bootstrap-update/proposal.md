# Proposal

## Why

The noncanonical launcher validates the canonical checkout's root, branch, and origin, but it still pulls the moving `origin/main` tip and relaunches it without a reviewed revision decision. A trusted remote can therefore change the code that bootstrap executes without an operator or policy identifying the exact commit.

## What Changes

- Require the operator or policy to provide the exact full commit SHA expected from `origin/main` before a canonical checkout can be updated or first checked out.
- Fetch and validate the target revision, existing repository identity checks, and fast-forward relationship before changing tracked files or relaunching.
- Retain the previous canonical commit in a local recovery ref and restore it if applying the reviewed update fails.
- Report safe actionable failures with the observed current and target SHAs, and keep non-secret argument forwarding intact.
- Add regression coverage using disposable local Git fixtures, including moving targets, invalid provenance, update failure, rollback, and relaunch ordering.

## Capabilities

### New Capabilities

- `launcher-bootstrap`: Require an exact reviewed revision for canonical self-bootstrap and preserve a recoverable known-good commit.

### Modified Capabilities

None.

## Impact

The change affects `scripts/launch.ps1`, its Pester and PowerShell acceptance fixtures, and the bootstrap quick-start guidance in `README.md`. It uses the installed Git CLI and introduces no dependencies. Tests use local repositories only and do not update the canonical install or execute remote code.
