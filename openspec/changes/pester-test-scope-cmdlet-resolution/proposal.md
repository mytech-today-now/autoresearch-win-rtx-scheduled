# Proposal

## Why

The launch Pester suite can fail in Windows PowerShell 5.1 because its test-file scope does not resolve commands from the Utility and Security modules, even though they are present in a normal shell. This prevents the acceptance suite from reaching a complete result and leaves the Windows regression gate inconclusive.

## What Changes

- On Windows PowerShell 5.1, remove only the PowerShell Core versioned system module root from the runner's process-local `PSModulePath`; retain the Windows PowerShell module root used for scheduler compatibility. Then import the active shell's Utility and Security modules by their `$PSHOME` manifests after Pester loads. This exposes commands to Pester test-file helpers and keeps child processes on the correct module set.
- Add a focused regression that checks command resolution and exercises the fixture hash helper.
- Add a dedicated Pester runner that bootstraps only for the current user when needed and prints a full summary with a nonzero result on failure.
- Route both npm PowerShell tests and acceptance Pester through the dedicated runner.

## Capabilities

### New Capabilities

None.

### Modified Capabilities

None. This change adjusts test execution only and does not alter launcher behavior.

## Impact

Only the Pester test file, its runner and bootstrap documentation, the npm entry point, and the acceptance Pester invocation change. The project continues to use its pinned Pester 5.0.0 setup without installing or upgrading global modules.
