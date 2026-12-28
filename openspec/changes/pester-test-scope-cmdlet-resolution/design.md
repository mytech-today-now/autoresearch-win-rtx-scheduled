# Design

## Context

Pester 5.0.0 loads `tests/launch.Tests.ps1` into a test-file session state where normal module auto-loading did not reliably expose `Get-FileHash`, `Get-Acl`, and `Set-Acl` to fixture helpers in Windows PowerShell 5.1. A focused probe confirmed that runner-level global imports make those commands resolvable in both supported shells. A test-file `#Requires -Modules` directive triggers duplicate Security type data in the Pester 5.0.0 Windows PowerShell test runspace. Importing modules in the test file's `BeforeAll` passed the focused probe but caused unrelated suite cases to fail, so module loading stays in the dedicated runner. The npm/cmd launch path also places PowerShell 7's module directory on Windows PowerShell's `PSModulePath`, so the runner imports both inbox modules by manifests under the active `$PSHOME`.

## Goals / Non-Goals

**Goals:**

- Make the existing PowerShell Utility and Security exports visible while Pester discovers and runs the test file.
- Load the pinned Pester module, then expose Utility and Security commands to the Pester test scope without re-importing type data from the test file.
- Isolate acceptance Pester from modules loaded by earlier acceptance scenarios and propagate a trustworthy result.
- Keep the Pester 5.0.0 pin and both supported PowerShell engines.
- Assert command resolution and exercise the existing fixture hash helper.

**Non-Goals:**

- Change launcher code or runtime behavior.
- Change Pester versions, install modules globally, add dependencies, or skip assertions.
- Change the existing acceptance or CI workflow.

## Decisions

- Before bootstrapping Pester in Windows PowerShell 5.1, remove only PowerShell Core's versioned system module root from the runner process's `PSModulePath`; keep the Windows PowerShell module root, shared paths, and user module paths. PowerShell 7 retains the Windows PowerShell module root because scheduler compatibility tests use it. Pass the process-local environment to test child processes.
- Import the `Microsoft.PowerShell.Utility` and `Microsoft.PowerShell.Security` manifests under the active `$PSHOME\Modules` with `-Global` after importing Pester and before `Invoke-Pester`. This makes shell-matched command definitions available through the Pester test-file scope without `#Requires` type-data duplication, cross-version module resolution, or test-file setup side effects.
- Add one focused Pester test that resolves `Get-FileHash`, `Get-Acl`, and `Set-Acl` from test scope and uses `Get-AutoresearchFixtureHash` on a synthetic file. Existing ACL behavior tests continue to cover the launch helper mocks and denial paths.
- Add `scripts/test-autoresearch-powershell.ps1` as the suite runner. It bootstraps Pester 5.0.0 for CurrentUser when absent, imports Pester followed by Utility and Security, then invokes the test file. It reports engine/version, total/pass/fail/skip/not-run counts and failed test names; setup errors or missing results return nonzero.
- Route `npm run test:powershell` to the dedicated runner. Have `Test-LaunchPesterSuite` invoke it in a fresh `powershell` or `pwsh` process matching the acceptance host so earlier acceptance scenarios cannot affect its module/type data state.
- Keep the OpenSpec change spec-free because the change affects only test execution; `.openspec.yaml` sets `skip_specs: true`.

## Risks / Trade-offs

- The inbox Utility and Security manifests must be present in the active PowerShell installation; the runner reports a setup failure if either is unavailable.
- The child process depends on Pester 5.0.0 being available to that shell. The existing bootstrap and CI setup provide the pinned module without a global install.

## Migration Plan

No runtime migration is needed. Run the Pester suite independently under Windows PowerShell 5.1 and PowerShell 7, then run the acceptance and baseline scripts. Roll back by restoring the prior entry points and removing the dedicated runner and focused regression if they cause a compatibility issue.
