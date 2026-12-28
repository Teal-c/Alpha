import { get, post } from '../api.js'
import { ago, field, form, h, notice, passwordField, sureButton } from '../dom.js'
import { addAccount } from '../session.js'

const LEAST = 10

export function accountsTab({ email: mine }) {
  const rows = h('ul.rows', {})
  load().catch((problem) => notice(problem.message))
  return h('div', {}, addCard(), rows)

  async function load() {
    const { accounts } = await get('/api/admin/accounts')
    rows.replaceChildren(...accounts.map(row))
  }

  function row({ id, email, devices, seenAt }) {
    const used = devices
      ? `${devices} connexion${devices > 1 ? 's' : ''} ouverte${devices > 1 ? 's' : ''}, vu ${ago(seenAt)}`
      : 'Aucun appareil connecté'
    return h('li.card.row', {},
      h('div.grow', {},
        h('strong', {}, email),
        h('p.soft', {}, email === mine ? `Administrateur, ${used}` : used)),
      email !== mine && h('div.tools', {}, sureButton('Supprimer', 'Tout effacer ?', async () => {
        await post('/api/admin/accounts/remove', { id })
        notice('Compte supprimé.')
        await load()
      })))
  }

  function addCard() {
    const email = field('Adresse e-mail', { type: 'email', required: true })
    const password = passwordField('Mot de passe', { required: true, minLength: LEAST, autocomplete: 'new-password' },
      `${LEAST} caractères au moins. Notez-le avant d’ajouter : il ne pourra plus être retrouvé. La personne peut le changer dans la page Compte.`)
    return h('section.card', {},
      h('h2', {}, 'Ajouter un compte'),
      form({
        fields: [email.box, password.box],
        action: 'Ajouter le compte',
        busy: 'Ajout…',
        submit: async () => {
          const address = email.input.value.trim().toLowerCase()
          await addAccount(address, password.input.value)
          email.input.value = password.input.value = ''
          notice(`Compte ajouté pour ${address}.`)
          await load()
        },
      }))
  }
}
