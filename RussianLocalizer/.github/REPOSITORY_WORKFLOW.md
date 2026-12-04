# D3v3l0p-I repository workflow

## Priority

1. Preserve current functionality.
2. Fix security and privacy defects.
3. Resolve concurrency and lifecycle defects.
4. Improve build reproducibility and test coverage.
5. Optimize performance only after correctness is established.

## Generated and dependency directories

Do not edit vendored dependencies or `node_modules`. Generated app assets and build output belong in ignored directories.

## Required checks

- Swift source must compile under Swift 6 strict concurrency settings.
- Unit and integration tests must pass.
- No secrets or credentials may be committed.
- No network dependencies may be introduced into the local-only translation pipeline without explicit design approval.
- Extension changes must preserve sandbox and App Group boundaries.

## MCP

Repository MCP configuration enables GitHub through OAuth. It contains no token or credential. Authorize separately in the client that reads this configuration.
