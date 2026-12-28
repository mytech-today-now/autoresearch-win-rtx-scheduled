# Proposal

## Why

The launcher updates provider-specific controls, schedule choices, and policy details, but its existing UIA smoke checks only static labels and initial focus. Keyboard and automation names alone do not tell assistive technology users when those dependent values change or which provider field needs correction.

## What Changes

- Expose provider, schedule, and policy transitions through UI Automation status and live-region events while retaining existing control names and focus order.
- Validate required values for the selected provider before accepting the dialog; expose actionable errors to UIA, show the same safe message to the user, and focus the first invalid field.
- Keep unexpected GUI update failures recoverable and log a safe actionable message without logging credential values.
- Add state-transition and focus regressions to the Windows launcher layout smoke. Track manual screen-reader evidence separately from automated checks.

## Capabilities

### New Capabilities

- `wpf-launcher-accessibility`: The WPF launcher exposes dynamic state, validation feedback, and logical focus to UI Automation and assistive technologies.

### Modified Capabilities

None.

## Impact

The change is limited to `scripts/launch.ps1`, `scripts/test-launch-gui-layout.ps1`, and this OpenSpec change. It adds no dependencies and does not alter the launcher window dimensions, action choices, keyboard order, existing automation names, CLI behavior, or supported Windows versions. Automated UIA evidence and any manual screen-reader findings remain distinct.
