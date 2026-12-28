# autoresearch

> AI-guided, single-GPU language-model training experiments for Windows desktop NVIDIA GPUs, with a PowerShell/WPF launcher and optional Windows Task Scheduler runs.

> This repository is a fork of [jsegov/autoresearch-win-rtx](https://github.com/jsegov/autoresearch-win-rtx) (Windows), which is itself a Windows fork of the original [karpathy/autoresearch](https://github.com/karpathy/autoresearch). On top of the Windows port, this fork adds a self-installing WPF GUI launcher (`scripts\launch.ps1`), Windows Task Scheduler integration, multi-provider AI routing via `ai-powered`, and tiered VRAM floors by architecture.

![teaser](progress.png)

This fork is for people experimenting with language-model training on a supported Windows desktop GPU. An AI coding agent proposes changes to `train.py`; each training run uses a fixed five-minute budget and is compared using `val_bpb`. The experiment instructions live in [`program.md`](program.md).

## Start here

- [Launch the Windows GUI](#quick-start-launchps1-gui-recommended-local-clone)
- [Set up a manual training run](#quick-start-powershell)
- [Check supported GPUs and VRAM tiers](#platform-support)
- [Review the experiment instructions](program.md)
- [Current version](VERSION.md) · [Change history](Changelog) · [Pinned versions](VERSIONS) · [IdleOnly verification status](docs/idle-policy-disposable-vm.md) · [Task Scheduler retry verification](docs/task-retry-disposable-vm.md)

## Fork scope

- Upstream source: [karpathy/autoresearch](https://github.com/karpathy/autoresearch) (original); [jsegov/autoresearch-win-rtx](https://github.com/jsegov/autoresearch-win-rtx) (direct Windows upstream).
- Primary objective: run natively on Windows with desktop consumer NVIDIA GPUs (Turing with >=8 GB VRAM, Ampere/Ada/Blackwell with >=10 GB VRAM), without unofficial Triton-on-Windows stacks.
- Scope of changes: compatibility and stability updates required for that target platform.
- The original Linux/H100-oriented path from upstream is removed in this fork and is not supported here.
- If you need the upstream Linux/H100 path, use [karpathy/autoresearch](https://github.com/karpathy/autoresearch).
- Recent changes are listed in [Changelog](Changelog); pinned tool versions and minimums are listed in [VERSIONS](VERSIONS).

Version `0.2.0` groups the launcher and training-safety updates: exact-revision bootstrap, reviewed and isolated experiment runs, cloud-provider context previews, transactional scheduled-task updates, per-user cloud credentials, bounded retry handling, and safer run metadata and logs. The Changelog identifies the remaining disposable-VM and manual accessibility checks.

## Quick Start: `launch.ps1` GUI (recommended local clone)

Clone the repo locally, inspect `scripts\launch.ps1`, and review the full commit SHA that bootstrap is allowed to check out or update. The launcher compares that pin with the fetched `origin/main` target and stops before checkout or relaunch if they differ. For a repeatable policy value, set `AUTORESEARCH_BOOTSTRAP_REVISION` to the reviewed SHA; otherwise pass `-BootstrapRevision <sha>`. Any extra CLI arguments are forwarded verbatim to the launched script; pass `-NoGui` with explicit action switches for CLI-only use, and add `-SchedulerPolicy Unattended` when you want the registered task to run without an active desktop session (see [How `launch.ps1` Works](#how-launchps1-works)).

**Requirements:** Windows, a supported desktop NVIDIA GPU (see [the GPU matrix](#platform-support)), and Windows PowerShell 5.1 or PowerShell 7+. The first preflight needs internet access to install missing tools and, when using Ollama, download the selected model. Manual training setup requires Python 3.10+ and [uv](https://docs.astral.sh/uv/).

- **Local clone and launch:**

  ```powershell
  git clone https://github.com/mytech-today-now/autoresearch-win-rtx-scheduled.git
  cd autoresearch-win-rtx-scheduled
  git fetch origin main
  $bootstrapRevision = git rev-parse --verify 'FETCH_HEAD^{commit}'
  git show --format=fuller --stat $bootstrapRevision
  git diff HEAD $bootstrapRevision
  powershell -NoProfile -ExecutionPolicy Bypass -File .\scripts\launch.ps1 -BootstrapRevision $bootstrapRevision
  ```

See [How `launch.ps1` Works](#how-launchps1-works) for behavior details and [AI-Powered Features](#ai-powered-features) for provider/model configuration.

`launch.ps1` supports Windows PowerShell 5.1 and PowerShell 7+. Use `powershell.exe` for Windows PowerShell 5.1 or `pwsh.exe` for PowerShell 7+. Scheduled-task planning prefers `pwsh.exe` and falls back to an existing `powershell.exe` when PowerShell 7 is not installed. The selected executable is included in the task plan and registration log. If neither executable is available, registration reports how to install or expose a supported runtime before it changes an existing task.

## How `launch.ps1` Works

- **Self-installing from a local launch.** On every invocation, `launch.ps1` checks whether it is running from the canonical install path `%HOMEDRIVE%\myTech.Today\autoresearch-win-rtx-scheduled\scripts\launch.ps1`. If not, it ensures `git` is on PATH (installing via `winget install --id Git.Git` if missing), clones without checking out files or fetches updates in the canonical path, then verifies the Git root, requires the `main` branch, and requires exactly one matching `origin` URL. It fetches `origin/main` and requires `-BootstrapRevision` or `AUTORESEARCH_BOOTSTRAP_REVISION` to match the exact full target SHA. Existing checkouts save their prior commit at `refs/autoresearch/bootstrap/known-good`, update only by fast-forward, and attempt rollback if applying or verifying the target fails. Missing or mismatched pins, identity failures, non-fast-forward updates, and rollback failures stop before relaunch. Review the local launcher and target commit before providing the pin.
- **Interactive WPF GUI (default).** With no action switch and without `-NoGui`, a WPF launcher window appears with radio buttons for the action (Preflight only, Run training now, Register scheduled task, Register task and run now, Unregister scheduled task, Update toolchain), an [AI Provider](#ai-powered-features) group (Ollama, OpenAI, Anthropic, Azure OpenAI) and a dependent model dropdown, an editable Ollama-host combo (enabled only for Ollama), a scheduler policy group with explicit interactive / idle-only / unattended choices, Azure endpoint/deployment fields (shown only for Azure), schedule frequency/time dropdowns (Weekly switches the time dropdown to weekday names), a masked `PasswordBox` for API keys, an "Enable Task Scheduler history" checkbox, and **OK / Cancel / Save as Defaults** buttons. Save-as-Defaults persists the documented non-secret fields to `%LOCALAPPDATA%\myTech.Today\autoresearch-win-rtx-scheduled\launch.json`. The file is human-readable JSON in the current user's local application-data directory, not an encrypted secret store; both the GUI and `-NoGui` CLI read it so the two surfaces behave identically (explicit CLI parameters always override stored values). A legacy `scripts\launch.json` beside the canonical launcher is read for compatibility but is never written by the current launcher.
- **Headless / preflight modes.** Pass `-NoGui` with explicit action switches (`-RunNow`, `-RunLoop`, `-RegisterTask`, `-Unregister`, `-Update`) plus provider/model/schedule/policy parameters to run from the CLI without the WPF window. `-NoGui` with **no** action switch performs preflight only (verify tools, install if missing, ensure `.venv` via `uv sync`, start Ollama and pull the model when Ollama is selected), prints next-step hints, and exits 0. `-RegisterTask` and `-RunNow` can be combined to both schedule and run immediately. `-Unregister` removes the task and exits before preflight. The scheduled task now invokes the script in `-NoGui -TaskSupervisor` form; that supervisor launches the hidden `-RunLoop` child, records the child PID, redacted command line, attempt count, terminal class/reason, and exit code in `%HOMEDRIVE%\myTech.Today\logs\autoresearch-task-launch.json`, and exits with the child code. `-SchedulerPolicy Unattended` uses S4U logon so the task can run without an active desktop session. `-SchedulerPolicy IdleOnly` waits up to 1 hour for 5 minutes of idle time to start, then checks idle state before each iteration and while training; activity or unavailable idle state stops the loop.
- **Isolated `-RunLoop` experiments.** The loop requires a clean source checkout with no staged, unstaged, or untracked changes, then takes a repository-scoped lock before initialization. `-RunNow` and `-RunLoop` share this lock, so workloads for one repository cannot train concurrently. A competing workload exits with code 2 before starting its trainer or modifying run results; its busy message names the requested action and recorded owner when available. Different repository roots use independent locks. The loop creates one `autoresearch/experiment-*` branch and uses a fresh temporary worktree under `worktrees/` for each iteration. Only `train.py` is staged and committed in that worktree. Improvements stay on the experiment branch; non-improving iterations remove their worktree and rewind only that branch. The source checkout branch, index, and tracked files remain unchanged. The loop writes score history to the source checkout's ignored `results.tsv`; other ignored files are left alone. On timeout, it verifies the training process tree is stopped before recording a result; if cleanup cannot be verified, it stops the loop with a distinct exit code and retains that iteration worktree. Each training child runs in a temporary Windows AppContainer with no network capability and a curated environment. It can modify its iteration worktree and the dedicated `%LOCALAPPDATA%\autoresearch` data cache, and read the project's `.venv` and its Python runtime. Run the trusted `python prepare.py` setup before `-RunLoop` so the dataset and tokenizer data are already cached; training runs offline and does not fetch them. Checkpoints are staged in the worktree and promoted into `artifacts\checkpoints` after the child exits. If isolation setup or cleanup fails, the loop stops without an unrestricted fallback and keeps the candidate worktree for recovery.
- **Review before running model-generated code.** AI-edited `train.py` can run only with `-SchedulerPolicy Interactive` from an interactive console. Review the complete candidate file and enter `RUN REVIEWED TRAIN.PY` exactly to approve it. If review is unavailable or declined, training does not run and the candidate worktree stays available for review. Use `-NoAiEdit` when a loop should run without model edits. The launcher exposes only the selected provider credential while `ai-powered` runs, then clears provider key variables before starting training. Review remains mandatory for edited candidates even though the AppContainer limits the training child's file and network access.
- **`-Update` action.** Runs compatibility-checked updates in place: `uv self update` stays on the current minor line, `winget upgrade --id Ollama.Ollama --version <compatible patch>` stays on the current Ollama line when the provider is Ollama, and `npm install -g ai-powered@<package-lock pin>` installs the pinned CLI version. The launcher refreshes the session `PATH`, runs a smoke check after each step, rolls back a failed step before continuing, then restarts the Ollama daemon and re-pulls `-Model` when Ollama is selected. Combinable with `-RegisterTask` and/or `-RunNow`.
- **Aggregate and per-run logs.** The aggregate `%HOMEDRIVE%\myTech.Today\logs\autoresearch.jsonl` keeps a 10 MiB active segment and up to three rotated `autoresearch-archive-*.jsonl` segments (40 MiB total during normal retention). Writers coordinate before same-directory atomic rotation; each new segment starts with a continuation marker and a JSONL record reports archive retention outcomes. Oversized aggregate events are summarized there and remain complete in the active per-run log. Each Python run writes to `%HOMEDRIVE%\myTech.Today\logs\autoresearch-run-<yyyyMMdd-HHmmss>.jsonl` (local time). Per-run retention is hybrid: keep anything newer than 14 days, keep up to 25 older `autoresearch-run-*.jsonl` files, and always preserve the most recent successful run plus the most recent failure when available. Before deleting eligible files, the aggregate log receives a pruning plan; a completion record with actual delete results is appended afterward. Both surfaces capture timestamped `info`/`warn`/`error`/`stdout`/`stderr` JSON lines (UTC `ts`).
- **Scheduled task is a first-class object.** The task is registered via `Register-ScheduledTask` into the visible `\myTech.Today\` folder as `Autoresearch-Train`, with `-SchedulerPolicy` controlling whether the principal is interactive, idle-only, or unattended. `Interactive` and `IdleOnly` use `InteractiveToken`, while `Unattended` uses `S4U`; `IdleOnly` keeps the launcher-enforced 5-minute idle gate with a 1-hour wait window and skips with a log message if the window expires or Windows idle state cannot be validated. The task uses only GUI-roundtrippable `New-ScheduledTaskSettingsSet` options: `-StartWhenAvailable`, `-AllowStartIfOnBatteries`, `-DontStopIfGoingOnBatteries`, and `-MultipleInstances IgnoreNew`. Task Scheduler ` is omitted, so a completed supervisor is never relaunched. Transient iteration errors retry only inside `-RunLoop` using `-MaxConsecutiveIterationFailures` (default 5) and the existing 5/10/20/40/60-second backoff capped at 60 seconds; success, idle or cancellation stops, lock-busy exits, terminal failures, and unexpected exits have no scheduler-level retries. Supervisor state records the child attempt count and credential-free terminal class/reason while preserving the child exit code. `-ScheduleTime` is polymorphic: in `Hourly` mode it is a minute-of-hour offset (`':00'`..`':50'` in 10-minute steps, default `':00'`); in `Daily` mode it is a local 24-hour time-of-day (`'00:00'`..`'23:45'` in 15-minute steps, default `'18:00'`); in `Weekly` mode it is a weekday name (`'Sunday'`..`'Saturday'`, default `'Sunday'`) and the trigger fires that day at 03:00 local. The GUI repurposes the time dropdown and its label to match. The task is not hidden, is fully editable in `taskschd.msc` (no greyed-out controls), and the trigger/action/principal reflect the GUI/CLI selections. Task history is enabled by default via `wevtutil set-log Microsoft-Windows-TaskScheduler/Operational /enabled:true` (requires elevation; a warning is logged if elevation is unavailable).

### `launch.ps1` parameter reference

| Parameter | Type / values | Default | Purpose |
| --- | --- | --- | --- |
| `-Provider` | `ollama` \| `openai` \| `anthropic` \| `azure` | `ollama` | Selects the AI backend; exported as `AI_PROVIDER` (`ollama` maps to `custom` for `ai-powered`). |
| `-Model` | string | `qwen2.5-coder:latest` | Model tag/name; exported as `AI_POWERED_MODEL` and `AI_MODEL`. |
| `-OllamaHost` | URL | `http://127.0.0.1:11434` | Ollama daemon base URL; exported as `OLLAMA_HOST`. |
| `-ApiKey` | string | _(empty)_ | Provider key for an immediate run; mapped to `OPENAI_API_KEY`, `ANTHROPIC_API_KEY`, or `AZURE_OPENAI_API_KEY`. Never persisted and does not provision scheduled runs. |
| `-AzureEndpoint` / `-AzureDeployment` | string | _(empty)_ | Azure-only; exported as `AZURE_OPENAI_ENDPOINT` / `AZURE_OPENAI_DEPLOYMENT`. |
| `-RepoRoot` | path | parent of `scripts\` | Repo containing `train.py`; `.venv` is auto-created via `uv sync` if missing. |
| `-LogDir` | path | `%HOMEDRIVE%\myTech.Today\logs` | Destination for the bounded aggregate JSONL segments and per-run JSONL logs. Per-run hybrid pruning is controlled by `-LogRetentionDays` and `-LogRetentionCount`. |
| `-LogRetentionDays` | number | `14` | Keeps recent per-run logs for this many days before count-based rotation applies. |
| `-LogRetentionCount` | number | `25` | Keeps this many older per-run logs, while always preserving the latest success and latest failure. |
| `-ScheduleFrequency` | `Hourly` \| `Daily` \| `Weekly` | `Daily` | Trigger cadence for `-RegisterTask`. |
| `-ScheduleTime` | depends on `-ScheduleFrequency` (see [Scheduling](#scheduling)) | frequency-specific (`':00'` / `'18:00'` / `'Sunday'`) | Polymorphic schedule slot; validated against the active frequency at runtime. |
| `-SchedulerPolicy` | `Interactive` \| `IdleOnly` \| `Unattended` | `IdleOnly` | Chooses the task logon mode and idle behavior. |
| `-RegisterTask` / `-RunNow` / `-Unregister` / `-Update` | switch | off | Action selectors; see above. |
| `-NoGui` | switch | off | Skip the WPF launcher (required for unattended/scheduled use). |
| `-BootstrapRevision` | 40- or 64-character full commit SHA | `AUTORESEARCH_BOOTSTRAP_REVISION` or empty | Pin the exact fetched `origin/main` revision before canonical checkout, update, or relaunch. |

### Scheduling

The meaning, allowed value set, and default of `-ScheduleTime` change with `-ScheduleFrequency`. The GUI's time dropdown and its label re-bind whenever the frequency selector changes; invalid CLI values raise an error listing the allowed set.

| Frequency | `-ScheduleTime` meaning | Allowed values | Default |
| --- | --- | --- | --- |
| `Hourly` | Minute-of-the-hour offset | `':00'`, `':10'`, `':20'`, `':30'`, `':40'`, `':50'` (10-minute steps) | `':00'` |
| `Daily`  | Local 24-hour time-of-day | `'00:00'`, `'00:15'`, `'00:30'`, ... `'23:45'` (15-minute steps; 96 values) | `'18:00'` |
| `Weekly` | Weekday name | `'Sunday'`, `'Monday'`, `'Tuesday'`, `'Wednesday'`, `'Thursday'`, `'Friday'`, `'Saturday'` | `'Sunday'` |

CLI examples:

```powershell
pwsh -File .\scripts\launch.ps1 -NoGui -RegisterTask -ScheduleFrequency Hourly -ScheduleTime ':30'
pwsh -File .\scripts\launch.ps1 -NoGui -RegisterTask -ScheduleFrequency Daily  -ScheduleTime '18:00'
pwsh -File .\scripts\launch.ps1 -NoGui -RegisterTask -ScheduleFrequency Weekly -ScheduleTime 'Wednesday' -SchedulerPolicy Unattended
```

### Scheduler policy

| Policy | Logon mode | Idle behavior | Best for |
| --- | --- | --- | --- |
| `Interactive` | `InteractiveToken` | No idle wait window | Attended runs where a signed-in session is required but idle is not. |
| `IdleOnly` | `InteractiveToken` | Requires 5 minutes idle to start, then rechecks before each iteration and during training. Activity or unavailable idle state stops the loop; process-tree cleanup has a 15 second grace period and an unverified cleanup stops with exit code 3. | Attended workstation runs that should stop when the user returns. |
| `Unattended` | `S4U` | No idle wait window | True overnight / headless use without an active desktop session. |

## AI-Powered Features

### IdleOnly behavior

`IdleOnly` is a continuous-idle policy. The launcher first waits up to 1 hour for 5 minutes of idle time, then checks again before every iteration and every second while training is active. If activity resumes or Windows idle state becomes unavailable, the launcher starts no next iteration and attempts to terminate the current process tree within 15 seconds. If cleanup cannot be verified, the loop stops with exit code 3 and retains the worktree. It does not append a result for the interrupted iteration, and it leaves checkpoint files available for recovery.

The task XML sets `RunOnlyIfIdle=true` and explicitly sets `StopOnIdleEnd=true`, requesting Task Scheduler to stop the task when idle ends. The launcher also checks activity and attempts bounded process-tree cleanup. Whether Task Scheduler allows that cleanup to complete for supervisor descendants remains unverified; see [the disposable VM check](docs/idle-policy-disposable-vm.md).

The repository routes all AI orchestration through the [`ai-powered`](https://www.npmjs.com/package/ai-powered) npm CLI (pinned in `package.json` and configured by `ai-powered.json` at the repo root). `train.py` is launched as `uv run train.py` so the model mediates orchestration via `ai-powered`'s SDK bindings.

Supported providers and the GUI/CLI surface:

| Provider | `-Provider` value | GUI model defaults | Required credentials |
| --- | --- | --- | --- |
| Ollama (local) | `ollama` | `qwen2.5-coder:latest`, `qwen2.5-coder:7b`, `qwen2.5-coder:3b`, `llama3.1:8b`, `llama3.2:3b` | none (uses `-OllamaHost`, default `http://127.0.0.1:11434`) |
| OpenAI | `openai` | `gpt-4o`, `gpt-4o-mini`, `gpt-4-turbo`, `o1`, `o1-mini` | `OPENAI_API_KEY` (set from `-ApiKey` or GUI `PasswordBox`) |
| Anthropic | `anthropic` | `claude-3-5-sonnet-latest`, `claude-3-5-haiku-latest`, `claude-3-opus-latest` | `ANTHROPIC_API_KEY` |
| Azure OpenAI | `azure` | `gpt-4o`, `gpt-4o-mini`, `gpt-4-turbo` | `AZURE_OPENAI_API_KEY`, plus `-AzureEndpoint` / `-AzureDeployment` |

The selected provider/model is exported to the child process as `AI_PROVIDER`, `AI_POWERED_MODEL`, and `AI_MODEL`. For Ollama, `OLLAMA_HOST` is also exported and the script will install/start the local `ollama` daemon and `ollama pull` the requested model during preflight. For non-Ollama providers the Ollama preflight steps are skipped.

### Launcher defaults and access model

The defaults file is intentionally human-readable and stores only the operational selections needed to make the GUI and `-NoGui` CLI round-trip consistently: `Provider`, `Model`, `OllamaHost`, `AzureEndpoint`, `AzureDeployment`, `LogDir`, `ScheduleFrequency`, `ScheduleTime`, and `SchedulerPolicy`. It is written under the current user's `%LOCALAPPDATA%` rather than beside the shared canonical launcher, so the file follows the user's local application-data permissions. It is still not encrypted and may be readable by local administrators or system backup tooling; treat it as operational metadata, not a secret store. `ApiKey`, GUI action state, and task-history checkbox state are never persisted. Supply the API key via the masked GUI field or the `-ApiKey` parameter for an immediate run. Scheduled cloud runs use a persistent, per-user Windows Credential Manager entry as described below. A legacy `scripts\launch.json` is read but never written, allowing existing settings to continue working after the per-user location change.

### Scheduled cloud-provider credentials

Before registering an OpenAI, Anthropic, or Azure scheduled task, provision a generic credential in **Control Panel > Credential Manager > Windows Credentials > Add a generic credential**. Use the target for the selected provider and set the username to the SID of the Windows account that will own the task. Run `whoami /user` to find that SID. Enter the API key only in Credential Manager's password field and save the entry with persistent local-machine or enterprise scope.

| Provider | Credential Manager target |
| --- | --- |
| OpenAI | `myTech.Today/autoresearch-win-rtx-scheduled/openai` |
| Anthropic | `myTech.Today/autoresearch-win-rtx-scheduled/anthropic` |
| Azure OpenAI | `myTech.Today/autoresearch-win-rtx-scheduled/azure` |

Register the task under that same Windows account and choose **Interactive** or **IdleOnly**. The launcher checks the provider target, SID, and persistent scope before it replaces or registers a task. If the credential is missing or mismatched, it prints these setup steps and leaves any existing task in place. The GUI key is memory-only and cannot be used by a later scheduled run. Scheduled execution reads the credential for the task's Windows principal and transfers it to the workload through a short-lived protected pipe; the key is not written to task XML, defaults, process arguments, or logs. The **Unattended** S4U policy is not supported for cloud providers because S4U has no network access; Ollama scheduling remains unchanged.

## How it works

The repo is deliberately kept small and only really has three files that matter:

- **`prepare.py`** — fixed constants, one-time data prep (downloads TinyStories data, trains a BPE tokenizer), and runtime utilities (dataloader, evaluation).
- **`train.py`** — the single file the agent edits. Contains the full GPT model, optimizer (Muon + AdamW), and training loop. Everything is fair game: architecture, hyperparameters, optimizer, batch size, etc. **This file is edited and iterated on by the agent**.
- **Resumable checkpoints.** Each run writes to its own artifact directory under `artifacts/checkpoints/run-<id>/`, with `checkpoint.pt` for model/optimizer/step state and `metadata.json` for run metadata. To resume a compatible run, pass `--resume-from` with either the run directory or the checkpoint file, for example `uv run train.py --resume-from artifacts/checkpoints/run-20260907-123456-12345-abcd1234`. Resume validation includes the dataset SHA-256 and tokenizer fingerprint as well as model and optimizer settings; older checkpoints without dataset/tokenizer identity metadata require a cold start. Fresh runs always get a new run directory, so concurrent runs do not overwrite one another. Every launcher-started `train.py` invocation, including scheduled runs and `-RunLoop` iterations, starts cold and creates a new run directory; the launcher does not select a checkpoint automatically. After interruption, an operator must choose a compatible checkpoint and pass it explicitly with `--resume-from`. Periodic checkpoint saves are checked after training steps once 60 seconds have elapsed, so an abrupt interruption can lose updates since the last completed save, nominally up to one interval plus the next training-step duration.
- **Checkpoint retention.** The launcher applies a 5-run cap and 30-day age limit to completed runs whose resume-compatibility signature matches the newest successful run; a run is removed when it exceeds either limit. The newest successful checkpoint is always kept. Active, interrupted, malformed, unsupported-format, incomplete-signature, or incompatible runs are left in place for recovery. To pin a completed run for manual recovery, create a `recovery-needed` file inside its run directory. Preview cleanup with `uv run train.py --cleanup-checkpoints --dry-run`; apply it with `uv run train.py --cleanup-checkpoints`. Cleanup can also be scoped with `--checkpoint-root`, and the count and age limits can be changed with `--checkpoint-retention-count` and `--checkpoint-retention-days`.
- **Optimizer invariant enforcement.** `train.py` raises `OptimizerSetupError` if optimizer parameter grouping ever drifts from the model's parameter set, so the consistency check still fires under `python -O`.
- **`program.md`** — baseline instructions for one agent. Point your agent here and let it go. **This file is edited and iterated on by the human**.

By design, training runs for a **fixed 5-minute time budget** (wall clock, excluding startup/compilation), regardless of the details of your compute. The metric is **val_bpb** (validation bits per byte) — lower is better, and vocab-size-independent so architectural changes are fairly compared.

If you are new to neural networks, this ["Dummy's Guide"](https://x.com/hooeem/status/2030720614752039185) looks pretty good for a lot more context.

## Quick start (PowerShell)

**Requirements:** A single NVIDIA GPU, Python 3.10+, [uv](https://docs.astral.sh/uv/).

- Single runtime path uses PyTorch SDPA attention and eager execution (no FA3/`torch.compile` fast path).
- Native Windows support targets desktop consumer GPUs with a tiered VRAM policy (Turing >=8 GB, Ampere/Ada/Blackwell >=10 GB), official PyTorch CUDA wheels, and SDPA attention.
- Default dataset is now TinyStories GPT-4 clean for practical consumer-GPU setup.

```powershell

# 1. Install uv project manager (if you don't already have it)
winget install --id=astral-sh.uv -e

# 2. Install dependencies
uv sync

# 3. Download data and train tokenizer (one-time)
#    Default dataset: TinyStories GPT-4 clean
uv run prepare.py

# 4. Manually run a single training experiment (~5 min)
uv run train.py
```

Quick validation run (recommended after setup):

```powershell
uv run train.py --smoke-test
```

## PowerShell test bootstrap

`scripts/test-autoresearch-powershell.ps1` bootstraps Pester 5.0.0 for the
current user when it is missing, imports the inbox Utility and Security
modules from the selected shell's `$PSHOME`, and runs the suite in that shell. If
you want to provision the dependency ahead of time, use the repo-owned setup
script from the same shell family you plan to use for the tests:

```powershell
# Windows PowerShell 5.1
powershell -NoProfile -ExecutionPolicy Bypass -File scripts/install-pester.ps1

# PowerShell 7+
pwsh -NoProfile -ExecutionPolicy Bypass -File scripts/install-pester.ps1
```

Run the suite with the same host:

```powershell
powershell -NoProfile -ExecutionPolicy Bypass -File scripts/test-autoresearch-powershell.ps1
pwsh -NoProfile -ExecutionPolicy Bypass -File scripts/test-autoresearch-powershell.ps1
```

You can also run the same suite through npm with `npm run test:powershell`,
or include it in the standard aggregated check with `npm test`.
The aggregated command first checks that local script references in `package.json`
and Windows CI resolve from a clean Git archive.

If the pinned module is missing, the runner prints the required version and the
exact install command. A completed run prints the PowerShell engine, Pester
version, test counts, and failed test names.

If the above commands all work ok, your setup is working and you can go into autonomous research mode.

## Running the agent

Simply spin up your Claude/Codex or whatever you want in this repo (and disable all permissions), then you can prompt something like:

```
Hi have a look at program.md and let's kick off a new experiment! let's do the setup first.
```

The `program.md` file is essentially a super lightweight "skill".

## Project structure

```
prepare.py      — constants, data prep + runtime utilities (do not modify)
train.py        — model, optimizer, training loop (agent modifies this)
program.md      — agent instructions
pyproject.toml  — dependencies
```

## Design choices

- **Single file to modify.** The agent only touches `train.py`. This keeps the scope manageable and diffs reviewable.
- **Fixed time budget.** Training always runs for exactly 5 minutes, regardless of your specific platform. This means you can expect approx 12 experiments/hour and approx 100 experiments while you sleep. There are two upsides of this design decision. First, this makes experiments directly comparable regardless of what the agent changes (model size, batch size, architecture, etc). Second, this means that autoresearch will find the most optimal model for your platform in that time budget. The downside is that your runs (and results) become not comparable to other people running on other compute platforms.
- **Self-contained.** No external dependencies beyond PyTorch and a few small packages. No distributed training, no complex configs. One GPU, one file, one metric.

## Platform support

This fork's platform policy is explicit and tiered.

| Architecture | Minimum VRAM floor | Supported desktop consumer GPUs |
| --- | --- | --- |
| Turing | `>=8 GB` | `RTX 2060 12GB`, `RTX 2060 SUPER 8GB`, `RTX 2070 8GB`, `RTX 2070 SUPER 8GB`, `RTX 2080 8GB`, `RTX 2080 SUPER 8GB`, `RTX 2080 Ti 11GB` |
| Ampere | `>=10 GB` | `RTX 3060 12GB`, `RTX 3080 10GB`, `RTX 3080 12GB`, `RTX 3080 Ti 12GB`, `RTX 3090 24GB`, `RTX 3090 Ti 24GB` |
| Ada | `>=10 GB` | `RTX 4060 Ti 16GB`, `RTX 4070 12GB`, `RTX 4070 SUPER 12GB`, `RTX 4070 Ti 12GB`, `RTX 4070 Ti SUPER 16GB`, `RTX 4080 16GB`, `RTX 4080 SUPER 16GB`, `RTX 4090 24GB` |
| Blackwell | `>=10 GB` | `RTX 5060 Ti 16GB`, `RTX 5070 12GB`, `RTX 5070 Ti 16GB`, `RTX 5080 16GB`, `RTX 5090 32GB` |
- Desktop only: laptop GPUs are not officially supported due to wide power and thermal variance.
- Floor policy: Turing desktop GPUs are supported at >=8 GB VRAM; Ampere/Ada/Blackwell desktop GPUs require >=10 GB VRAM.
- `RTX 2060 6GB` remains out of matrix support due to VRAM floor.
- Runtime path is intentionally unified across platforms: PyTorch SDPA attention + eager optimizer steps.
- Runtime adaptation is profile-driven: compute capability, BF16/TF32 support, OS, and VRAM tier determine candidate batch sizes and checkpointing strategy.
- Supported consumer profiles run a short eager-mode autotune pass and cache the selected candidate per GPU/runtime fingerprint.
- Autotune env controls: `AUTORESEARCH_DISABLE_AUTOTUNE=1` skips probing; `AUTORESEARCH_AUTOTUNE_REFRESH=1` refreshes the cached decision.
- Tested hardware in this repo remains RTX 3080 10 GB on Windows. Other listed SKUs are matrix-supported but may be less field-tested here.
- Non-goals for this fork include FA3/H100-specialized paths, unofficial Triton-for-Windows stacks, AMD/ROCm, Apple Metal, and multi-GPU training.
- Default dataset is `karpathy/tinystories_gpt4_clean` for consumer-GPU practicality.

## Smaller compute and notable forks

Seeing as there seems to be a lot of interest in tinkering with autoresearch on much smaller compute platforms than an H100, a few extra words. If you're going to try running autoresearch on smaller computers (Macbooks etc.), I'd recommend one of the forks below. On top of this, here are some recommendations for how to tune the defaults for much smaller models for aspiring forks:

1. To get half-decent results I'd use a dataset with a lot less entropy, e.g. this [TinyStories dataset](https://huggingface.co/datasets/karpathy/tinystories-gpt4-clean). These are GPT-4 generated short stories. Because the data is a lot narrower in scope, you will see reasonable results with a lot smaller models (if you try to sample from them after training).
2. You might experiment with decreasing `vocab_size`, e.g. from 8192 down to 4096, 2048, 1024, or even - simply byte-level tokenizer with 256 possibly bytes after utf-8 encoding.
3. In `prepare.py`, you'll want to lower `MAX_SEQ_LEN` a lot, depending on the computer even down to 256 etc. As you lower `MAX_SEQ_LEN`, you may want to experiment with increasing `DEVICE_BATCH_SIZE` in `train.py` slightly to compensate. The number of tokens per fwd/bwd pass is the product of these two.
4. Also in `prepare.py`, you'll want to decrease `EVAL_TOKENS` so that your validation loss is evaluated on a lot less data.
5. In `train.py`, the primary single knob that controls model complexity is the `DEPTH` (default 8, here). A lot of variables are just functions of this, so e.g. lower it down to e.g. 4.
6. You'll want to most likely use `WINDOW_PATTERN` of just "L", because "SSSL" uses alternating banded attention pattern that may be very inefficient for you. Try it.
7. You'll want to lower `TOTAL_BATCH_SIZE` a lot, but keep it powers of 2, e.g. down to `2**14` (~16K) or so even, hard to tell.

I think these would be the reasonable hyperparameters to play with. Ask your favorite coding agent for help and copy paste them this guide, as well as the full source code.

### Notable forks

- [miolini/autoresearch-macos](https://github.com/miolini/autoresearch-macos) (MacOS)
- [trevin-creator/autoresearch-mlx](https://github.com/trevin-creator/autoresearch-mlx) (MacOS)
- [jsegov/autoresearch-win-rtx](https://github.com/jsegov/autoresearch-win-rtx) (Windows)
- [andyluo7/autoresearch](https://github.com/andyluo7/autoresearch) (AMD)

## About myTech.Today

<!-- ── Info Cards ── -->
<table>
<tr>
<!-- Left Column -->
<td width="50%" valign="top">
<h4>🛠️ Our Services</h4>
<ul>
<li>IT Consulting and Support</li>
<li>Custom PowerShell Automation and Scripting</li>
<li>Infrastructure Optimization and System Administration</li>
<li>Cloud Integration (Azure, AWS, GCS, Microsoft 365)</li>
<li>Network Design and Management</li>
<li>Cybersecurity and Compliance Solutions</li>
<li>Database Management and Custom Development</li>
<li>System Setup, Upgrades, and Troubleshooting</li>
<li>Virus and Spyware Removal</li>
<li>Hardware Procurement, Installation, and Configuration</li>
</ul>
<h4>📍 Service Area</h4>
<ul>
<li>Omaha, NE</li>
<li>Lincoln, NE</li>
</ul>
</td>
<!-- Right Column -->
<td width="50%" valign="top">
<h4>⭐ Why Choose myTech.Today?</h4>
<ul>
<li>20+ years of IT consulting and software development experience</li>
<li>Personalized service to 190+ satisfied clients</li>
<li>5-star review rating with consistent 24-hour solution delivery</li>
<li>Payment-upon-success terms available</li>
<li>Expertise in Windows automation, PowerShell scripting, and system optimization</li>
</ul>
<h4>📬 Contact Information</h4>
<table>
<tr><td>📧 <strong>Email</strong></td><td><a href="mailto:sales@mytech.today">sales@mytech.today</a></td></tr>
<tr><td>🌐 <strong>Website</strong></td><td><a href="https://mytech.today">mytech.today</a></td></tr>
<tr><td>💻 <strong>GitHub</strong></td><td><a href="https://github.com/mytech-today-now">@mytech-today-now</a></td></tr>
<tr><td>🔗 <strong>LinkedIn</strong></td><td><a href="https://linkedin.com/in/kylerode">linkedin.com/in/kylerode</a></td></tr>
</table>
</td>
</tr>
</table>
<!-- ── Footer ── -->
<table>
<tr>
<td colspan="2" align="center">
<sub><strong>myTech.Today</strong> · Professional IT Services · Serving Omaha and Lincoln · <a href="https://mytech.today">mytech.today</a></sub>
</td>
</tr>
</table>

## License

[MIT](LICENSE)
