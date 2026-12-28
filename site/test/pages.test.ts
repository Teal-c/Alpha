import assert from 'node:assert/strict'
import { after, test } from 'node:test'
// @ts-ignore: modules of the pages.
import { dnsOf, isAddress, saveDns } from '../web/dns.js'
// @ts-ignore: modules of the pages.
import { fromLink } from '../web/source_link.js'
// @ts-ignore: modules of the pages.
import { changesFor, groupsBySource, isHidden, splitChanges } from '../web/hidden_groups.js'
// @ts-ignore: modules of the pages.
import { isKind, isSeen, titlesOf } from '../web/watched_titles.js'
import { startService } from './helpers.ts'

const service = await startService()
after(service.stop)

test('the pages come with strict rules', async () => {
  const response = await fetch(service.base)
  assert.match(await response.text(), /<title>Mon espace, Alpha/)
  assert.match(response.headers.get('content-security-policy')!, /default-src 'none'/)
  const space = await fetch(`${service.base}/espace`)
  const again = await fetch(`${service.base}/espace`, { headers: { 'If-None-Match': space.headers.get('etag')! } })
  assert.equal(again.status, 304)
  assert.equal((await fetch(`${service.base}/views/sources.js`)).status, 200)
})

test('the front page comes whole, the account under its own address', async () => {
  const { authKey } = await service.account('page@exemple.fr', 'mot de passe page')
  const { headers } = await service.call('/api/login', { email: 'page@exemple.fr', authKey, kind: 'web', device: 'Chrome' })
  const Cookie = headers.get('set-cookie')!.split(';')[0]!
  const shown = await fetch(service.base, { headers: { Cookie, 'Sec-Fetch-Site': 'none' } })
  assert.equal(shown.headers.get('cache-control'), 'private, no-store')
  const front = await shown.text()
  assert.ok(!front.includes('scene:'))
  assert.match(front, /<svg/)
  assert.match(front, /href="\/espace"/)
  const space = await fetch(`${service.base}/espace`)
  assert.equal(space.headers.get('cache-control'), 'no-cache')
  assert.match(await space.text(), /src="\/v\/[\w-]+\/app\.js"/)
})

test('a stranger only sees the sign-in', async () => {
  for (const headers of [{}, { Cookie: `__Host-alpha=${'a'.repeat(43)}` }] as Record<string, string>[]) {
    const page = await fetch(service.base, { headers })
    const text = await page.text()
    assert.equal(page.headers.get('cache-control'), 'private, no-store')
    assert.match(text, /app\.js/)
    assert.doesNotMatch(text, /<svg|accueil/)
  }
  const [, version] = /(\/v\/[\w-]+)\//.exec(await (await fetch(service.base)).text())!
  for (const path of ['/index.html', '/scenes/guide.svg', `${version}/index.html`, `${version}/scenes/guide.svg`]) {
    assert.equal((await fetch(service.base + path)).status, 404, path)
  }
})

test('a full link from a provider fills the form', () => {
  assert.deepEqual(
    fromLink('http://essai.test:8080/get.php?username=demo&password=a%26b&type=m3u_plus'),
    { location: 'http://essai.test:8080', username: 'demo', password: 'a&b' },
  )
  assert.equal(fromLink('http://essai.test/liste.m3u'), null)
  assert.equal(fromLink('essai'), null)
})

test('the DNS is kept as the application reads it', async () => {
  for (const good of ['192.168.1.1', '9.9.9.9', '2606:4700:4700::1111', '::1']) assert.ok(isAddress(good), good)
  for (const bad of ['', '1', '1.2.3', '1.2.3.4.5', '1.2.3.4.', '256.1.1.1', 'dns.google', '1:2', '1.1.1.1/x']) assert.ok(!isAddress(bad), bad)
  const saying = (value?: string) => ({ of: () => (value === undefined ? [] : [['', value]]) })
  assert.deepEqual(dnsOf(saying()), [])
  assert.deepEqual(dnsOf(saying('device')), [])
  assert.deepEqual(dnsOf(saying('google')), ['google'])
  assert.deepEqual(dnsOf(saying('quad9,192.168.1.1')), ['quad9', '192.168.1.1'])
  assert.deepEqual(dnsOf(saying('of tomorrow,fdn')), ['fdn'])
  assert.deepEqual(dnsOf(saying('fdn,fdn')), ['fdn'])
  const sent: unknown[] = []
  const entries = { change: async (...change: unknown[]) => { sent.push(change) } }
  await saveDns(entries, [])
  await saveDns(entries, ['cloudflare', 'fdn'])
  assert.deepEqual(sent, [['dns', [['', 'device']]], ['dns', [['', 'cloudflare,fdn']]]])
})

