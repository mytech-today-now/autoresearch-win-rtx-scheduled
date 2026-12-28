# Training workload coordination

## ADDED Requirements

### Requirement: Same-repository training workloads are exclusive

The launcher MUST allow at most one `RunNow` or `RunLoop` workload to execute for a repository at a time. A contending request MUST return a nonzero busy result before starting its trainer or changing run results and logs.

#### Scenario: RunNow requests a repository owned by RunLoop

- **WHEN** a `RunLoop` owns the repository coordination lock and `RunNow` is requested
- **THEN** `RunNow` reports a busy result and starts no trainer
- **AND** the active workload's results and logs remain unchanged by the rejected request

#### Scenario: RunLoop requests a repository owned by RunNow

- **WHEN** `RunNow` owns the repository coordination lock and `RunLoop` is requested
- **THEN** `RunLoop` reports a busy result and starts no trainer
- **AND** the active workload's results and logs remain unchanged by the rejected request

### Requirement: Busy results identify the lock owner

The launcher MUST record the owning process ID, process start identity, workload, and repository identity. A busy result MUST identify the requested workload and report the recorded owner workload, process ID, and start identity when that metadata is available.

#### Scenario: Another workload holds the lock

- **WHEN** a request cannot acquire the repository coordination lock
- **THEN** it exits with a nonzero busy status and reports the owner identity when available
- **AND** missing or unreadable owner metadata produces a safe generic busy message

### Requirement: Lock recovery does not steal active ownership

The launcher MUST NOT take a lock from a live owner based on timeout, age, or diagnostic metadata. It MUST recover an abandoned lock without waiting forever and MUST release only a lock owned by the current process.

#### Scenario: Owner process terminates while holding the lock

- **WHEN** the lock owner process terminates unexpectedly
- **THEN** a later workload can acquire the lock and report the stale owner identity when available

#### Scenario: Live owner exceeds an expected duration

- **WHEN** a process remains alive while owning the lock
- **THEN** another workload remains busy and does not take ownership based on elapsed time

#### Scenario: Workload exits with an error

- **WHEN** a workload exits or throws after acquiring the lock
- **THEN** its process releases its own lock during cleanup so a later workload can proceed

### Requirement: Repository locks are independent

The launcher MUST scope coordination identity to the canonical repository so unrelated repository roots can run concurrently.

#### Scenario: Workloads use separate repositories

- **WHEN** a workload owns one repository's lock and another workload targets a different repository root
- **THEN** the second workload can acquire its independent lock and run concurrently
