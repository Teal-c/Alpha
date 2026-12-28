// Which DNS the applications use, for the whole account: the primary one, then
// the secondary one, as "cloudflare" or "cloudflare,fdn". The same rules are in
// the application: tv/app/lib/core/network/name_server.dart.

/** What is kept when each device uses its own. */
export const DEVICE = 'device'

export const SERVICES = {
  cloudflare: 'Cloudflare',
  google: 'Google',
  fdn: 'FDN',
  quad9: 'Quad9',
}

const V4 = /^(?:(?:25[0-5]|2[0-4]\d|1\d\d|[1-9]?\d)(?:\.(?!$)|$)){4}$/

export function isAddress(text) {
  if (V4.test(text)) return true
  return /^[\da-f:.]+$/i.test(text) && text.includes(':') && URL.canParse(`http://[${text}]`)
}

/** The DNS chosen, primary first; none for that of the device. What only a newer application knows is left out. */
export function dnsOf(entries) {
  const [[, saved] = []] = entries.of('dns')
  const known = String(saved ?? '').split(',').filter((name) => Object.hasOwn(SERVICES, name) || isAddress(name))
  return [...new Set(known)].slice(0, 2)
}

/** Never removed: the DNS of the device is a choice too. */
export const saveDns = (entries, names) =>
  entries.change('dns', [['', [...new Set(names)].join(',') || DEVICE]])
