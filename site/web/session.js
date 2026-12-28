import { get, post } from './api.js'
import { forget, keep, recall } from './keys.js'
import { newCredentials, passwordKeys, randomBytes, unwrap, Vault } from './vault.js'

function deviceName() {
  const { userAgent } = navigator
  const browser = [['Edg/', 'Edge'], ['OPR/', 'Opera'], ['Firefox/', 'Firefox'], ['Chrome/', 'Chrome'], ['Safari/', 'Safari']]
    .find(([mark]) => userAgent.includes(mark))?.[1] ?? 'Navigateur'
  const system = [['Windows', 'Windows'], ['Android', 'Android'], ['iPhone', 'iPhone'], ['iPad', 'iPad'], ['Mac OS', 'Mac'], ['Linux', 'Linux']]
    .find(([mark]) => userAgent.includes(mark))?.[1]
  return system ? `${browser} sur ${system}` : browser
}

/** The account open in this browser, or nothing. */
export async function resume() {
  const vault = await recall().catch(() => null)
  if (!vault) return null
  try {
    return { ...(await get('/api/me')), vault }
  } catch (error) {
    if (error.status !== 401) throw error
    await forget()
    return null
  }
}

async function opened(email, dataKey) {
  const vault = await Vault.from(dataKey)
  await keep(vault)
  return { email, vault }
}

async function prove(email, password) {
  const { salt, iterations } = await post('/api/salt', { email })
  return passwordKeys(password, salt, iterations)
}

const here = () => ({ kind: 'web', device: deviceName() })

export async function signIn(email, password) {
  const { authKey, wrapKey } = await prove(email, password)
  const { wrappedKey, admin } = await post('/api/login', { email, authKey, ...here() })
  return { ...(await opened(email, await unwrap(wrapKey, wrappedKey))), admin }
}

/** For the administrator. The password stays in this page: the service only gets its proof. */
export async function addAccount(email, password) {
  await post('/api/admin/accounts', { ...(await newCredentials(password, randomBytes(32))), email })
}

export async function signOut() {
  await post('/api/logout').catch(() => {})
  await forget()
}

export async function changePassword(email, before, after) {
  const { authKey, wrapKey } = await prove(email, before)
  // Signing in again is the only way to get the sealed key back.
  const { wrappedKey } = await post('/api/login', { email, authKey, ...here() })
  const credentials = await newCredentials(after, await unwrap(wrapKey, wrappedKey))
  await post('/api/password', { ...credentials, oldAuthKey: authKey, ...here() })
}

export async function removeAccount(email, password) {
  const { authKey } = await prove(email, password)
  await post('/api/account/remove', { authKey, ...here() })
  await forget()
}
