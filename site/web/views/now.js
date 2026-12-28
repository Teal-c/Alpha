import { ago, h } from '../dom.js'

const REFRESH = 10_000

const detail = ({ kind, programme, paused }) => [
  paused ? 'En pause' : { live: 'En direct', replay: 'Replay' }[kind],
  programme,
].filter(Boolean).join(', ')

const row = (playing) => h('li.card.row', {},
  h('span.dot', { 'aria-hidden': true }),
  h('div.grow', {},
    h('strong', {}, playing.name),
    detail(playing) && h('p.soft', {}, detail(playing)),
    h('p.soft', {}, `Sur ${playing.device}, commencé ${ago(playing.since)}`)))

/** What the devices play, kept up to date while the page is open. */
export function nowSection(entries) {
  const rows = h('div', { 'aria-live': 'polite' }, h('p.soft', {}, 'Recherche…'))
  let shown = null
  async function refresh() {
    if (!document.hidden) {
      const found = await entries.playing().catch(() => null)
      const text = JSON.stringify(found?.map((one) => [one.device, detail(one), one.name, ago(one.since)]))
      if (text !== shown) {
        shown = text
        rows.replaceChildren(found === null
          ? h('p.soft', {}, 'Le service ne répond pas pour le moment.')
          : found.length === 0
            ? h('p.soft', {}, 'Aucun appareil ne lit quelque chose en ce moment.')
            : h('ul.rows', {}, found.map(row)))
      }
    }
    setTimeout(() => rows.isConnected && refresh(), REFRESH)
  }
  refresh()
  return h('section.now', {},
    h('header.top', {}, h('h1', {}, 'En cours de lecture')),
    rows)
}
