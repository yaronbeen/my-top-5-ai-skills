# Technical Debt

## P0

None.

## P1

- Add CI after the initial repository is published.

## P2

- Add integration coverage against a mock Wrangler executable.
- Add a fixture-based end-to-end transcription test that does not require the model.

## P3

- Add runtime-specific installation examples as readers report which agents they use.

## Resolved Items

- 2026-08-18: Removed personal paths, account-specific identifiers, device serials, and live OBS snapshots from the public collection.
- 2026-08-18: Added failure-path tests for missing HTML passphrases, missing files, and restoring while OBS is open.
