import { field, form, h, notice, passwordField } from '../dom.js'
import { splitChanges } from '../hidden_groups.js'
import { fromLink } from '../source_link.js'

const newId = () => (Date.now() * 1000 + Math.floor(Math.random() * 1000)).toString(36)

/** Adds a source, or changes [source]. Without [onCancel], it is the first. */
export function sourceForm({ entries, id = newId(), source, onDone, onCancel }) {
  let kind = source?.kind ?? 'xtream'
  const name = field('Nom', { value: source?.name ?? '', required: true, placeholder: 'Salon, Maison…' })
  const location = field('Adresse du serveur', { value: source?.location ?? '', required: true, inputMode: 'url' })
  const username = field('Identifiant', { value: source?.username ?? '' })
  const password = passwordField('Mot de passe', { value: source?.password ?? '', autocomplete: 'new-password' })
  const guide = field('Adresse du guide XMLTV (facultatif)', { value: source?.guideUrl ?? '', inputMode: 'url' })
  const kinds = [['xtream', 'Xtream'], ['m3uUrl', 'Lien M3U']].map(([value, label]) =>
    h('button', { type: 'button', onclick: () => choose(value) }, label))
  const tip = h('p.tip', { hidden: true }, 'Lien reconnu : l’adresse, l’identifiant et le mot de passe sont remplis.')

  location.input.addEventListener('input', () => {
    const found = fromLink(location.input.value)
    if (!found) return
    choose('xtream')
    location.input.value = found.location
    username.input.value = found.username
    password.input.value = found.password
    tip.hidden = false
  })
  choose(kind)

  return h('section.card', {},
    h('h2', {}, source ? 'Modifier la source' : 'Ajouter une source'),
    form({
      fields: [
        h('div.segments', { role: 'group', 'aria-label': 'Type de source' }, kinds),
        h('p.soft', {}, 'Vous avez reçu un lien complet ? Collez-le dans l’adresse, le reste se remplit.'),
        name.box, location.box, tip, username.box, password.box, guide.box,
      ],
      action: source ? 'Enregistrer' : 'Ajouter la source',
      busy: 'Chiffrement…',
      cancel: onCancel,
      submit: async () => {
        const xtream = kind === 'xtream'
        // Its groups are all new: nothing chosen before is about them.
        if (!source) {
          const hidden = new Set(entries.of('hiddenGroup').map(([key]) => key))
          await entries.change('hiddenGroup', splitChanges(entries.of('source'), hidden))
        }
        await entries.change('source', [[id, {
          name: name.input.value.trim(),
          kind,
          location: location.input.value.trim(),
          username: xtream ? username.input.value.trim() : '',
          password: xtream ? password.input.value : '',
          guideUrl: guide.input.value.trim(),
        }]])
        notice('Enregistrée. Alpha la vérifiera à sa prochaine ouverture.')
        onDone()
      },
    }))

  function choose(value) {
    kind = value
    const xtream = value === 'xtream'
    kinds.forEach((button, index) => button.setAttribute('aria-pressed', String((index === 0) === xtream)))
    location.box.firstChild.textContent = xtream ? 'Adresse du serveur' : 'Adresse de la playlist'
    for (const { box, input } of [username, password]) {
      box.hidden = !xtream
      input.required = xtream
    }
  }
}
