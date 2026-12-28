import { h, icon, notice, sureButton } from '../dom.js'
import { groupsSection } from './groups.js'
import { sourceForm } from './source_form.js'

function host(location) {
  try {
    return new URL(location.includes('://') ? location : `http://${location}`).host
  } catch {
    return 'Adresse à vérifier'
  }
}

const describe = ({ kind, location, username }) =>
  kind === 'xtream' ? `Xtream, ${host(location)}, ${username}` : `Playlist M3U, ${host(location)}`

const linkTo = (id) => `#sources/${encodeURIComponent(id)}`

/** The list, or the page of the source [id]. */
export function sourcesView(state, id) {
  const { entries } = state
  const page = h('div', {})
  const chosen = () => entries.of('source').find(([key]) => key === id)
  chosen() ? one() : list()
  page.addEventListener('fresh', () => page.querySelector('.groups')?.dispatchEvent(new Event('fresh')))
  return page

  function list() {
    const sources = entries.of('source')
    page.replaceChildren(
      h('header.top', {},
        h('div', {}, h('h1', {}, 'Sources'), h('p.soft', {}, 'Ouvrez une source pour choisir ses groupes ou la modifier.')),
        sources.length > 0 && h('button.main', { type: 'button', onclick: () => add(list) }, icon('plus'), 'Ajouter')),
      sources.length === 0
        ? sourceForm({ entries, onDone: list })
        : h('ul.rows', {}, sources.map(([key, source]) => h('li', {},
          h('a.card.row', { href: linkTo(key) },
            h('div.grow', {}, h('strong', {}, source.name), h('p.soft', {}, describe(source))),
            icon('open'))))),
    )
  }

  function add(back) {
    page.replaceChildren(sourceForm({ entries, onDone: back, onCancel: back }))
    page.querySelector('input').focus()
  }

  function one() {
    const [, source] = chosen()
    page.replaceChildren(
      h('a.back', { href: '#sources' }, icon('back'), 'Sources'),
      h('header.top', {},
        h('div', {}, h('h1', {}, source.name), h('p.soft', {}, describe(source))),
        h('div.tools', {},
          h('button', { type: 'button', onclick: edit }, 'Modifier'),
          sureButton('Retirer', 'Retirer partout ?', async () => {
            await entries.change('source', [[id, null]])
            notice(`${source.name} est retirée de tous vos appareils.`)
            location.hash = 'sources'
          }))),
      groupsSection(state, id),
    )
  }

  function edit() {
    page.replaceChildren(sourceForm({ entries, id, source: chosen()[1], onDone: one, onCancel: one }))
    page.querySelector('input').focus()
  }
}
