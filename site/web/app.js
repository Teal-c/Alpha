import { h, icon, notice } from './dom.js'
import { Entries } from './entries.js'
import { resume } from './session.js'
import { accountView } from './views/account.js'
import { adminView } from './views/admin.js'
import { devicesView } from './views/devices.js'
import { historyView } from './views/history.js'
import { profilesView } from './views/profiles.js'
import { resumeView } from './views/resume.js'
import { signView } from './views/sign.js'
import { sourcesView } from './views/sources.js'

const PAGES = {
  sources: ['Sources', sourcesView],
  profils: ['Profils', profilesView],
  reprendre: ['Reprendre', resumeView],
  historique: ['Historique', historyView],
  appareils: ['Appareils', devicesView],
  compte: ['Compte', accountView],
  admin: ['Admin', adminView],
}
const ICONS = { sources: 'sources', profils: 'profiles', reprendre: 'resume', historique: 'history', appareils: 'devices', compte: 'account', admin: 'admin' }
const root = document.getElementById('app')
let state = null

const leave = () => {
  state = null
  history.replaceState(null, '', location.pathname)
  root.replaceChildren(signView(enter))
}

/**
 * Signed out, "/" shows this page; signed in, the front page. Asked by a link
 * from elsewhere, the browser hides the session the first time: once more.
 */
const toFront = () => location.replace(location.search === '?accueil' ? '/espace' : `/?accueil${location.hash}`)

async function enter({ email, admin, vault }) {
  if (location.pathname === '/') return toFront()
  state = { email, admin, entries: new Entries(vault), profile: null, leave }
  root.replaceChildren(h('div.wait', { role: 'status' }, h('img.waiting', { src: '/symbole.svg', alt: '', width: 112, height: 112 }), h('p', {}, 'Ouverture de votre coffre…')))
  await update()
  draw()
}

async function update() {
  try {
    await state?.entries.refresh()
  } catch (problem) {
    if (problem.status === 401) return leave()
    notice(problem.message)
  }
}

const allowed = (name) => name in PAGES && (name !== 'admin' || state?.admin)

/** Pages of before, still in bookmarks. */
const MOVED = { groupes: 'sources' }

/** Opens on what plays, or on the sources while there are none. */
const page = () => {
  const [asked] = location.hash.slice(1).split('/')
  const name = MOVED[asked] ?? asked
  if (allowed(name)) return name
  return state?.entries.of('source').length ? 'reprendre' : 'sources'
}

/** What is open in the page: "#sources/a1" is the source a1. */
const inside = () => {
  const [, asked] = location.hash.slice(1).split('/')
  return asked && decodeURIComponent(asked)
}

function draw() {
  if (!state) return
  const open = page()
  document.title = `${PAGES[open][0]}, Alpha`
  root.replaceChildren(h('div.shell', {},
    h('nav.menu', { 'aria-label': 'Pages' },
      h('a.brand', { href: '/' }, h('img', { src: '/alpha.svg', alt: 'Alpha, accueil du site', width: 944, height: 316 })),
      Object.entries(PAGES).filter(([key]) => allowed(key)).map(([key, [label]]) =>
        h('a', { href: `#${key}`, 'aria-current': key === open ? 'page' : undefined }, icon(ICONS[key]), h('span', {}, label)))),
    h('main', {}, PAGES[open][1](state, inside()))))
}

/** Never under the fingers of someone who types. */
const drawWatched = () => {
  if (['reprendre', 'historique'].includes(page())) draw()
}

// Back from the television: what was watched or marked there meanwhile.
document.addEventListener('visibilitychange', async () => {
  if (document.hidden || !state) return
  await update()
  drawWatched()
})

addEventListener('hashchange', async () => {
  draw()
  await update()
  drawWatched()
  // The groups keep their tab and what is searched.
  if (page() === 'sources') root.querySelector('main').firstChild.dispatchEvent(new Event('fresh'))
})

try {
  const session = await resume()
  session ? await enter(session) : leave()
} catch (problem) {
  root.replaceChildren(h('p.wait', {}, problem.message))
}