test('a browser never keeps the pages of an older version', async () => {
  const first = await fetch(`${service.base}/espace`)
  assert.equal(first.headers.get('cache-control'), 'no-cache')
  const [, script, version] = /src="((\/v\/[\w-]+)\/app\.js)"/.exec(await first.text())!
  const kept = await fetch(service.base + script)
  assert.match(kept.headers.get('cache-control')!, /immutable/)
  assert.match(kept.headers.get('content-type')!, /javascript/)
  await kept.text()
  assert.equal((await fetch(`${service.base}${version}/views/now.js`)).status, 200)
  const old = await fetch(`${service.base}/v/ancienne/app.js`)
  assert.equal(old.headers.get('cache-control'), 'no-store')
  assert.equal((await fetch(`${service.base}${version}/../../src/server.ts`)).status, 404)
})

test('the history has one line per title, the episodes under their season', () => {
  const video = (key: string, title: string, name: string, when: number, more = {}) =>
    [key, { title, name, at: 60, length: 3600, when, ...more }]
  const seen = { at: 3500 }
  const titles = titlesOf([
    video('a/film:1', 'a/film:1', 'Un film, S1', 40),
    video('a/episode:12', 'a/series:1', 'Ma série, la suite, S2 É1', 30, seen),
    video('a/episode:3', 'a/series:1', 'Ma série, la suite, S1 É10', 20, seen),
    video('a/episode:2', 'a/series:1', 'Ma série, la suite, S1 É2', 10),
    // Marked later: the line stays on what was watched.
    video('a/episode:1', 'a/series:1', 'Ma série, la suite, S1 É1', 50, { ...seen, marked: true }),
    video('a/episode:9', 'a/series:1', '', 5),
  ])
  assert.deepEqual(titles.map(({ name, kind }: any) => [name, kind]), [['Un film, S1', 'film'], ['Ma série, la suite', 'series']])
  const [, series] = titles
  assert.equal(series.last.key, 'a/episode:12')
  assert.deepEqual(series.seasons.map(({ number, episodes }: any) => [number, episodes.map((e: any) => e.number)]),
    [[1, [1, 2, 10]], [2, [1]], [undefined, [undefined]]])
  assert.deepEqual(series.videos.filter(isSeen).length, 3)
  assert.ok(isKind('all', 'a/film:1') && isKind('series', 'a/series:1') && !isKind('film', 'a/series:1'))
})

test('the groups stay apart, source by source, by kind', () => {
  const account = {
    lists: [
      ['b/live/0', ['Sport', 'Info']],
      ['a/live/10', ['Fin']],
      ['a/live/2', ['Info', 'Kids']],
      ['a/film/0', ['Action']],
      ['partie/live/0', ['Fantôme']],
    ],
    sources: [['a', { name: 'Maison' }], ['b', { name: 'Chalet' }]],
    // One hidden by an older version, for every source.
    keys: new Set(['Info', '#a/live:Kids', '#b/film:Perdu']),
  }
  const names = (kind: string) => groupsBySource(kind, account)
    .map((one: any) => [one.name, one.groups.map(({ name }: any) => name)])
  assert.deepEqual(names('live'), [['Maison', ['Info', 'Kids', 'Fin']], ['Chalet', ['Sport', 'Info']]])
  // Chalet sent no list of films: what is hidden there can still be shown.
  assert.deepEqual(names('film'), [['Maison', ['Action']], ['Chalet', ['Perdu']]])
  assert.deepEqual(names('series'), [])

  const at = (source: string, name: string) => ({ source, name })
  assert.ok(isHidden(account.keys, 'live', at('b', 'Info')))
  assert.ok(!isHidden(account.keys, 'live', at('b', 'Kids')))
  // Shown again in one source, it stays hidden in the other.
  assert.deepEqual(changesFor('live', [at('a', 'Info')], false, account), [['Info', null], ['#b/live:Info', true]])
  assert.deepEqual(changesFor('live', [at('a', 'Fin'), at('a', 'Kids')], true, account), [['#a/live:Fin', true]])
  assert.deepEqual(changesFor('film', [at('b', 'Perdu')], false, account), [['#b/film:Perdu', null]])
})

test('a new source shows all its groups', () => {
  const before = new Set(['Info', '#film:Action : 2', '#a/live:Kids'])
  assert.deepEqual(splitChanges([['a', {}]], before), [
    ['Info', null], ['#film:Action : 2', null], ['#a/live:Info', true], ['#a/film:Action : 2', true],
  ])
  assert.deepEqual(splitChanges([], before), [])
})
