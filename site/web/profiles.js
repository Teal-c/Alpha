/*
 * The profiles of the account. The first one has the entries the account had
 * before there were profiles, under the same names: an older application goes
 * on with it and leaves the others alone. The entries of another profile are
 * called "@id/favourite". The same rules are in the application:
 * tv/app/lib/core/profiles.dart.
 */
import { splitChanges } from './hidden_groups.js'

export const MAIN = 'main'
export const MOST = 8
export const TONES = 6

/** What each profile has for itself. All the rest is shared. */
const PERSONAL = [
  'favourite', 'favouriteOrder', 'hiddenGroup', 'shownGroup', 'hiddenChannel', 'history', 'recentDates', 'playedAt', 'list', 'watched',
]

const collectionOf = (profile, collection) =>
  profile === MAIN || !PERSONAL.includes(collection) ? collection : `@${profile}/${collection}`

/** When the code of a profile is asked for: "leave" when nothing says it. */
export const USES = { enter: 'Pour entrer', leave: 'Pour sortir', both: 'Pour entrer et sortir' }

/**
 * "picked": only the ticked groups are shown, instead of all but the hidden
 * ones. It is written "child", its older name.
 */
const read = (id, { name = 'Profil', tone = 0, child = false, code, asks = 'leave' }) =>
  ({ id, name, tone, picked: child, code, asks: asks in USES ? asks : 'leave' })

const written = ({ name, tone, picked, code, asks }) =>
  ({ name, child: picked, tone, ...(code && { code, asks }) })

/** The first one, then the others from the oldest. */
export function profilesOf(entries) {
  const saved = new Map(entries.of('profile'))
  const first = read(MAIN, { name: 'Principal', ...saved.get(MAIN) })
  saved.delete(MAIN)
  const others = [...saved].sort(([a], [b]) => (a < b ? -1 : 1))
    .map(([id, value]) => read(id, value))
  return [first, ...others]
}

export const isCode = (text) => /^\d{4}$/.test(text)

/** The entries as one profile sees them. */
export const seenBy = (entries, { id }) => ({
  of: (collection) => entries.of(collectionOf(id, collection)),
  change: (collection, changes) => entries.change(collectionOf(id, collection), changes),
  sourceName: (key) => entries.sourceName(key),
})

export const saveProfile = (entries, profile) =>
  entries.change('profile', [[profile.id, written(profile)]])

/** A new one starts with the groups hidden in the first profile. */
export async function addProfile(entries, { name, picked, code, asks }) {
  const profiles = profilesOf(entries)
  const id = Date.now().toString(36)
  const used = profiles.map(({ tone }) => tone)
  const tone = [...Array(TONES).keys()].find((one) => !used.includes(one)) ?? profiles.length % TONES
  const profile = { id, name, picked, tone, code, asks }
  await saveProfile(entries, profile)
  // Source by source: a source added later has nothing hidden.
  const hidden = new Set(entries.of('hiddenGroup').map(([key]) => key))
  for (const [key, value] of splitChanges(entries.of('source'), hidden)) {
    value === null ? hidden.delete(key) : hidden.add(key)
  }
  await seenBy(entries, profile).change('hiddenGroup', [...hidden].map((key) => [key, true]))
  return profile
}

export async function removeProfile(entries, { id }) {
  if (id === MAIN) return
  for (const collection of PERSONAL) {
    const name = collectionOf(id, collection)
    await entries.change(name, entries.of(name).map(([key]) => [key, null]))
  }
  await entries.change('profile', [[id, null]])
}
