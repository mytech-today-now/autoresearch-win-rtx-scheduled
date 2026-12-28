# Spec Delta

## Purpose

Defines bounded, recoverable aggregate launcher diagnostics while keeping the per-run log retention contract intact.

## ADDED Requirements

### Requirement: Aggregate diagnostics use bounded segments
The launcher SHALL keep the active aggregate JSONL segment within 10 MiB and retain no more than three rotated segments during normal operation.

#### Scenario: Aggregate segment reaches its size limit
- **WHEN** appending a record would exceed the active segment limit
- **THEN** the launcher atomically rotates the active segment, writes a continuation marker, and retains the newest aggregate records within the configured segment count

#### Scenario: An aggregate record exceeds the segment limit
- **WHEN** a single serialized record cannot fit in an empty active segment
- **THEN** the aggregate stream stores a bounded valid JSONL summary, while the full record remains available in the per-run log when one is active

### Requirement: Rotation preserves diagnostics on failure
The launcher SHALL coordinate aggregate writers and SHALL report rotation or retention failures without silently deleting the only available copy of existing diagnostics.

#### Scenario: Rotation handoff fails
- **WHEN** the launcher cannot complete an atomic rotation
- **THEN** it reports a safe actionable error, retains the prior aggregate data in the active file or a recoverable archive, and does not append the pending record to a partial segment

#### Scenario: Rotation retention completes
- **WHEN** the launcher rotates a segment and applies archive retention
- **THEN** the continuation record identifies the prior segment and a JSONL retention summary records the planned and completed archive outcomes

### Requirement: Aggregate rotation does not change per-run retention
Aggregate rotation SHALL leave per-run log timestamps, event ordering, diagnostic content, and hybrid age/count pruning unchanged.

#### Scenario: Per-run pruning runs after aggregate rotation
- **WHEN** per-run pruning evaluates successful and failed run logs
- **THEN** it applies the existing age/count policy and preserves the newest success and newest failure when available
