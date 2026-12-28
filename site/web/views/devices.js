import { get, post } from '../api.js'
import { ago, h, notice, sureButton } from '../dom.js'
import { networkCard } from './network.js'

const SYSTEMS = {
  windows: ['Windows', 'Ouvrez le fichier téléchargé et suivez l’installation. Si Windows affiche « Windows a protégé votre ordinateur », choisissez « Informations complémentaires », puis « Exécuter quand même ».'],
  android: ['Android', `Téléphone et télévision, même fichier. Sur un téléphone : ouvrez cette page dessus, puis le fichier téléchargé. Sur une box ou une télévision : installez Downloader (AFTVnews) depuis le Play Store, tapez-y ${location.host}/android, puis choisissez « Installer ».`],
  linux: ['Linux', 'La première fois, Flatpak télécharge aussi environ 600 Mo de composants communs. Ouvrez un terminal et collez cette ligne :', `flatpak install --user --from ${location.origin}/linux`],
}

/** The application to download, for each system with a published version. */
async function downloads(box) {
  const found = await Promise.all(Object.entries(SYSTEMS).map(async ([system, [name, help, command]]) => {
    const response = await fetch(`/versions/${system}.json`)
    if (!response.ok) return null
    const { version, file, size } = JSON.parse((await response.json()).payload)
    const about = h('p.soft', {}, `Version ${version}, ${Math.round(size / 1e6)} Mo. ${help}`)
    if (command) return h('div.download', {}, h('h3', {}, `Alpha pour ${name}`), about, h('p.command', {}, command))
    return h('div.download', {},
      h('a.button.main', { href: `/versions/${file}`, download: file }, `Télécharger pour ${name}`),
      about)
  }))
  box.replaceChildren(...found.filter(Boolean))
}

export function devicesView({ entries }) {
  const files = h('div', {})
  downloads(files).catch(() => {})
  const rows = h('ul.rows', {})
  load().catch((problem) => notice(problem.message))
  return h('div', {},
    h('header.top', {}, h('h1', {}, 'Appareils')),
    rows,
    networkCard(entries),
    h('section.card.help', {},
      h('h2', {}, 'Ajouter un appareil'),
      h('p.soft', {}, 'Ouvrez Alpha dessus et connectez-vous avec la même adresse et le même mot de passe.'),
      files))

  async function load() {
    const { devices } = await get('/api/devices')
    rows.replaceChildren(...devices.map((device) => h('li.card.row', {},
      h('div.grow', {},
        h('strong', {}, device.device),
        h('p.soft', {}, device.current ? 'Cette page' : `${device.kind === 'web' ? 'Navigateur' : 'Application'}, vu ${ago(device.seenAt)}`)),
      !device.current && h('div.tools', {}, sureButton('Déconnecter', 'Déconnecter ?', async () => {
        await post('/api/devices/remove', { id: device.id })
        await load()
      })))))
  }
}
