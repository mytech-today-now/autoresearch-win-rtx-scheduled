# Proposal

## Why

The provider verifier skips every `.env`-prefixed filename, so a force-tracked environment file can evade the repository policy check. The verifier should enforce the tracked-file rule using Git path metadata while continuing to leave ignored local environment contents unread.

## What Changes

- Check Git-index pathnames for prohibited tracked environment files and fail with a safe, actionable message.
- Continue excluding environment-named files from content scanning, including ignored, untracked local files.
- Preserve `.env.example` as the intentional placeholder-template exception.
- Add temporary-repository acceptance coverage for ignored and force-tracked synthetic `.env` files, including a read guard.

## Capabilities

### New Capabilities

- `provider-policy-verification`: Enforces provider configuration boundaries, including tracked environment-file policy and privacy for local environment files.

### Modified Capabilities

None. The repository has no existing OpenSpec capabilities.

## Impact

The change affects `scripts/verify-ai-provider.mjs` and `scripts/test-autoresearch-acceptance.ps1`. It uses the installed Git executable to read indexed pathnames and adds no dependencies or package-script changes.
