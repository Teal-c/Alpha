import { form, h, notice, passwordField } from '../dom.js'
import { changePassword, removeAccount, signOut } from '../session.js'

export function accountView({ email, leave }) {
  return h('div', {},
    h('header.top', {},
      h('div', {}, h('h1', {}, 'Compte'), h('p.soft', {}, email)),
      h('button', { type: 'button', onclick: async () => { await signOut(); leave() } }, 'Se déconnecter')),
    passwordCard(),
    removeCard())

  function passwordCard() {
    const before = passwordField('Mot de passe actuel', { required: true, autocomplete: 'current-password' })
    const after = passwordField('Nouveau mot de passe', { required: true, minLength: 10, autocomplete: 'new-password' }, '10 caractères au moins.')
    return h('section.card', {},
      h('h2', {}, 'Changer de mot de passe'),
      h('p.soft', {}, 'Vos données restent en place. Vos autres appareils devront se reconnecter.'),
      form({
        fields: [before.box, after.box],
        action: 'Changer le mot de passe',
        busy: 'Changement…',
        submit: async () => {
          await changePassword(email, before.input.value, after.input.value)
          before.input.value = after.input.value = ''
          notice('Mot de passe changé.')
        },
      }))
  }

  function removeCard() {
    const password = passwordField('Mot de passe', { required: true, autocomplete: 'current-password' })
    return h('details.card', {},
      h('summary', {}, 'Supprimer mon compte'),
      h('p.soft', {}, 'Le compte et tout ce qu’il contient disparaissent du serveur, sans retour possible. Vos appareils gardent leur copie.'),
      form({
        fields: [password.box],
        action: 'Supprimer définitivement',
        busy: 'Suppression…',
        danger: true,
        submit: async () => {
          await removeAccount(email, password.input.value)
          leave()
        },
      }))
  }
}
