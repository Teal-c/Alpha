import assert from 'node:assert/strict'
import { test } from 'node:test'
import type { Session } from '../src/accounts.ts'
import { Playing, type Report, readReport } from '../src/playing.ts'
import { startService } from './helpers.ts'

const what = { id: 'a'.repeat(32), data: 'AAAA' }
const session = (id: number, userId = 1): Session => ({ id, userId, email: 'x', device: `Appareil ${id}` })
const start = (take: number[] = []): Report => ({ what, take, wait: false })
const wait: Report = { what, take: null, wait: true }
const stop: Report = { what: null, take: null, wait: false }
const never = () => {}
const names = (list: unknown[]) => (list as { device: string }[]).map((one) => one.device)

test('a device that plays is seen by the others of the same account only', async () => {
  const playing = new Playing(30)
  await playing.report(session(1), start(), never)
  assert.deepEqual(names(playing.others(session(2))), ['Appareil 1'])
  assert.deepEqual(playing.others(session(1)), [])
  assert.deepEqual(playing.others(session(3, 2)), [])
  await playing.report(session(1), stop, never)
  assert.deepEqual(playing.others(session(2)), [])
})

test('taking over stops the other device at once, and waits for it', async () => {
  const playing = new Playing(5_000)
  await playing.report(session(1), start(), never)
  const told = playing.report(session(1), wait, never) as Promise<{ taken: string }>
  let released = false
  const stopping = told.then(async (answer) => {
    assert.equal(answer.taken, 'Appareil 2')
    released = true
    await playing.report(session(1), stop, never)
  })
  await playing.report(session(2), start([1]), never)
  assert.ok(released)
  await stopping
  assert.deepEqual(names(playing.others(session(1))), ['Appareil 2'])
})

test('a device that slept through it learns it when it comes back', async () => {
  const playing = new Playing(20)
  await playing.report(session(1), start(), never)
  await playing.report(session(2), { what: null, take: [1], wait: false }, never)
  const back = await playing.report(session(1), wait, never) as { taken: string }
  assert.equal(back.taken, 'Appareil 2')
  // Asked for by the person, it begins again.
  const again = await playing.report(session(1), start(), never) as { taken: null }
  assert.equal(again.taken, null)
})

test('changing channel ends the call that waits and keeps the beginning', async () => {
  const playing = new Playing(5_000)
  const first = await playing.report(session(1), start(), never) as { since: number }
  const waiting = playing.report(session(1), wait, never)
  const next = playing.report(session(1), wait, (end) => setTimeout(end, 20)) as Promise<{ since: number }>
  await waiting
  assert.equal((await next).since, first.since)
})

test('a wrong report is refused, and nothing answers without a session', async () => {
  for (const body of [{ what: { id: 'x' } }, { what, take: 'tout' }, { what, take: [1.5] }]) {
    assert.throws(() => readReport(body))
  }
  const service = await startService()
  assert.equal((await service.call('/api/playing')).status, 401)
  assert.equal((await service.call('/api/playing', { what })).status, 401)
  service.stop()
})
