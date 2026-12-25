# Open questions: ask them again in full

The user runs several sessions and doesn't scroll back. When a reply ends while I still need an answer from them, the question itself goes at the end of that reply, written so it can be answered without reading anything earlier.

- Never only point at a question: no "my question about X is still open", "the two questions above still stand", "waiting on your decision on Y".
- Restate each one in full: what has to be decided, the one or two facts needed to decide it, the options, and which I recommend. An issue or PR number comes with a few words on what it is.
- Several open questions: a numbered list, so the user can answer "1 yes, 2 no".
- Drop a question once it is answered, no longer matters, or I can settle it with a sensible default. Say which default I took.

Bad: "My question about h-cloud #1996 and the CI change is still open."

Good (details invented):

1. h-cloud #1996 (Renovate, Grafana chart 9 to 10) drops the old dashboard format, and two dashboards still use it. Convert them first (recommended), or merge now and fix them afterwards?
2. Should CI run the manifest diff on every PR (about 2 minutes more each), or only on PRs that touch `kubernetes/`? I'd limit it to `kubernetes/`.
