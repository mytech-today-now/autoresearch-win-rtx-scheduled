# Proposal

## Why

`prepare._write_json_cache` uses one fixed temporary filename for each destination, so concurrent preparation processes can overwrite or remove one another's in-progress cache file. Isolating each writer's temporary file prevents cache writes from interfering while preserving atomic replacement.

## What Changes

- Create each cache payload in a uniquely named, exclusive temporary file beside its destination.
- Flush and close the writer's file before atomically replacing the destination, and clean up only that writer's temporary file on failure.
- Add deterministic subprocess and fault-injection coverage using temporary cache paths.
- Preserve the cache schema, fingerprints, atomic replacement, and existing `TokenizerCacheError` behavior.

## Capabilities

### New Capabilities

- `tokenizer-cache-integrity`: safe concurrent writes and cleanup for tokenizer cache files.

### Modified Capabilities

None.

## Impact

- Affected code: `prepare.py` and `tests/test_prepare.py`.
- Adds no dependencies and does not change cache data formats or real cache contents during tests.
