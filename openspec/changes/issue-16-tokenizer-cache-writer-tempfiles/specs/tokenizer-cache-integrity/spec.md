# Spec Delta

## Purpose

Defines safe cache updates when multiple preparation processes write tokenizer data to the same cache destination.

## ADDED Requirements

### Requirement: Concurrent cache writes preserve complete payloads
The cache writer MUST keep concurrent writes to one destination isolated so that a successful replacement publishes one complete JSON payload and a failing writer does not prevent another writer from completing.

#### Scenario: Two processes write the same cache destination
- **WHEN** two processes write distinct valid payloads to the same cache destination at the same time
- **THEN** the final cache contains one complete valid payload and neither process removes the other process's in-progress data

#### Scenario: One concurrent writer fails
- **WHEN** one process fails while another process is writing the same cache destination
- **THEN** the failing write reports a cache error, leaves the other write able to complete, and does not publish partial JSON

#### Scenario: Replacement fails for a destination with existing data
- **WHEN** replacing a cache destination fails
- **THEN** the previous destination contents remain intact and the failed write reports a cache error
