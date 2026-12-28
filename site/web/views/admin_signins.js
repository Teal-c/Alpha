import { get } from '../api.js'
import { h, notice } from '../dom.js'

const WORDS = {
  login: { ok: 'Connexion', refused: 'Échec de connexion', locked: 'Échec, bloqué 15 min' },
  password: { ok: 'Mot de passe changé', refused: 'Échec au changement de mot de passe', locked: 'Échec, bloqué 15 min' },
  remove: { ok: 'Compte supprimé', refused: 'Échec à la suppression du compte', locked: 'Échec, bloqué 15 min' },
}
const when = new Intl.DateTimeFormat('fr-FR', { day: '2-digit', month: '2-digit', year: 'numeric', hour: '2-digit', minute: '2-digit', second: '2-digit' })

const line = ({ at, email, action, outcome, device, kind, address, known }) => h('tr', {},
  h('td', { 'data-label': 'Date' }, when.format(at)),
  h(outcome === 'ok' ? 'td' : 'td.failed', { 'data-label': 'Résultat' }, WORDS[action]?.[outcome] ?? outcome),
  h('td', { 'data-label': 'Adresse e-mail' }, email, !known && h('small', {}, 'compte inconnu')),
  h('td', { 'data-label': 'Appareil' }, device, h('small', {}, kind === 'web' ? 'site' : 'application')),
  h('td', { 'data-label': 'Adresse IP' }, address))

/** Who signed in, and who failed to. */
export function signinsTab() {
  let failures = false
  let last = null
  const body = h('tbody', {})
  const empty = h('p.empty', { hidden: true })
  const more = h('button', { type: 'button', onclick: () => load(true) }, 'Voir les plus anciennes')
  const filters = h('div.tabs', { role: 'group', 'aria-label': 'Lignes affichées' },
    [['Toutes', false], ['Échecs seulement', true]].map(([label, value]) =>
      h('button', { type: 'button', onclick: () => { failures = value; load() } }, label)))
  load()
  return h('div', {},
    h('p.soft.intro', {}, 'Après 5 échecs, la même adresse IP est bloquée pendant 15 minutes. Les lignes sont gardées 90 jours.'),
    filters,
    h('table.log', {},
      h('thead', {}, h('tr', {}, ['Date', 'Résultat', 'Adresse e-mail', 'Appareil', 'Adresse IP'].map((name) => h('th', { scope: 'col' }, name)))),
      body),
    empty, more)

  async function load(older = false) {
    [...filters.children].forEach((button, index) => button.setAttribute('aria-pressed', String(Boolean(index) === failures)))
    const asked = failures
    const query = new URLSearchParams({ failures: failures ? '1' : '0', ...(older && { before: last }) })
    try {
      const page = await get(`/api/admin/signins?${query}`)
      if (asked !== failures) return
      last = page.lines.at(-1)?.id ?? last
      older ? body.append(...page.lines.map(line)) : body.replaceChildren(...page.lines.map(line))
      more.hidden = !page.more
      empty.hidden = body.childElementCount > 0
      empty.textContent = failures ? 'Aucun échec pour le moment.' : 'Aucune connexion pour le moment.'
    } catch (problem) {
      notice(problem.message)
    }
  }
}
