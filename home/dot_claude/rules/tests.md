# Tests: fix them, never skip them

A skipped test that shows green is worse than a red one.

- A failing test means: find the cause and fix the code, the test or the environment. Never make it pass by skipping, disabling, deleting, loosening an assertion, adding a retry or timeout that hides the fault, or marking it expected to fail.
- A missing tool, login or fixture is a failure. Install it in CI, or make the test bring its own; never write `command -v x || exit 0`, `skipTest`, `it.skip`, `|| true` or `continue-on-error`.
- Never bypass checks with `--no-verify`, `LEFTHOOK=0` or similar.
- A feature that exists on one platform only may be limited to it, in the test runner's config and not inside the test.
- Say in the report how many tests ran, and name every one that did not. "All green" with a skipped test is a false report.
- If a test really can't run or looks obsolete, stop and ask before changing that.

This applies to me and to every subagent I dispatch.
