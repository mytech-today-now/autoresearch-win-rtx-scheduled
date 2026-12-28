# Spec Delta

## Purpose

The WPF launcher makes dependent provider, schedule, policy, and validation state understandable through UI Automation while preserving logical keyboard focus.

## ADDED Requirements

### Requirement: Provider-dependent state is announced
When the user changes providers, the launcher SHALL expose the selected provider and current dependent model, endpoint, and enabled states to UI Automation, and SHALL announce the update without changing the existing control names or moving focus from the provider choice.

#### Scenario: Azure provider selected
- **WHEN** the user selects Azure OpenAI
- **THEN** UI Automation can identify the provider, current model choices, and visible Azure endpoint and deployment fields, receives a state-change announcement, and keyboard focus remains on the selected provider choice.

#### Scenario: Ollama provider restored
- **WHEN** the user switches from a cloud provider to Ollama
- **THEN** UI Automation reports that the Ollama endpoint is enabled and Azure-only fields are unavailable, receives a state-change announcement, and focus remains on the provider choice.

### Requirement: Schedule changes expose the updated time selector
When the user changes schedule frequency, the launcher SHALL expose the new time selector meaning and choices to UI Automation and SHALL retain keyboard focus on the frequency control.

#### Scenario: Weekly schedule selected
- **WHEN** the user changes frequency to Weekly
- **THEN** the time label and status describe a weekday selection, the selector contains valid weekday choices, UI Automation receives a state-change announcement, and focus remains on the frequency control.

### Requirement: Policy changes expose the current policy details
When the user changes scheduler policy, the launcher SHALL expose and announce the matching policy summary while retaining keyboard focus on the selected policy control.

#### Scenario: Unattended policy selected
- **WHEN** the user selects Unattended
- **THEN** the visible and UI Automation policy summary describes Unattended behavior, UI Automation receives a state-change announcement, and focus remains on the selected policy control.

### Requirement: Provider validation errors are actionable and accessible
Before accepting a run action, the launcher SHALL identify missing values required by the selected provider, expose the error on the related control through UI Automation, present a safe corrective message, focus the first invalid control, and keep the dialog open. Other actions SHALL retain their existing validation flow.

#### Scenario: Cloud provider API key is missing
- **WHEN** the user submits OpenAI, Anthropic, or Azure OpenAI settings without an API key
- **THEN** the launcher identifies the API key control as invalid, announces an actionable correction without exposing credential contents, focuses that control, and keeps the dialog open.

#### Scenario: Azure endpoint is missing
- **WHEN** the user submits Azure OpenAI settings without an endpoint or deployment name
- **THEN** the launcher identifies the first missing Azure field as invalid, announces the required correction, focuses that field, and keeps the dialog open.

#### Scenario: Required provider values are corrected
- **WHEN** the user supplies all required values and submits again
- **THEN** the prior validation state is cleared and the dialog follows its existing success flow.

### Requirement: Unexpected GUI update errors preserve recoverable state
If a GUI state update fails unexpectedly, the launcher SHALL show or log a safe actionable message, keep the dialog available, and preserve the last working values.

#### Scenario: Provider state update fails
- **WHEN** a provider-state update encounters an unexpected error
- **THEN** the launcher reports a safe retry instruction, does not log credential values, and leaves the existing model and provider-dependent control state intact.
