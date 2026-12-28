import { ago, duration, h, icon, notice, sureButton } from '../dom.js'
import { seenBy } from '../profiles.js'
import { isKind, isSeen, titlesOf } from '../watched_titles.js'
import { kindTabs, openKind } from './kind_tabs.js'
import { openProfile, profilePicker } from './profile_parts.js'

/** Titles shown at first, then at each press on the button. */
const PAGE = 60

const NOTHING = {
  all: 'Rien pour le moment. Les films et épisodes regardés dans Alpha apparaissent ici.',
  film: 'Aucun film pour le moment.',
  series: 'Aucune série pour le moment.',
}

const stateOf = (video) => {
  if (video.marked) return 'marqué comme vu'
  return isSeen(video) ? 'vu en entier' : `arrêté à ${duration(video.at)} sur ${duration(video.length)}`
}

/** "12 épisodes vus, 1 commencé" */
function countOf(videos) {
  const seen = videos.filter(isSeen).length
  const begun = videos.length - seen
  return [
    seen && `${seen} épisode${seen > 1 ? 's' : ''} vu${seen > 1 ? 's' : ''}`,
    begun && (seen ? `${begun} commencé${begun > 1 ? 's' : ''}` : `${begun} épisode${begun > 1 ? 's' : ''} commencé${begun > 1 ? 's' : ''}`),
  ].filter(Boolean).join(', ')
}

const placeOf = ({ season, number }) => season === undefined ? null : `dernier : saison ${season}, épisode ${number}`
const line = (...parts) => h('p.soft', {}, parts.filter(Boolean).join(', '))

export function historyView(state) {
  let entries
  let most = PAGE
  // What is unfolded stays so when the page is drawn again.
  const unfolded = state.unfolded ??= new Set()
  const people = h('div', {})
  const list = h('div', {})
  const restart = () => { most = PAGE; draw() }
  draw()
  return h('div', {},
    h('header.top', {}, h('div', {},
      h('h1', {}, 'Historique'),
      h('p.soft', {}, 'Films et séries regardés sur tous vos appareils, ou marqués comme vus.'))),
    people, kindTabs(state, restart), list)

  function draw() {
    entries = seenBy(state.entries, openProfile(state))
    people.replaceChildren(...[profilePicker(state, restart)].filter(Boolean))
    const kind = openKind(state)
    const titles = titlesOf(entries.of('watched').filter(([, { title }]) => isKind(kind, title)))
    if (titles.length === 0) return list.replaceChildren(h('p.empty', {}, NOTHING[kind]))
    list.replaceChildren(
      h('ul.rows', {}, titles.slice(0, most).map((title) =>
        h('li', {}, title.kind === 'film' ? film(title) : series(title)))),
      ...(titles.length > most
        ? [h('button.more', { type: 'button', onclick: () => { most += PAGE; draw() } }, 'Afficher la suite')]
        : []))
  }

  function remove(videos, label = 'Retirer') {
    return sureButton(label, 'Retirer partout ?', async () => {
      await entries.change('watched', videos.map(({ key }) => [key, null]))
      notice('Retiré de l’historique, sur tous vos appareils.')
      draw()
    })
  }

  function film({ key, name, last, videos }) {
    return h('div.card.row', {},
      h('div.grow', {}, h('strong', {}, name), line(stateOf(last), ago(last.when), entries.sourceName(key))),
      h('div.tools', {}, remove(videos)))
  }

  function series({ key, name, last, videos, seasons }) {
    return fold('details.card.fold', key, [
      h('strong', {}, name),
      line(countOf(videos), placeOf(last), ago(last.when), entries.sourceName(key)),
    ], [
      seasons.map((one) => season(key, one)),
      h('div.actions', {}, remove(videos, 'Retirer la série')),
    ])
  }

  function season(title, { number, episodes }) {
    const name = number === undefined ? 'Autres épisodes' : `Saison ${number}`
    return fold('details.fold.season', `${title} ${number}`, [h('strong', {}, name), line(countOf(episodes))], [
      h('ul.episodes', {}, episodes.map((video) => h('li.row', {},
        h('div.grow', {},
          h('span', {}, video.number === undefined ? video.name || 'Épisode sans nom' : `Épisode ${video.number}`),
          line(stateOf(video), ago(video.when))),
        h('div.tools', {}, remove([video]))))),
      h('div.actions', {}, remove(episodes, number === undefined ? 'Retirer ces épisodes' : 'Retirer la saison')),
    ])
  }

  /** A line that opens on what is under it. */
  function fold(tag, key, head, body) {
    return h(tag, {
      open: unfolded.has(key),
      ontoggle: ({ currentTarget }) => currentTarget.open ? unfolded.add(key) : unfolded.delete(key),
    }, h('summary.row', {}, h('div.grow', {}, head), icon('open')), h('div.inside', {}, body.flat()))
  }
}
