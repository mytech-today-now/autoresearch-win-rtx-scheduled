# Proposal

## Why

`pyproject.toml` declares Python 3.10 as the minimum, but Windows CI does not declare a Python version matrix. Its setup step selects 3.11 while the repository's `.python-version` selects 3.10 for uv, so the interpreter used by the locked test commands is implicit. CI should explicitly exercise both supported versions and provide clear evidence for the declared floor.

## What Changes

- Run the locked Windows unittest suites on Python 3.10 and 3.11.
- Make uv use the selected matrix interpreter for both locked dependency sync and test execution.
- Add a regression check that the Python minimum in `pyproject.toml` is covered by the Windows matrix and agrees with `uv.lock`.
- Preserve the locked dependency workflow, CUDA 12.8 Torch source, and existing 3.11 checks.

## Capabilities

### New Capabilities

None.

### Modified Capabilities

None. This is a CI and test-configuration change with no application behavior change; the change opts out of spec deltas with `skip_specs: true`.

## Impact

Affected files are `.github/workflows/windows-ci.yml` and a focused unittest regression check. `pyproject.toml` and `uv.lock` remain inputs to the check and are not changed. No runtime dependencies or CUDA configuration change.
