# Tasks

## 1. Build and present the prompt disclosure

- [x] 1.1 Refactor prompt preparation to return the unchanged `ai-powered` prompt plus its included file names and exact results excerpt; classify cloud, loopback Ollama, and non-loopback or unknown Ollama destinations; verify the summary matches synthetic captured payloads and scope wording with focused Pester tests.
- [x] 1.2 Add an accessible WPF preview and an interactive CLI preview for remote destinations, keeping credentials and full prompt text out of display and logs; verify keyboard/screen-reader labels, safe output, and local Ollama wording with focused tests.

## 2. Preserve state on cancellation and disclosure failure

- [x] 2.1 Make cancellation stop the iteration before training, commit, and result append while cleaning up its temporary worktree; verify the mock provider is not called and synthetic source/results remain byte-identical.
- [x] 2.2 Fail closed when disclosure cannot be prepared or presented, return a nonzero result with a safe actionable message, and verify no provider call or result append occurs.
- [x] 2.3 Add a synthetic privacy/security integration scenario to `scripts/test-autoresearch-acceptance.ps1` using a fake `ai-powered` CLI; verify only approved prompt inputs are captured and synthetic secrets/unrelated files are absent.

## 3. Run requested provider checks

- [x] 3.1 Run the focused provider mock tests and `npm run verify:ai-provider`; record only observed outcomes and confirm no live provider call occurred.
