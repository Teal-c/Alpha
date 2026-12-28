// The same sealed text, read by the application in its tests: run from the top folder.
import { writeFileSync } from 'node:fs'
import { newCredentials, passwordKeys, Vault } from '../site/web/vault.js'
const dataKey = Uint8Array.from({ length: 32 }, (_, i) => i)
const password = 'Mot de passe d’essai, été'
const credentials = await newCredentials(password, dataKey)
const vault = await Vault.from(dataKey)
const value = { name: 'Été', n: 1.5, list: [1, 'deux', null] }
writeFileSync('app/test/core/vault_vectors.json', JSON.stringify({ password, dataKey: [...dataKey], credentials, collection: 'source', key: 'abc/é', value, item: await vault.seal('source', 'abc/é', value) }, null, 2) + '\n')
