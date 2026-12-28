import assert from 'node:assert/strict'
import { after, test } from 'node:test'
// @ts-ignore: the module of the pages, used here as the application does.
import { newCredentials, passwordKeys, randomBytes, unwrap, Vault } from '../web/vault.js'
import { bearer, startService } from './helpers.ts'

const service = await startService()
after(service.stop)
const { call, account: signUp } = service

async function signIn(email: string, password: string) {
  const salt = await call('/api/salt', { email })
  const { authKey, wrapKey } = await passwordKeys(password, salt.body.salt, salt.body.iterations)
  const answer = await call('/api/login', { email, authKey, device: 'Salon' })
  return { ...answer, wrapKey, authKey }
}

test('a second device finds everything with the password alone', async () => {
  const first = await signUp('un@exemple.fr', 'mot de passe un')
  const source = { name: 'Salon', password: 'secret-iptv' }
  const item = { ...(await first.vault.seal('source', 'abc', source)), at: Date.now() }
  assert.ok(!JSON.stringify(item).includes('secret-iptv'))
  assert.equal((await call('/api/items', { items: [item] }, bearer(first.token))).status, 200)

  const second = await signIn('UN@exemple.fr', 'mot de passe un')
  assert.equal(second.status, 200)
  const vault = await Vault.from(await unwrap(second.wrapKey, second.body.wrappedKey))
  const pulled = await call('/api/items?since=0', undefined, bearer(second.body.token))
  assert.deepEqual(await vault.open(pulled.body.items[0]), { collection: 'source', key: 'abc', value: source })
  const again = await call(`/api/items?since=${pulled.body.rev}`, undefined, bearer(second.body.token))
  assert.deepEqual(again.body.items, [])
})

test('the latest change wins, whatever the order of arrival', async () => {
  const { token, vault } = await signUp('deux@exemple.fr', 'mot de passe deux')
  const now = Date.now()
  const late = { ...(await vault.seal('watched', 'f', 90)), at: now }
  const early = { ...(await vault.seal('watched', 'f', 10)), at: now - 5000 }
  await call('/api/items', { items: [late] }, bearer(token))
  await call('/api/items', { items: [early] }, bearer(token))
  const { body } = await call('/api/items?since=0', undefined, bearer(token))
  assert.equal(body.items.length, 1)
  assert.equal((await vault.open(body.items[0])).value, 90)
})

test('a date in the future does not block later changes', async () => {
  const { token, vault } = await signUp('futur@exemple.fr', 'mot de passe futur')
  await call('/api/items', { items: [{ ...(await vault.seal('a', 'b', 1)), at: Date.now() + 9e9 }] }, bearer(token))
  await new Promise((done) => setTimeout(done, 5))
  await call('/api/items', { items: [{ ...(await vault.seal('a', 'b', 2)), at: Date.now() }] }, bearer(token))
  const { body } = await call('/api/items?since=0', undefined, bearer(token))
  assert.equal((await vault.open(body.items[0])).value, 2)
})

test('an account never sees the entries of another', async () => {
  const one = await signUp('trois@exemple.fr', 'mot de passe trois')
  const two = await signUp('quatre@exemple.fr', 'mot de passe quatre')
  await call('/api/items', { items: [{ ...(await one.vault.seal('a', 'b', 1)), at: 1 }] }, bearer(one.token))
  assert.deepEqual((await call('/api/items?since=0', undefined, bearer(two.token))).body.items, [])
  const devices = (await call('/api/devices', undefined, bearer(one.token))).body.devices
  await call('/api/devices/remove', { id: devices[0].id }, bearer(two.token))
  assert.equal((await call('/api/me', undefined, bearer(one.token))).status, 200)
})

test('a new password keeps the data and signs the other devices out', async () => {
  const first = await signUp('cinq@exemple.fr', 'ancien mot de passe')
  const other = await signIn('cinq@exemple.fr', 'ancien mot de passe')
  const credentials = await newCredentials('nouveau mot de passe', first.dataKey)
  const refused = await call('/api/password', { ...credentials, oldAuthKey: credentials.authKey }, bearer(first.token))
  assert.equal(refused.status, 403)
  const changed = await call('/api/password', { ...credentials, oldAuthKey: first.authKey }, bearer(first.token))
  assert.equal(changed.status, 200)
  assert.equal((await call('/api/me', undefined, bearer(other.body.token))).status, 401)
  assert.equal((await call('/api/me', undefined, bearer(first.token))).status, 200)
  assert.equal((await signIn('cinq@exemple.fr', 'ancien mot de passe')).status, 403)
  const back = await signIn('cinq@exemple.fr', 'nouveau mot de passe')
  assert.deepEqual(await unwrap(back.wrapKey, back.body.wrappedKey), first.dataKey)
})

test('removing the account removes everything', async () => {
  const { token, authKey } = await signUp('six@exemple.fr', 'mot de passe six')
  assert.equal((await call('/api/account/remove', { authKey }, bearer(token))).status, 200)
  assert.equal((await call('/api/me', undefined, bearer(token))).status, 401)
  await signUp('six@exemple.fr', 'encore un autre')
})

test('nothing without a session or a proper request', async () => {
  for (const path of ['/api/me', '/api/items', '/api/devices']) {
    assert.equal((await call(path)).status, 401)
  }
  assert.equal((await call('/api/signup', { email: 'x@exemple.fr' })).status, 404)
  assert.equal((await call('/api/salt', { email: 'personne@exemple.fr' })).status, 200)
  assert.equal((await call('/api/salt', { email: { a: 1 } })).status, 400)
  assert.equal((await call('/..%2fsrc/main.ts')).status, 404)
})

test('the cookie only works from our own pages', async () => {
  await signUp('sept@exemple.fr', 'mot de passe sept')
  const salt = await call('/api/salt', { email: 'sept@exemple.fr' })
  const { authKey } = await passwordKeys('mot de passe sept', salt.body.salt, salt.body.iterations)
  const answer = await call('/api/login', { email: 'sept@exemple.fr', authKey, kind: 'web', device: 'Chrome' })
  assert.equal(answer.body.token, undefined)
  const cookie = answer.headers.get('set-cookie')!
  assert.match(cookie, /HttpOnly; SameSite=Strict/)
  const Cookie = cookie.split(';')[0]!
  assert.equal((await call('/api/me', undefined, { Cookie, 'Sec-Fetch-Site': 'same-origin' })).status, 200)
  assert.equal((await call('/api/me', undefined, { Cookie, 'Sec-Fetch-Site': 'cross-site' })).status, 401)
})
