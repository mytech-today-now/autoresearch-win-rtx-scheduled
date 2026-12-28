# Tasks

## 1. Add and wire the compatibility regression

- [x] 1.1 Add a stdlib-only unittest that checks the manifest and lock lower bounds, the Windows CI matrix, locked uv commands, and the selected runtime; run it against the current workflow and confirm it fails because the matrix is missing (3 expected failures; the manifest/lock check passed).
- [x] 1.2 Add the focused Python 3.10 / 3.11 Windows matrix job and wire its version through setup-python, locked uv sync, and locked unittest execution; verify the regression test passes and the workflow YAML parses (focused checks pass on both versions; PyYAML parsed `windows-ci.yml`).

## 2. Verify both supported interpreters

- [x] 2.1 Use disposable Python 3.10 and 3.11 environments to run `uv sync --locked --no-install-project` and the locked unittest discovery command; verify the active interpreter and all required suite markers for each version (both locked syncs exited 0, reported the requested interpreter, installed `torch==2.9.1+cu128`, and emitted every required suite marker).
