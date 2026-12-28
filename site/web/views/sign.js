import { field, form, h, passwordField } from '../dom.js'
import { signIn } from '../session.js'

export function signView(onOpen) {
  const email = field('Adresse e-mail', { type: 'email', required: true, autocomplete: 'username', autofocus: true })
  const password = passwordField('Mot de passe', { required: true, autocomplete: 'current-password' })
  return h('main.sign', {},
    h('h1.brand', {}, h('a', { href: '/' }, h('img', { src: '/alpha.svg', alt: 'Alpha, accueil', width: 944, height: 316 }))),
    h('section.card', {},
      h('h2', {}, 'Se connecter'),
      form({
        fields: [email.box, password.box],
        action: 'Se connecter',
        busy: 'Connexion…',
        submit: async () => onOpen(await signIn(email.input.value.trim().toLowerCase(), password.input.value)),
      })))
}
