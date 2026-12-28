/*
 * The groups the person hid, under the names the applications use:
 * "#s1/live:Sport". In older accounts they hold for every source: "Sport",
 * "#film:Action". Those are split once one source differs from the others.
 */
const OWN = /^#([^/:]+)\/([^/:]+):(.*)$/s
const OLD_TITLE = /^#(film|series):(.*)$/s

const keyOf = (kind, { source, name }) => `#${source}/${kind}:${name}`
const oldKeyOf = (kind, name) => (kind === 'live' ? name : `#${kind}:${name}`)

export const isHidden = (keys, kind, group) =>
  keys.has(keyOf(kind, group)) || keys.has(oldKeyOf(kind, group.name))

/** What a key is about; without a source, it holds for all of them. */
function read(key) {
  const own = OWN.exec(key)
  if (own) return { source: own[1], kind: own[2], name: own[3] }
  const title = OLD_TITLE.exec(key)
  return title ? { kind: title[1], name: title[2] } : { kind: 'live', name: key }
}

/**
 * The groups of a kind, source by source. A source that sent no list still
 * shows what is hidden there, to be able to show it again.
 */
export function groupsBySource(kind, { sources, lists, keys }) {
  return sources.map(([id, source]) => {
    const parts = lists
      .map(([key, names]) => ({ path: key.split('/'), names }))
      .filter(({ path }) => path[0] === id && path[1] === kind)
      .sort((a, b) => a.path[2] - b.path[2])
    const names = parts.length > 0
      ? parts.flatMap(({ names }) => names)
      : [...keys].map(read).filter((one) => one.kind === kind && (one.source ?? id) === id).map(({ name }) => name)
    return { id, name: source.name, listed: parts.length > 0, groups: [...new Set(names)].map((name) => ({ source: id, name })) }
  }).filter(({ groups }) => groups.length > 0)
}

/** The changes that hide or show [groups], as pairs of a key and a value. */
export function changesFor(kind, groups, hidden, account) {
  const keys = new Set(account.keys)
  for (const group of groups) {
    if (isHidden(keys, kind, group) === hidden) continue
    if (hidden) {
      keys.add(keyOf(kind, group))
      continue
    }
    if (keys.delete(oldKeyOf(kind, group.name))) {
      const lists = Object.fromEntries(groupsBySource(kind, account).map((one) => [one.id, one]))
      for (const [id] of account.sources) {
        const mayHave = !lists[id]?.listed || lists[id].groups.some(({ name }) => name === group.name)
        if (mayHave) keys.add(keyOf(kind, { source: id, name: group.name }))
      }
    }
    keys.delete(keyOf(kind, group))
  }
  return difference(account.keys, keys)
}

/** Before a source is added: what was hidden was hidden in the others. */
export function splitChanges(sources, before) {
  if (sources.length === 0) return []
  const keys = new Set([...before].flatMap((key) => {
    const { source, kind, name } = read(key)
    return source ? [key] : sources.map(([id]) => keyOf(kind, { source: id, name }))
  }))
  return difference(before, keys)
}

const difference = (before, after) => [
  ...[...before].filter((key) => !after.has(key)).map((key) => [key, null]),
  ...[...after].filter((key) => !before.has(key)).map((key) => [key, true]),
]
