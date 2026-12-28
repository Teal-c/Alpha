import assert from 'node:assert/strict'
import { test } from 'node:test'
// @ts-ignore: modules of the pages.
import { addProfile, isCode, profilesOf, removeProfile, saveProfile, seenBy } from '../web/profiles.js'

/** The entries of an account, without the network. */
function account(start: [string, string, unknown][]) {
  const all = new Map<string, Map<string, unknown>>()
  const entries = {
    of: (collection: string) => [...(all.get(collection) ?? new Map())],
    sourceName: () => undefined,
    change: async (collection: string, changes: [string, unknown][]) => {
      if (!all.has(collection)) all.set(collection, new Map())
      for (const [key, value] of changes) {
        value === null ? all.get(collection)!.delete(key) : all.get(collection)!.set(key, value)
      }
    },
  }
  for (const [collection, key, value] of start) entries.change(collection, [[key, value]])
  return { all, entries }
}

test('an account without profiles has one, with everything it had', () => {
  const { entries } = account([['favourite', 'a/1', true]])
  const [first, ...others] = profilesOf(entries)
  assert.equal(others.length, 0)
  assert.equal(first.picked, false)
  assert.deepEqual(seenBy(entries, first).of('favourite'), [['a/1', true]])
})

test('each profile has its own choices, the sources are shared', async () => {
  const { all, entries } = account([
    ['source', 'a', { name: 'Maison' }], ['favourite', 'a/1', true], ['hiddenGroup', 'Info', true],
  ])
  const adult = await addProfile(entries, { name: 'Camille', picked: false })
  await new Promise((next) => setTimeout(next, 5))
  const child = await addProfile(entries, { name: 'Léo', picked: true, code: '0420', asks: 'both' })
  const profiles = profilesOf(entries)
  assert.deepEqual(profiles.map(({ name }: any) => name), ['Principal', 'Camille', 'Léo'])
  assert.equal(new Set(profiles.map(({ tone }: any) => tone)).size, 3)

  // Both start with the same hidden groups, and nothing ticked.
  assert.deepEqual(seenBy(entries, adult).of('hiddenGroup'), [['#a/live:Info', true]])
  assert.deepEqual(seenBy(entries, child).of('hiddenGroup'), [['#a/live:Info', true]])
  assert.deepEqual(seenBy(entries, child).of('shownGroup'), [])
  // As the application reads it: "child" is the older name.
  assert.deepEqual(all.get('profile')!.get(adult.id), { name: 'Camille', child: false, tone: 1 })
  assert.deepEqual(all.get('profile')!.get(child.id), { name: 'Léo', child: true, tone: 2, code: '0420', asks: 'both' })
  assert.deepEqual(seenBy(entries, child).of('source').length, 1)
  await seenBy(entries, adult).change('favourite', [['a/2', true]])
  assert.deepEqual(all.get(`@${adult.id}/favourite`), new Map([['a/2', true]]))
  assert.deepEqual(entries.of('favourite'), [['a/1', true]])

  await saveProfile(entries, { ...adult, name: 'Cam' })
  assert.equal(profilesOf(entries)[1].name, 'Cam')
  await removeProfile(entries, adult)
  assert.deepEqual(profilesOf(entries).map(({ name }: any) => name), ['Principal', 'Léo'])
  assert.equal(seenBy(entries, adult).of('favourite').length + seenBy(entries, adult).of('hiddenGroup').length, 0)
  assert.deepEqual(entries.of('favourite'), [['a/1', true]])
})

test('the first profile stays', async () => {
  const { entries } = account([['favourite', 'a/1', true]])
  await removeProfile(entries, profilesOf(entries)[0])
  assert.equal(entries.of('favourite').length, 1)
  await saveProfile(entries, { ...profilesOf(entries)[0], picked: true, code: '1234', asks: 'enter' })
  const { picked, code, asks } = profilesOf(entries)[0]
  assert.deepEqual({ picked, code, asks }, { picked: true, code: '1234', asks: 'enter' })
  await saveProfile(entries, { ...profilesOf(entries)[0], code: undefined })
  assert.equal(profilesOf(entries)[0].code, undefined)
  assert.ok(isCode('0420') && !isCode('42') && !isCode('12a4'))
})
