import { h } from '../dom.js'
import { profilesOf } from '../profiles.js'

export const avatar = ({ name, tone }) =>
  h(`span.avatar.tone-${tone}`, { 'aria-hidden': 'true' }, [...name.trim()][0]?.toUpperCase() ?? '?')

/** The profile chosen in these pages; the first one when it is gone. */
export function openProfile(state) {
  const profiles = profilesOf(state.entries)
  return profiles.find(({ id }) => id === state.profile) ?? profiles[0]
}

/** Nothing to choose with a single profile. */
export function profilePicker(state, onChange) {
  const profiles = profilesOf(state.entries)
  if (profiles.length < 2) return null
  const open = openProfile(state)
  return h('div.people', { role: 'group', 'aria-label': 'Profil' }, profiles.map((profile) =>
    h('button', {
      type: 'button',
      'aria-pressed': `${profile.id === open.id}`,
      onclick: () => {
        state.profile = profile.id
        onChange()
      },
    }, avatar(profile), profile.name)))
}
