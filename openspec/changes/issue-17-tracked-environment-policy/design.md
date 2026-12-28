# Design

## Context

See `proposal.md` for motivation and `specs/provider-policy-verification/spec.md` for the behavior contract. The verifier currently walks the working tree and skips `.env`-prefixed names before content scanning. The repository ignore rules exclude local `.env` files and allow `.env.example` templates.

## Goals / Non-Goals

**Goals:**

- Detect prohibited environment files from Git-index pathnames only.
- Keep local environment contents outside the verifier's file-read path.
- Preserve an explicit, safe outcome when Git metadata is unavailable.

**Non-Goals:**

- Read or parse environment values to determine whether a tracked file contains credentials.
- Change ignore rules, local environment workflows, dependencies, or provider selection.
- Replace the existing working-tree source and manifest checks.

## Decisions

1. **Use `git ls-files --cached -z` for tracked paths.** NUL-delimited index paths safely handle spaces and line breaks, and the index provides the tracked-versus-untracked distinction without opening `.env` contents. A temporary `GIT_INDEX_FILE` in the acceptance fixture verifies this boundary. Scanning `.gitignore` or relying on a recursive filesystem walk would not detect force-tracked files.
2. **Compare basenames case-insensitively and exempt only `.env.example`.** This matches the existing `.env` filename family across Windows and case-sensitive filesystems while preserving the repository's intentional placeholder-template exception. Other `.env`-prefixed names remain prohibited when tracked.
3. **Skip environment-named entries before metadata or content reads.** The working-tree walk will discard such entries before `stat` or `readFileSync`; the Git-index check reports prohibited tracked paths using the pathname alone.
4. **Handle missing Git metadata explicitly.** Outside CI, a non-repository invocation reports that the tracked-path check was skipped and continues the existing verifier checks, which supports disposable fixture directories. In CI, missing repository metadata fails closed. Other Git execution errors always fail with a safe diagnostic.
5. **Test only in disposable repositories.** The PowerShell acceptance scenario creates an ignored synthetic `.env`, uses a read guard, and force-adds it only through a temporary Git index. It never stages or reads environment files from the active checkout.

## Risks / Trade-offs

- [A local invocation outside Git cannot determine tracked paths] -> Report the skipped policy check; CI must fail if the worktree metadata is unavailable.
- [A tracked environment filename can appear in diagnostics] -> Report only its pathname and policy reason; never read or echo its contents.
- [The `.env.example` exception could contain a real secret] -> Treat the file as a public placeholder by policy and keep it excluded from content scanning; repository owners remain responsible for placeholder contents.

## Migration Plan

No data migration is needed. A tracked `.env`-prefixed file other than `.env.example` will cause provider verification to fail until it is removed from the index. Ignored local files remain untouched. Rollback consists of reverting the verifier and acceptance change.
