import { ago, duration, h, notice, sureButton } from '../dom.js'
import { seenBy } from '../profiles.js'
import { isKind, isSeen } from '../watched_titles.js'
import { kindTabs, openKind } from './kind_tabs.js'
import { nowSection } from './now.js'
import { openProfile, profilePicker } from './profile_parts.js'

const NOTHING = {
  all: 'Rien pour le moment. Les films et épisodes commencés dans Alpha apparaissent ici.',
  film: 'Aucun film à reprendre.',
  series: 'Aucune série à reprendre.',
}

/** One line per film or series: the last video begun. */
export function latest(watched) {
  const titles = new Map()
  for (const [key, value] of watched) {
    // Marked as seen, never begun.
    if (value.marked) continue
    const known = titles.get(value.title)
    if (!known || value.when > known.when) titles.set(value.title, { key, ...value })
  }
  return [...titles.values()]
    .filter((video) => video.key !== video.title || !isSeen(video))
    .sort((a, b) => b.when - a.when)
}

export function resumeView(state) {
  let entries
  const people = h('div', {})
  const rows = h('div', {})
  list()
  return h('div', {},
    nowSection(state.entries),
    h('header.top', {}, h('div', {},
      h('h1', {}, 'Reprendre'),
      h('p.soft', {}, 'Films et épisodes commencés sur un appareil, à finir sur un autre.'))),
    people, kindTabs(state, list), rows)

  function list() {
    entries = seenBy(state.entries, openProfile(state))
    people.replaceChildren(...[profilePicker(state, list)].filter(Boolean))
    const kind = openKind(state)
    const videos = latest(entries.of('watched')).filter(({ title }) => isKind(kind, title))
    rows.replaceChildren(
      videos.length === 0
        ? h('p.empty', {}, NOTHING[kind])
        : h('ul.rows', {}, videos.map(row)))
  }

  function row(video) {
    return h('li.card.row', {},
      h('div.grow', {},
        h('strong', {}, video.name || 'Titre sans nom'),
        h('p.soft', {}, [`${duration(video.at)} sur ${duration(video.length)}`, ago(video.when), entries.sourceName(video.key)].filter(Boolean).join(', ')),
        h('progress', { max: video.length, value: video.at, 'aria-label': 'Avancement' })),
      h('div.tools', {}, sureButton('Oublier', 'Oublier partout ?', async () => {
        const same = entries.of('watched').filter(([, value]) => value.title === video.title)
        await entries.change('watched', same.map(([key]) => [key, null]))
        notice('Oublié sur tous vos appareils.')
        list()
      })))
  }
}
