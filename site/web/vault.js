// Everything is sealed here, before it leaves the device. The service only
// sees a proof of the password and unreadable entries.
// The same steps are in the application: lib/core/sync/vault.dart.

export const ITERATIONS = 600_000
const utf8 = new TextEncoder()
const none = new Uint8Array()

export const toBase64 = (bytes) => btoa(Array.from(bytes, (b) => String.fromCharCode(b)).join(''))
export const fromBase64 = (text) => Uint8Array.from(atob(text), (c) => c.charCodeAt(0))
export const randomBytes = (size) => crypto.getRandomValues(new Uint8Array(size))

/** The password gives two keys: one proves it, the other opens the vault. */
export async function passwordKeys(password, salt, iterations) {
  const typed = await crypto.subtle.importKey('raw', utf8.encode(password), 'PBKDF2', false, ['deriveBits'])
  const master = await crypto.subtle.deriveBits(
    { name: 'PBKDF2', hash: 'SHA-256', salt: fromBase64(salt), iterations },
    typed,
    256,
  )
  return {
    authKey: toBase64(await expand(master, 'alpha/auth')),
    wrapKey: await sealing(await expand(master, 'alpha/wrap')),
  }
}

/** What the service keeps for a new password around the same vault. */
export async function newCredentials(password, dataKey) {
  const salt = toBase64(randomBytes(16))
  const { authKey, wrapKey } = await passwordKeys(password, salt, ITERATIONS)
  const wrappedKey = await seal(wrapKey, dataKey, 'alpha/key')
  return { salt, iterations: ITERATIONS, authKey, wrappedKey }
}

export const unwrap = (wrapKey, wrappedKey) => open(wrapKey, wrappedKey, 'alpha/key')

export class Vault {
  constructor(contentKey, idKey) {
    this.contentKey = contentKey
    this.idKey = idKey
  }

  static async from(dataKey) {
    return new Vault(
      await sealing(await expand(dataKey, 'alpha/content')),
      await crypto.subtle.importKey(
        'raw',
        await expand(dataKey, 'alpha/id'),
        { name: 'HMAC', hash: 'SHA-256' },
        false,
        ['sign'],
      ),
    )
  }

  async idOf(collection, key) {
    const mac = await crypto.subtle.sign('HMAC', this.idKey, utf8.encode(`${collection}\n${key}`))
    return Array.from(new Uint8Array(mac).slice(0, 16), (b) => b.toString(16).padStart(2, '0')).join('')
  }

  /** A null value says that the entry was removed. */
  async seal(collection, key, value) {
    const id = await this.idOf(collection, key)
    const clear = utf8.encode(JSON.stringify({ c: collection, k: key, v: value }))
    return { id, data: await seal(this.contentKey, clear, id) }
  }

  async open({ id, data }) {
    const { c, k, v } = JSON.parse(new TextDecoder().decode(await open(this.contentKey, data, id)))
    return { collection: c, key: k, value: v }
  }
}

const sealing = (raw) => crypto.subtle.importKey('raw', raw, 'AES-GCM', false, ['encrypt', 'decrypt'])

async function expand(secret, purpose) {
  const key = await crypto.subtle.importKey('raw', secret, 'HKDF', false, ['deriveBits'])
  return new Uint8Array(
    await crypto.subtle.deriveBits(
      { name: 'HKDF', hash: 'SHA-256', salt: none, info: utf8.encode(purpose) },
      key,
      256,
    ),
  )
}

/** 12 random bytes, then the sealed text and its tag. */
async function seal(key, clear, context) {
  const iv = randomBytes(12)
  const sealed = await crypto.subtle.encrypt(
    { name: 'AES-GCM', iv, additionalData: utf8.encode(context) },
    key,
    clear,
  )
  return toBase64(new Uint8Array([...iv, ...new Uint8Array(sealed)]))
}

async function open(key, text, context) {
  const bytes = fromBase64(text)
  return new Uint8Array(
    await crypto.subtle.decrypt(
      { name: 'AES-GCM', iv: bytes.slice(0, 12), additionalData: utf8.encode(context) },
      key,
      bytes.slice(12),
    ),
  )
}
