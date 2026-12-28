// Makes an account on a test service, with the code of the pages. Usage:
//   node scripts/creer-compte.mjs address email password folder [entries]
// [folder] is the data of that service, on this computer.
// [entries] is a JSON list: [["source", "id", {...}], ...]
// The base must hold no real account: the password is on the command line.
import { execFileSync } from 'node:child_process'
import { fileURLToPath } from 'node:url'
import { passwordKeys, unwrap, Vault } from '../site/web/vault.js'

const [, , address, email, password, folder, entries = '[]'] = process.argv
execFileSync(process.execPath, [fileURLToPath(new URL('../site/src/add_account.ts', import.meta.url)), email], {
  input: password,
  env: { ...process.env, ALPHA_DATA_PATH: folder },
})

async function post(path, value, token) {
  const response = await fetch(address + path, {
    method: 'POST',
    headers: { 'Content-Type': 'application/json', ...(token && { Authorization: `Bearer ${token}` }) },
    body: JSON.stringify(value),
  })
  if (!response.ok) throw new Error(await response.text())
  return response.json()
}

const { salt, iterations } = await post('/api/salt', { email })
const { authKey, wrapKey } = await passwordKeys(password, salt, iterations)
const { token, wrappedKey } = await post('/api/login', { email, authKey, device: 'Essai' })
const vault = await Vault.from(await unwrap(wrapKey, wrappedKey))
const at = Date.now()
const items = await Promise.all(
  JSON.parse(entries).map(async (entry) => ({ ...(await vault.seal(...entry)), at })),
)
await post('/api/items', { items }, token)
