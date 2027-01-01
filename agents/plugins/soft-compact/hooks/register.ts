import type { Register } from 'claude-code'

const KEEP = [
  'Keep exactly: the current goal and next step, decisions with their reasons, limits and approvals the user gave,',
  'questions the user has not answered yet, background agents and tasks still running with their ids,',
  'and issue and PR numbers, branches, worktrees and file paths in use.',
].join(' ')

export const register: Register = (on, options) => {
  const limit = Number(options.softLimit)
  let isPending = false

  on('session.measure', ($, e, next) => {
    if (!isPending && (e.context.tokens ?? 0) >= limit) {
      isPending = true
      $.clock.after(1000, async () => {
        try {
          await $.session.compact({ instructions: KEEP })
        } catch {
          // Rejects while a turn runs; the measurement after that turn tries again.
        } finally {
          isPending = false
        }
      })
    }

    return next(e)
  })
}
