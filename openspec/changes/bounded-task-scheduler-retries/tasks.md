# Tasks

## 1. Scheduler and supervisor behavior

- [x] 1.1 Disable Task Scheduler restart-on-failure in generated XML and add a code-to-terminal-reason mapping; verify Interactive, IdleOnly, and Unattended XML contain no restart setting and the child exit code remains unchanged.
- [x] 1.2 Record child attempt count, terminal class/reason, and zero scheduler retries in final task state and logs; verify success, nonzero exit, startup failure, and synthetic credential exclusion with mocked supervisor tests.
- [x] 1.3 Preserve bounded transient retry, idle-stop, and cancellation behavior with mocked loop tests; verify attempt counts, terminal reasons, failure threshold, and no redundant next iteration.

## 2. Documentation and system verification

- [x] 2.1 Document the exit-class policy and existing bounded backoff in README.md, and add a disposable-VM procedure for a controlled failure, XML count/interval readback, task-history inspection, export, and removal; verify the procedure uses a unique test task and no provider credentials.
- [x] 2.2 Run the focused mocked Pester tests and OpenSpec validation; report exact pass/fail counts.
- [ ] 2.3 In a disposable Windows VM, run one controlled failing child, assert the task does not restart and the exported XML has no restart interval/count, inspect task history, then export and remove only the test task; record the VM evidence.
