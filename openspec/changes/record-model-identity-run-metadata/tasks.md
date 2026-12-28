# Tasks

## 1. Provider identity capture

- [x] 1.1 Add a bounded, credential-safe Ollama metadata resolver and mocked Pester coverage for a valid digest, missing digest, and unsupported provider; verify the focused resolver tests pass without live provider calls.

## 2. Run metadata integration

- [x] 2.1 Record the selected provider and model tag plus the versioned identity object in RunNow and RunLoop start logs, and add Pester assertions for explicit unavailable status, safe diagnostics without credentials or prompt text, and compatibility with legacy logs; verify the focused run metadata tests pass.

## 3. Integration verification

- [x] 3.1 Run the provider and launcher Pester checks with mocks, validate the OpenSpec change, and review the final diff for unchanged model defaults, selection, and routing and for absence of model pulls or paid-provider calls.
