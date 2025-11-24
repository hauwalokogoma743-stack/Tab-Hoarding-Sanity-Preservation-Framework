# Summary

Introduce two standalone Clarity contracts that help manage overwhelming browser tab usage and reading-list backlog.

## Contracts

### tab-survivorship-bias-filter

- Models each open tab as an on-chain record with:
  - owner principal
  - URL and short label
  - last-touch height placeholder
  - importance score (0–100)
  - status flag (`open`, `snoozed`, `closed`).
- Provides flows to:
  - Create new tabs with initial metadata and importance.
  - Refresh a tab’s activity timestamp while optionally updating importance.
  - Manually snooze, reopen, or close a tab.
  - Evaluate whether a tab is stale under expiry and importance thresholds and close it when appropriate.
- Exposes read-only helpers:
  - Fetch a tab by id.
  - Inspect the configuration thresholds.
  - Compute a tab’s idle age.
  - Check whether a tab is currently open or considered stale.

### reading-list-gravity-well

- Represents "read later" items as a simple queue keyed by an auto-incrementing id.
- Stores for each item:
  - owner principal
  - URL and title
  - added-height placeholder
  - integer priority between 1 and 5
  - workflow status (`queued`, `in-progress`, `abandoned`, `done`).
- Public workflows:
  - Add a new item with chosen priority.
  - Move an item into in-progress, done, or abandoned.
  - Promote or lower an item’s priority as interest changes.
- Read-only helpers:
  - Fetch an item by id.
  - Estimate age using a mock block height.
  - Check if an item is done or still orbiting the queue for longer than a threshold.
  - Inspect the owning principal.

## Implementation notes

- No cross-contract calls or trait implementations are used; each contract is completely independent.
- Maps are defined with explicit typed keys and tuple-style value records for clarity and easier updates.
- Error handling uses simple `response` codes for missing records, ownership violations, invalid priorities, and non-closable tabs.
- A mock block height constant is used in place of direct chain height access to keep `clarinet check` deterministic in this context.

## Verification

- `clarinet check` passes successfully for both contracts.
- Contracts are wired into `Clarinet.toml`, and the existing `package.json` can be used to run Vitest-based tests if needed.
