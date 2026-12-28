import { DEVICE, dnsOf, isAddress, saveDns, SERVICES } from '../dns.js'
import { field, form, h, notice, selectField } from '../dom.js'

const OTHER = 'other'
const CHOICES = [
  [DEVICE, 'Automatique (celui de l’appareil)'],
  ...Object.entries(SERVICES),
  [OTHER, 'Autre adresse'],
]

/** One DNS to choose: a service, or an address to type. */
function dnsField(label, onChange) {
  const { box: choice, input: select } = selectField(label, CHOICES, { onchange: () => { show(); onChange() } })
  const address = field(`Adresse du ${label}`, { placeholder: '192.168.1.1', maxLength: 45, oninput: onChange })
  const box = h('div.dns', {}, choice, address.box)
  return { box, select, set, value }

  function set(name) {
    const typed = name !== undefined && !(name in SERVICES)
    select.value = typed ? OTHER : name ?? DEVICE
    address.input.value = typed ? name : ''
    show()
  }

  function show() {
    address.box.hidden = select.value !== OTHER
  }

  /** Undefined for the DNS of the device. */
  function value() {
    if (select.value !== OTHER) return select.value === DEVICE ? undefined : select.value
    const typed = address.input.value.trim()
    if (!isAddress(typed)) throw new Error(`${label} : cette adresse n’est pas reconnue. Exemple : 192.168.1.1`)
    return typed
  }
}

/** The DNS of every device of the account. */
export function networkCard(entries) {
  let touched = false
  const change = () => { touched = true; together() }
  const primary = dnsField('DNS primaire', change)
  const secondary = dnsField('DNS secondaire', change)
  show()
  // It may have been changed from the television since.
  entries.refresh().then(() => touched || show()).catch(() => {})

  return h('section.card', {},
    h('h2', {}, 'Réseau'),
    form({
      fields: [primary.box, secondary.box],
      action: 'Enregistrer',
      busy: 'Chiffrement…',
      submit: async () => {
        const first = primary.value()
        const names = first ? [first, secondary.value()].filter(Boolean) : []
        if (names.length === 2 && names[0] === names[1]) throw new Error('Choisissez un DNS secondaire différent du primaire.')
        await saveDns(entries, names)
        touched = false
        notice('Enregistré.')
      },
    }))

  function show() {
    const [first, second] = dnsOf(entries)
    primary.set(first)
    secondary.set(second)
    together()
  }

  /** The secondary one only counts after a primary one, and is another. */
  function together() {
    const first = primary.select.value
    secondary.box.hidden = first === DEVICE
    for (const option of secondary.select.options) option.disabled = option.value in SERVICES && option.value === first
    if (secondary.select.selectedOptions[0].disabled) secondary.set(undefined)
  }
}
