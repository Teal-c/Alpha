// The keys of the open session, kept by the browser in a form that no script
// can read back.
import { Vault } from './vault.js'

function database() {
  return new Promise((resolve, reject) => {
    const request = indexedDB.open('alpha', 1)
    request.onupgradeneeded = () => request.result.createObjectStore('keys')
    request.onsuccess = () => resolve(request.result)
    request.onerror = () => reject(request.error)
  })
}

async function run(mode, work) {
  const db = await database()
  try {
    return await new Promise((resolve, reject) => {
      const request = work(db.transaction('keys', mode).objectStore('keys'))
      request.onsuccess = () => resolve(request.result)
      request.onerror = () => reject(request.error)
    })
  } finally {
    db.close()
  }
}

export const keep = ({ contentKey, idKey }) =>
  run('readwrite', (store) => store.put({ contentKey, idKey }, 'vault'))
export const forget = () => run('readwrite', (store) => store.clear())
export async function recall() {
  const found = await run('readonly', (store) => store.get('vault'))
  return found ? new Vault(found.contentKey, found.idKey) : null
}
