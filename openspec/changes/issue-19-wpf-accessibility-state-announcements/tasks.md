# Tasks

## 1. Dynamic state announcements

- [x] 1.1 Add testable provider, schedule, and policy UIA state helpers and transition announcements; add regressions for provider-dependent model/field state and retained visible keyboard focus, then verify them with `scripts/test-launch-gui-layout.ps1` under PowerShell 7 and Windows PowerShell 5.1.

## 2. Validation and recoverable errors

- [x] 2.1 Add provider-specific required-field feedback, UIA error state, focus restoration, and safe unexpected-error handling; add regressions for missing and corrected values, recoverable failures, and credential-free logs, then verify them with `scripts/test-launch-gui-layout.ps1` under PowerShell 7 and Windows PowerShell 5.1.

## 3. Integration verification

- [x] 3.1 Run `scripts/test-launch-gui-layout.ps1` on Windows, run `openspec validate --strict issue-19-wpf-accessibility-state-announcements`, and record the exact results and limits here. Results (2026-12-28, Windows 11 Home 10.0.26300, build 26300): `powershell.exe -NoProfile -File .\scripts\test-launch-gui-layout.ps1` passed under Windows PowerShell 5.1.26100.10248; `pwsh -NoProfile -File .\scripts\test-launch-gui-layout.ps1` passed under PowerShell 7.6.11; `openspec validate --strict issue-19-wpf-accessibility-state-announcements` passed; `git diff --check -- scripts/launch.ps1 scripts/test-launch-gui-layout.ps1` passed with Git's notice that the test file's LF endings will be converted to CRLF on a future Git write. Limit: these automated WPF/UIA and focus checks do not establish manual screen-reader behavior. Task 4.1 remains open; no screen-reader tool/version or manual findings have been recorded.

## 4. Manual assistive technology evidence

- [ ] 4.1 Perform a manual screen-reader pass on a supported Windows version and record the screen-reader tool and version, Windows version, and observed announcements and focus behavior in `manual-screen-reader.md`; automated UIA results do not complete this task.
