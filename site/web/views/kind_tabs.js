import { h } from '../dom.js'
import { KINDS } from '../watched_titles.js'

/** The kind chosen goes from one page to the other. */
export const openKind = (state) => state.kind ?? 'all'

/** All, films or series. */
export function kindTabs(state, onChange) {
  const buttons = Object.entries(KINDS).map(([kind, label]) =>
    h('button', { type: 'button', onclick: () => { state.kind = kind; tell(); onChange() } }, label))
  tell()
  return h('div.tabs', { role: 'group', 'aria-label': 'Afficher' }, buttons)

  function tell() {
    for (const [index, kind] of Object.keys(KINDS).entries()) {
      buttons[index].setAttribute('aria-pressed', `${kind === openKind(state)}`)
    }
  }
}
