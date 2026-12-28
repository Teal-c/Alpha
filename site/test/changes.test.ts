import assert from 'node:assert/strict'
import { after, test } from 'node:test'
import { Changes } from '../src/changes.ts'
import { bearer, startService } from './helpers.ts'

const service = await startService()
after(service.stop)
const { call } = service
const never = () => {}
const soon = (time = 50) => new Promise((done) => setTimeout(done, time))

async function account(email: string) {
  const { token, vault, authKey } = await service.account(email, 'un mot de passe')
  const headers = bearer(token)
  return {
    headers,
    /** The same account on a second device. */
    second: async () => bearer((await call('/api/login', { email, authKey, device: 'Salon' })).body.token),
    push: async (key: string, value: unknown, at = Date.now()) =>
      call('/api/items', { items: [{ ...(await vault.seal('favourite', key, value)), at }] }, headers),
    wait: (since: number) => call(`/api/items?since=${since}&wait=1`, undefined, headers),
  }
}

/** Whether [call] is still waiting after a moment. */
const waits = (call: Promise<unknown>) => Promise.race([call.then(() => false), soon(150).then(() => true)])

test('a call that waits ends at the change, or when the time is over', async () => {
  const changes = new Changes(60)
  let arrived = false
  const start = Date.now()
  const first = changes.wait(1, () => arrived, never)
  // Something changed, but nothing for this device; or for someone else.
  changes.tell(1)
  arrived = true
  changes.tell(2)
  assert.equal(changes.waiting, 1)
  changes.tell(1)
  await first
  assert.ok(Date.now() - start < 40)
  await changes.wait(1, () => false, never)
  assert.ok(Date.now() - start >= 55)
  assert.equal(changes.waiting, 0)
})

test('a caller that hangs up is not kept', async () => {
  const changes = new Changes(5_000)
  await changes.wait(1, () => false, (end) => setTimeout(end, 10))
  assert.equal(changes.waiting, 0)
})

test('a change reaches the devices that wait, at once', async () => {
  const one = await account('attente@exemple.fr')
  await one.push('a', true)
  // Something is new already: no wait.
  const { rev } = (await one.wait(0)).body
  const calls = [one.wait(rev), one.wait(rev)]
  assert.ok(await waits(calls[0]!))
  const sent = Date.now()
  await one.push('b', true)
  for (const { body } of await Promise.all(calls)) assert.equal(body.items.length, 1)
  assert.ok(Date.now() - sent < 1_000)
})

test('an older change, or another account, wakes nobody', async () => {
  const one = await account('calme@exemple.fr')
  const two = await account('voisin@exemple.fr')
  await one.push('a', true, 5_000)
  const { rev } = (await one.wait(0)).body
  const call = one.wait(rev)
  await one.push('a', null, 1_000)
  await two.push('a', true)
  assert.ok(await waits(call))
  await one.push('a', null)
  assert.equal((await call).body.items.length, 1)
})

test('a device signed out while it waits gets nothing', async () => {
  const one = await account('parti@exemple.fr')
  const second = await one.second()
  const waiting = call('/api/items?since=0&wait=1', undefined, second)
  await soon()
  await call('/api/logout', {}, second)
  await one.push('a', true)
  const answer = await waiting
  assert.deepEqual([answer.status, answer.body.items], [401, undefined])
})
