# Design

## Context

`Show-LaunchGui` creates the WPF controls and wires provider, frequency, and policy events inline. Provider events rebuild the model list and toggle Azure fields and the Ollama endpoint. Frequency events rebuild the time choices and label. Policy events replace the visible summary. The existing layout smoke loads the XAML and checks static names, help text, tab indexes, bounds, and initial focus, but it does not drive those transitions.

The launcher supports Windows PowerShell 5.1 and PowerShell 7, so the change must use WPF and UI Automation APIs already available on those supported Windows runtimes. Existing dirty changes in `scripts/launch.ps1` include provider copy and a special logging-error dialog; preserve them.

## Goals / Non-Goals

**Goals:**

- Make provider-dependent values, schedule transitions, policy summaries, and validation errors discoverable to UIA clients.
- Keep focus on the user's selection when an update succeeds and move it to the first invalid field after a rejected submit.
- Keep the dialog open and preserve current values when validation or an unexpected GUI handler error occurs.
- Exercise the production state-update helpers from the existing Windows layout smoke without changing system accessibility settings.

**Non-Goals:**

- Redesign the window, add focusable controls, change existing automation names, keyboard actions, CLI behavior, or provider validation outside the GUI boundary.
- Claim manual screen-reader verification from source or automated UIA tests.

## Decisions

1. **Use UIA attached properties and live-region events on existing controls.** Add `ItemStatus` and, when the loaded WPF runtime exposes it, `LiveSetting` to provider choices and dependent controls, the frequency control, and the policy summary. Raise `LiveRegionChanged` after dependent state has been applied. This keeps automation names and the current layout intact without requiring a newer UI Automation property at parse time. A new visible status row was considered, but it would add a layout element and is not needed for UIA state or actionable errors.

2. **Expose validation on the invalid field and use the existing Windows dialog pattern.** For RunNow and RegisterRun only, check the selected provider's required model, API key, Ollama endpoint, Azure endpoint, and Azure deployment. Preflight, Register, Unregister, and Update keep their current validation flow. Put a safe corrective message in the invalid field's help and item status, send an assertive live-region event, show the same message in a standard message box, and focus the invalid field after the dialog closes. This gives visual and assistive-technology users an actionable message without moving or renaming form controls.

3. **Make state helpers directly testable and guard their inputs before mutation.** Provider, schedule, and policy update helpers will take the current control map and explicit state. Provider and schedule inputs are checked before clearing or rebuilding a collection. On unexpected GUI errors, log context and exception type only, show a safe retry message, and leave the dialog open. The API key and exception message are never included in these logs.

4. **Keep manual evidence separate.** The layout script will assert UIA properties, state changes, and focus behavior. A separate OpenSpec task remains open until a person records the actual screen reader, its version, the tested Windows version, and observed findings. An automated result does not satisfy that task.

## Risks / Trade-offs

- **[Risk] WPF live-region events may be handled differently by supported screen readers.** The automated test checks UIA properties and the event path, while a manual screen-reader pass remains required.
- **[Risk] A validation dialog can interrupt navigation.** Keep the message concise, associate it with the invalid field, and restore focus to that field after dismissing the dialog.
- **[Risk] WPF can fail while applying a collection update.** Validate provider and schedule inputs before mutation and retain a rollback path for model items and dependent control states.

## Migration Plan

No persisted data or configuration migration is needed. Deploy the script and smoke-test changes together. If the UIA event behavior causes a compatibility regression, revert the helper/event changes while retaining the existing launcher layout.
