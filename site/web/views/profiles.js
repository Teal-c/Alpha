import { field, form, h, icon, notice, segments, sureButton } from '../dom.js'
import { addProfile, isCode, MAIN, MOST, profilesOf, removeProfile, saveProfile, USES } from '../profiles.js'
import { avatar } from './profile_parts.js'

const USE_HELP = {
  enter: 'Demandé quand on ouvre ce profil dans Alpha.',
  leave: 'Demandé quand on quitte ce profil dans Alpha, et pour ouvrir ses réglages.',
  both: 'Demandé quand on ouvre ce profil dans Alpha, quand on le quitte, et pour ouvrir ses réglages.',
}
const GROUPS = [['Tout sauf les masqués', false], ['Seulement les cochés', true]]
const GROUPS_HELP = {
  false: 'Un nouveau groupe de la source s’affiche.',
  true: 'Rien n’est visible tant qu’aucun groupe n’est coché. Un nouveau groupe de la source reste caché.',
}

export function profilesView(state) {
  const { entries } = state
  const page = h('div', {})
  list()
  return page

  function list() {
    const profiles = profilesOf(entries)
    page.replaceChildren(...[
      h('header.top', {},
        h('div', {},
          h('h1', {}, 'Profils'),
          h('p.soft', {}, 'Chacun a ses favoris, son historique, sa liste et ses groupes. Les sources sont communes.')),
        profiles.length < MOST && h('button.main', { type: 'button', onclick: () => edit() }, icon('plus'), 'Ajouter')),
      h('ul.rows', {}, profiles.map(row)),
      h('p.soft.note', {}, 'Alpha demande qui regarde à chaque ouverture, dès qu’il y a deux profils.'),
    ].filter(Boolean))
  }

  function row(profile) {
    return h('li.card.row', {},
      avatar(profile),
      h('div.grow', {},
        h('strong', {}, profile.name),
        h('p.soft', {}, [
          profile.picked ? 'Groupes cochés seulement' : 'Tous les groupes sauf les masqués',
          profile.code ? `code ${USES[profile.asks].toLowerCase()}` : 'sans code',
        ].join(', '))),
      h('div.tools', {},
        h('button', { type: 'button', onclick: () => groupsOf(profile) }, 'Ses groupes'),
        h('button', { type: 'button', onclick: () => edit(profile) }, 'Modifier'),
        profile.id !== MAIN && sureButton('Supprimer', 'Supprimer partout ?', async () => {
          await removeProfile(entries, profile)
          notice(`${profile.name} est supprimé, avec ses favoris et son historique.`)
          list()
        })))
  }

  /** Straight to the only source there is. */
  function groupsOf(profile) {
    state.profile = profile.id
    const sources = entries.of('source')
    location.hash = sources.length === 1 ? `sources/${encodeURIComponent(sources[0][0])}` : 'sources'
  }

  function edit(profile) {
    let picked = profile?.picked ?? false
    let asks = profile?.asks ?? 'leave'
    const name = field('Nom', { value: profile?.name ?? '', required: true, maxLength: 24 })
    const groupsHelp = h('p.soft', {})
    const useHelp = h('p.soft', {})
    const code = field('Code à 4 chiffres (facultatif)', {
      value: profile?.code ?? '', inputMode: 'numeric', maxLength: 4, pattern: '[0-9]{4}', title: '4 chiffres',
      autocomplete: 'off', oninput: () => { use.hidden = !code.input.value },
    }, 'Laissez vide pour ne rien demander.')
    const use = h('div', { hidden: !profile?.code },
      segments('Code demandé', Object.entries(USES).map(([key, label]) => [label, key]), asks, (value) => {
        asks = value
        useHelp.textContent = USE_HELP[value]
      }), useHelp)
    page.replaceChildren(h('section.card', {},
      h('h2', {}, profile ? 'Modifier le profil' : 'Ajouter un profil'),
      form({
        fields: [
          name.box,
          segments('Groupes affichés', GROUPS, picked, (value) => {
            picked = value
            groupsHelp.textContent = GROUPS_HELP[value]
          }),
          groupsHelp, code.box, use,
        ],
        action: profile ? 'Enregistrer' : 'Ajouter le profil',
        busy: 'Chiffrement…',
        cancel: list,
        submit: async () => {
          const chosen = name.input.value.trim()
          const digits = code.input.value.trim()
          if (!chosen) throw new Error('Donnez un nom à ce profil.')
          if (digits && !isCode(digits)) throw new Error('Le code a 4 chiffres.')
          const next = { name: chosen, picked, code: digits || undefined, asks }
          const saved = profile ? { ...profile, ...next } : await addProfile(entries, next)
          if (profile) await saveProfile(entries, saved)
          if (!picked || profile?.picked) return list()
          notice(`Cochez maintenant les groupes de ${chosen}.`)
          groupsOf(saved)
        },
      })))
    name.input.focus()
  }
}
