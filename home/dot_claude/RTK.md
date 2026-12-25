# RTK - Rust Token Killer

**Usage**: Token-optimized CLI proxy (60-90% savings on dev operations)

## Meta Commands (always use rtk directly)

```bash
rtk gain              # Show token savings analytics
rtk gain --history    # Show command usage history with savings
rtk discover          # Analyze Claude Code history for missed opportunities
rtk proxy <cmd>       # Execute raw command without filtering (for debugging)
```

## Installation Verification

```bash
rtk --version         # Should show: rtk X.Y.Z
rtk gain              # Should work (not "command not found")
which rtk             # Verify correct binary
```

⚠️ **Name collision**: If `rtk gain` fails, you may have reachingforthejack/rtk (Rust Type Kit) installed instead.

## Hook-Based Usage

All other commands are automatically rewritten by the Claude Code hook.
Example: `git status` → `rtk git status` (transparent, 0 tokens overhead)

## With context-mode

When running shell inside `ctx_execute`/`ctx_batch_execute`, prefix the command with `rtk` (e.g. `rtk go test ./...`). rtk compresses the output; context-mode sandboxes it — they stack, not conflict.

context-mode cuts a tool result over 4 KB to a pointer; it has no setting for that size. For text that has to be read whole:

- Skill documents and rules: use the `Read` tool, which passes files under `~/.claude` whole. `cat` gets cut, because the hook turns it into `rtk read`.
- Linear issues and other MCP results: call `ctx_search` with `queries: [""]` and the `source` from the pointer. It returns the text in order, up to 16 KB a page, and later results of that tool pass whole for the rest of the session.

Run `rtk --help` for full command reference.
