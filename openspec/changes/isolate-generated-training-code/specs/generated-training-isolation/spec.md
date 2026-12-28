# Spec Delta

## Purpose

Restricts autoresearch-loop training children to an approved worktree and declared runtime capabilities while preserving mandatory human review and recoverable experiment state.

## ADDED Requirements

### Requirement: Reviewed generated training code requires exact interactive approval
The launcher SHALL require an interactive review of the complete generated training file and the exact approval phrase before any model-generated training code starts.

#### Scenario: Candidate is approved
- **WHEN** an interactive user reviews the complete candidate and enters `RUN REVIEWED TRAIN.PY` exactly
- **THEN** the launcher may continue only by starting training inside the configured operating-system boundary

#### Scenario: Candidate is declined or review is unavailable
- **WHEN** the user declines, input is redirected, or scheduler policy is not `Interactive`
- **THEN** no generated training code starts and the candidate worktree remains available for review

### Requirement: Training children receive only declared capabilities
Every autoresearch-loop training child SHALL run with operating-system isolation, no network capability, a sanitized environment without provider credentials, and access limited to its iteration worktree and declared training runtime, cache, and output paths.

#### Scenario: Training uses declared capabilities
- **WHEN** an approved training child starts with isolation available
- **THEN** it can read the training runtime and dedicated data cache, write within its iteration worktree, and produce checkpoints that the trusted launcher can promote after the child exits

#### Scenario: Candidate attempts undeclared access
- **WHEN** training code attempts to read or write an unrelated user file or connect to a network endpoint
- **THEN** the operating system denies that access

### Requirement: Missing or failed isolation blocks execution and preserves recovery state
The launcher SHALL fail closed when isolation is missing, cannot be established, or cannot be safely cleaned up, and SHALL preserve the candidate worktree and source checkout state.

#### Scenario: Isolation setup fails
- **WHEN** AppContainer creation, access configuration, process creation, or setup rollback fails
- **THEN** no unrestricted fallback runs, the launcher returns a nonzero result with a safe actionable message, and the candidate worktree remains available

#### Scenario: Training process tree cannot be confirmed stopped
- **WHEN** the training child or a descendant cannot be confirmed stopped within the cleanup limit
- **THEN** the loop stops, retains the iteration worktree and checkpoint state, and starts no next iteration

### Requirement: NoAiEdit and training output recovery remain usable
The launcher SHALL continue to support `-NoAiEdit` and retain completed or partial training checkpoints at the existing recovery location without changing the training script contract.

#### Scenario: NoAiEdit training
- **WHEN** the loop runs with `-NoAiEdit`
- **THEN** it skips model editing and review but still runs training within the same isolation boundary

#### Scenario: Training exits or is stopped
- **WHEN** training produces checkpoints and exits, times out, or is stopped by the idle policy
- **THEN** the trusted launcher preserves those checkpoint files at the normal checkpoint location, unless a process remains uncontained, in which case the worktree is retained
