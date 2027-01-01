import { expect, mock, test } from 'claude-code/testing'

const SUMMARY = { messages: [{ role: 'assistant' as const, text: 'summary', toolUses: [] }] }

const at = (tokens?: number) => ({
  context: { window: 1_000_000, tokens },
  rateLimits: [],
  changed: ['context' as const],
})

test('compacts once after a turn that ends over the limit', async ($, on) => {
  const clock = mock.clock(on)
  const asked: (string | undefined)[] = []
  on('session.measure', (_, e) => ({ changed: e.changed }))
  on('session.compact', (_, e) => {
    asked.push(e.instructions)
    return SUMMARY
  })

  await $.session.measure(at(400_000))
  await $.session.measure(at(400_001))
  await clock.advance(1000)

  expect(asked.length).toBe(1)
  expect(asked[0]).toContain('questions the user has not answered')
})

test('leaves a conversation under the limit alone', async ($, on) => {
  const clock = mock.clock(on)
  let count = 0
  on('session.measure', (_, e) => ({ changed: e.changed }))
  on('session.compact', () => {
    count++
    return SUMMARY
  })

  await $.session.measure(at(399_999))
  await $.session.measure(at(undefined))
  await clock.advance(1000)

  expect(count).toBe(0)
})

test('tries again after a turn that got in the way', async ($, on) => {
  const clock = mock.clock(on)
  let count = 0
  on('session.measure', (_, e) => ({ changed: e.changed }))
  on('session.compact', () => {
    count++
    if (count === 1) throw new Error('a turn is running')
    return SUMMARY
  })

  await $.session.measure(at(450_000))
  await clock.advance(1000)
  await $.session.measure(at(460_000))
  await clock.advance(1000)

  expect(count).toBe(2)
})

test('uses the configured limit', { options: { softLimit: 100_000 } }, async ($, on) => {
  const clock = mock.clock(on)
  let count = 0
  on('session.measure', (_, e) => ({ changed: e.changed }))
  on('session.compact', () => {
    count++
    return SUMMARY
  })

  await $.session.measure(at(120_000))
  await clock.advance(1000)

  expect(count).toBe(1)
})
