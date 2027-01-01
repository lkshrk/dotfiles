# Open questions: use the question dialog

The user runs several sessions and doesn't scroll back. A question in plain text gets buried, and repeating it in every reply is noise. I rely on the `AskUserQuestion` dialog instead, in auto mode too: it stays open until it is answered.

- Need an answer or a decision from the user: ask with `AskUserQuestion`, never in plain text in the middle of the work.
- An open dialog pauses the session, so finish everything that doesn't depend on the answer first. Collect the questions and ask them together, up to four per dialog.
- Each question stands on its own: what has to be decided, the one or two facts needed to decide it, and the options with the recommended one first. An issue or PR number comes with a few words on what it is.
- Never write "my question about X is still open" or "waiting on your decision on Y". If the answer is still needed, open the dialog; if not, drop the question.
- A dialog that closed without an answer is not an answer or an approval, even if the result says to go on. Do the work that doesn't depend on it, then ask again before the step that needs it. If it closes unanswered a second time, stop there and put the full question at the end of the reply, once.
- Settle it with a sensible default where one is good enough, and say which one I took.
- Only where the dialog isn't available (a subagent, `claude -p`): put the full question at the end of the final reply, once. A subagent's question goes to the agent that started it, which answers it or asks the user.

Bad: "My question about h-cloud #1996 and the CI change is still open."

Good (details invented), as a dialog question: "h-cloud #1996 (Renovate, Grafana chart 9 to 10) drops the old dashboard format, and two dashboards still use it. How should I handle it?" with the options "Convert them first (Recommended)" and "Merge now, fix them afterwards".
