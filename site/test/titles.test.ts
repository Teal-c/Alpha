import assert from 'node:assert/strict'
import { test } from 'node:test'
import { readSheet, sortVideos, Titles } from '../src/titles.ts'
import { bearer, startService } from './helpers.ts'

const video = (key: string, language: string, country: string, type = 'Trailer', official = true) =>
  ({ key, name: key, site: 'YouTube', type, official, iso_639_1: language, iso_3166_1: country })

test('French videos come first, then American ones, then the others', () => {
  const sorted = sortVideos([
    video('allemand', 'de', 'DE'),
    video('coreenne', 'ko', 'KR'),
    video('anglaise', 'en', 'GB'),
    video('extrait-us', 'en', 'US', 'Clip'),
    video('annonce-us', 'en', 'US'),
    video('extrait-fr', 'fr', 'FR', 'Clip'),
    video('fan-fr', 'fr', 'FR', 'Trailer', false),
    video('annonce-fr', 'fr', 'FR'),
    { ...video('ailleurs', 'fr', 'FR'), site: 'Vimeo' },
  ], 'ko')
  assert.deepEqual(sorted.map(({ id }) => id), [
    'annonce-fr', 'fan-fr', 'extrait-fr', 'annonce-us', 'extrait-us', 'anglaise', 'coreenne', 'allemand',
  ])
})

test('a rating without any vote is not one', () => {
  assert.equal(readSheet({ vote_average: 9, vote_count: 0 }).rating, 0)
})

test('asks once, forgets a failure, and knows what does not exist', async () => {
  const answers = [new Response('', { status: 500 }), Response.json({ overview: 'Une histoire.' }), new Response('', { status: 404 })]
  let asked = 0
  const titles = new Titles('jeton', async () => answers[asked++]!)
  await assert.rejects(titles.of('film', 1))
  const [first, second] = await Promise.all([titles.of('film', 1), titles.of('film', 1)])
  assert.equal(first?.plot, 'Une histoire.')
  assert.equal(second, first)
  assert.equal(await titles.of('series', 1), null)
  assert.equal(asked, 3)
})

test('only for an open account, and only with a key', async (t) => {
  const service = await startService()
  t.after(service.stop)
  assert.equal((await service.call('/api/title', { kind: 'film', id: 1 })).status, 401)
  const { token } = await service.account('titres@exemple.fr', 'un mot de passe')
  assert.equal((await service.call('/api/title', { kind: 'autre', id: 1 }, bearer(token))).status, 400)
  assert.equal((await service.call('/api/title', { kind: 'film', id: 1 }, bearer(token))).status, 503)
})
