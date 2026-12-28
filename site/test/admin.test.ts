import assert from 'node:assert/strict'
import { after, test } from 'node:test'
import { networkOf } from '../src/http.ts'
import { Limiter } from '../src/limiter.ts'
// @ts-ignore: the module of the pages, as the administrator's page does.
import { newCredentials, passwordKeys, randomBytes } from '../web/vault.js'
import { ADMIN, bearer, startService } from './helpers.ts'

const service = await startService()
after(service.stop)
const { call } = service
const from = (address: string) => ({ 'X-Forwarded-For': address })
const wrong = (email: string, address: string, device = 'Salon') =>
  call('/api/login', { email, authKey: 'AAAA', device }, from(address))

const admin = await service.account(ADMIN, 'mot de passe admin')
const other = await service.account('autre@exemple.fr', 'mot de passe autre')
const mine = bearer(admin.token)
const signins = async (query = '') => (await call(`/api/admin/signins${query}`, undefined, mine)).body.lines

test('only the administrator adds accounts, and never sends their password', async () => {
  const given = { ...(await newCredentials('mot de passe neuf', randomBytes(32))), email: 'Neuf@exemple.fr' }
  assert.equal((await call('/api/admin/accounts', given)).status, 401)
  const refused = await call('/api/admin/accounts', given, bearer(other.token))
  assert.deepEqual([refused.status, refused.body.error], [403, 'reserve_admin'])
  assert.equal((await call('/api/admin/accounts', given, mine)).status, 200)
  assert.equal((await call('/api/admin/accounts', given, mine)).body.error, 'compte_existant')

  const { salt, iterations } = (await call('/api/salt', { email: 'neuf@exemple.fr' })).body
  const { authKey } = await passwordKeys('mot de passe neuf', salt, iterations)
  assert.equal((await call('/api/login', { email: 'neuf@exemple.fr', authKey })).status, 200)

  const { accounts } = (await call('/api/admin/accounts', undefined, mine)).body
  assert.deepEqual(accounts.map(({ email }: any) => email), [ADMIN, 'autre@exemple.fr', 'neuf@exemple.fr'])
  assert.deepEqual(Object.keys(accounts[0]).sort(), ['createdAt', 'devices', 'email', 'id', 'seenAt'])
  assert.equal((await call('/api/admin/accounts/remove', { id: accounts[0].id }, mine)).body.error, 'compte_admin')
  assert.equal((await call('/api/admin/accounts/remove', { id: accounts[2].id }, bearer(other.token))).status, 403)
  assert.equal((await call('/api/admin/accounts/remove', { id: accounts[2].id }, mine)).status, 200)
  assert.equal((await call('/api/admin/accounts', undefined, mine)).body.accounts.length, 2)
})

test('the page knows who is the administrator', async () => {
  assert.deepEqual((await call('/api/me', undefined, mine)).body, { email: ADMIN, admin: true })
  assert.equal((await call('/api/me', undefined, bearer(other.token))).body.admin, false)
  const nobody = await startService({ adminEmail: '' })
  const { token } = await nobody.account(ADMIN, 'mot de passe admin')
  assert.equal((await nobody.call('/api/admin/accounts', undefined, bearer(token))).status, 403)
  nobody.stop()
})

test('five failures block the visitor, right password or not, and nobody else', async () => {
  const codes = []
  for (let i = 0; i < 6; i++) codes.push((await wrong(ADMIN, '203.0.113.7')).status)
  assert.deepEqual(codes, [403, 403, 403, 403, 429, 429])
  const right = { email: ADMIN, authKey: admin.authKey, device: 'Salon' }
  assert.equal((await call('/api/login', right, from('203.0.113.7'))).status, 429)
  assert.equal((await call('/api/login', right, from('198.51.100.4'))).status, 200)
})

test('many guesses at once are not more guesses', async () => {
  const answers = await Promise.all(Array.from({ length: 20 }, () => wrong(ADMIN, '203.0.113.8')))
  const before = (await signins('?failures=1')).filter(({ address }: any) => address === '203.0.113.8')
  assert.ok(answers.every(({ status }) => status !== 200))
  assert.equal(before.length, 5)
})

test('the block ends after its time', async () => {
  const limiter = new Limiter(2, 40)
  for (let i = 0; i < 2; i++) { limiter.begin('a'); limiter.failed('a') }
  assert.throws(() => limiter.check('a'), { code: 'trop_d_essais' })
  await new Promise((done) => setTimeout(done, 60))
  limiter.check('a')
})

test('the journal tells who came in and who failed', async () => {
  await wrong('inconnu@exemple.fr', '192.0.2.1', 'Curieux')
  const [line] = await signins()
  assert.deepEqual(
    [line.email, line.outcome, line.device, line.address, line.known],
    ['inconnu@exemple.fr', 'refused', 'Curieux', '192.0.2.1', 0],
  )
  const failures = await signins('?failures=1')
  assert.ok(failures.length > 5 && failures.every(({ outcome }: any) => outcome !== 'ok'))
  assert.ok(failures.some(({ outcome }: any) => outcome === 'locked'))
  assert.ok((await signins()).some(({ email, outcome }: any) => email === ADMIN && outcome === 'ok'))
  assert.equal((await signins(`?before=${line.id}`))[0].id < line.id, true)
  assert.ok(!JSON.stringify(await signins()).includes('AAAA'))
  // A name that cannot be written stops the guess itself.
  assert.equal((await wrong(ADMIN, '192.0.2.2', 'x'.repeat(200))).status, 400)
  assert.equal((await call('/api/admin/signins', undefined, bearer(other.token))).status, 403)
})

test('a home counts as one visitor', () => {
  assert.equal(networkOf('2001:db8:1:2:aaaa:bbbb:cccc:dddd'), networkOf('2001:0DB8:1:2::9'))
  assert.notEqual(networkOf('2001:db8:1:2::1'), networkOf('2001:db8:1:3::1'))
  assert.equal(networkOf('::ffff:192.0.2.1'), '192.0.2.1')
})
