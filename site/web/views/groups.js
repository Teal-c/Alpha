import { h, notice } from '../dom.js'
import { changesFor, groupsBySource, isHidden } from '../hidden_groups.js'
import { seenBy } from '../profiles.js'
import { openProfile, profilePicker } from './profile_parts.js'

const KINDS = { live: 'TV', film: 'Films', series: 'Séries' }
const simple = (text) => text.normalize('NFD').replace(/\p{M}/gu, '').toLowerCase()

/** The groups of one source, for one profile after the other. */
export function groupsSection(state, sourceId) {
  const { entries } = state
  const source = entries.of('source').find(([id]) => id === sourceId)[1]
  // A playlist only has channels.
  const kinds = Object.entries(KINDS).filter(([key]) => source.kind === 'xtream' || key === 'live')
  let kind = 'live'
  let query = ''
  const people = h('div', {})
  const rule = h('p.soft', {})
  const tabs = h('div.tabs', { role: 'group', 'aria-label': 'Type de groupes' })
  const search = h('input', {
    type: 'search',
    placeholder: 'Chercher un groupe',
    'aria-label': 'Chercher un groupe',
    oninput: () => { query = simple(search.value); draw() },
  })
  const list = h('div', {})
  draw()
  const view = h('section.groups', {}, h('h2', {}, 'Groupes affichés'), rule, people, tabs, search, list)
  view.addEventListener('fresh', draw)
  return view

  /** Each way of choosing has its own list: changing it loses nothing. */
  function choices() {
    const profile = openProfile(state)
    const collection = profile.picked ? 'shownGroup' : 'hiddenGroup'
    const mine = seenBy(entries, profile)
    const account = {
      sources: entries.of('source'),
      lists: entries.of('groupNames'),
      keys: new Set(mine.of(collection).map(([key]) => key)),
    }
    return {
      account,
      shows: (group) => isHidden(account.keys, kind, group) === profile.picked,
      /** True when it was kept by the account. */
      show: async (groups, shown) => {
        try {
          await mine.change(collection, changesFor(kind, groups, shown === profile.picked, account))
          return true
        } catch (problem) {
          notice(problem.message)
          return false
        }
      },
    }
  }

  function draw() {
    const profile = openProfile(state)
    people.replaceChildren(...[profilePicker(state, draw)].filter(Boolean))
    rule.textContent = profile.picked
      ? 'Seuls les groupes cochés s’affichent. Un nouveau groupe de la source reste caché.'
      : 'Seuls les groupes cochés s’affichent. Un nouveau groupe de la source s’affiche aussi.'
    tabs.hidden = kinds.length < 2
    tabs.replaceChildren(...kinds.map(([key, label]) =>
      h('button', { type: 'button', 'aria-pressed': `${key === kind}`, onclick: () => { kind = key; draw() } }, label)))
    const groups = groupsBySource(kind, choices().account).find(({ id }) => id === sourceId)?.groups ?? []
    const found = groups.filter(({ name }) => simple(name).includes(query))
    search.hidden = groups.length === 0
    list.replaceChildren(...(groups.length === 0
      ? [h('p.empty', {}, 'Pas encore de liste. Ouvrez Alpha sur un de vos appareils : il l’enverra en moins de deux minutes.')]
      : found.length === 0
        ? [h('p.empty', {}, 'Aucun groupe à ce nom.')]
        : boxes(groups, found)))
  }

  function boxes(groups, found) {
    const count = h('p.soft', { 'aria-live': 'polite' })
    const every = async (shown) => { await choices().show(found, shown); draw() }
    const { shows } = choices()
    say()
    return [
      h('div.bar', {}, count, h('div.tools', {},
        h('button', { type: 'button', onclick: () => every(true) }, 'Tout afficher'),
        h('button', { type: 'button', onclick: () => every(false) }, 'Tout masquer'))),
      h('ul.checks', {}, found.map((group) => h('li', {}, h('label', {},
        h('input', {
          type: 'checkbox',
          checked: shows(group),
          onchange: (event) => toggle(group, event.target),
        }),
        h('span', {}, group.name))))),
    ]

    /** The line stays in place: redrawn, it would lose the keys and the scroll. */
    async function toggle(group, box) {
      box.disabled = true
      if (!await choices().show([group], box.checked)) box.checked = !box.checked
      box.disabled = false
      say()
    }

    function say() {
      const shown = groups.filter(choices().shows).length
      count.textContent = `${shown} affiché${shown > 1 ? 's' : ''} sur ${groups.length}`
    }
  }
}
