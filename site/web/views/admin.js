import { h } from '../dom.js'
import { accountsTab } from './admin_accounts.js'
import { signinsTab } from './admin_signins.js'

const TABS = { comptes: ['Comptes', accountsTab], connexions: ['Connexions', signinsTab] }

/** Only shown to the administrator; the service checks it at each call. */
export function adminView(state, asked) {
  const open = asked in TABS ? asked : 'comptes'
  return h('div', {},
    h('header.top', {}, h('h1', {}, 'Administration')),
    h('nav.tabs', { 'aria-label': 'Administration' }, Object.entries(TABS).map(([key, [label]]) =>
      h('a.button', { href: `#admin/${key}`, 'aria-current': key === open ? 'page' : undefined }, label))),
    TABS[open][1](state))
}
