import type { AddressInfo } from 'node:net'
import { Accounts } from '../src/accounts.ts'
import { credentials } from '../src/call.ts'
import { openDatabase } from '../src/database.ts'
import { buildServer } from '../src/server.ts'
// @ts-ignore: the module of the pages, used here as the application does.
import { newCredentials, randomBytes, Vault } from '../web/vault.js'

export const ADMIN = 'admin@exemple.fr'

export async function startService({ versionsPath = './absent', flatpakPath = './absent', adminEmail = ADMIN } = {}) {
  const db = openDatabase(':memory:')
  const server = buildServer({ port: 0, dataPath: ':memory:', versionsPath, flatpakPath, adminEmail, proxyHops: 1, tmdbToken: '' }, db)
  await new Promise<void>((done) => server.listen(0, '127.0.0.1', done))
  const base = `http://127.0.0.1:${(server.address() as AddressInfo).port}`

  async function call(path: string, body?: unknown, headers: Record<string, string> = {}) {
    const response = await fetch(base + path, body === undefined ? { headers } : {
      method: 'POST',
      headers: { 'Content-Type': 'application/json', ...headers },
      body: JSON.stringify(body),
    })
    return { status: response.status, headers: response.headers, body: await response.json() as any }
  }

  /** A new account, already open on a first device. */
  async function account(email: string, password: string) {
    const dataKey = randomBytes(32)
    const given = await newCredentials(password, dataKey)
    await new Accounts(db).create(email, credentials(given))
    const { body } = await call('/api/login', { email, authKey: given.authKey, device: 'PC' })
    return { token: body.token as string, vault: await Vault.from(dataKey), dataKey, authKey: given.authKey as string }
  }

  return {
    base,
    db,
    call,
    account,
    stop: () => {
      server.close()
      server.closeAllConnections()
    },
  }
}

export const bearer = (token: string) => ({ Authorization: `Bearer ${token}` })
