import { get, post } from './api.js'

const PER_PUSH = 500

/** The entries of the account, opened in this page. */
export class Entries {
  #vault
  #values = new Map()
  #rev = 0
  #ahead = 0

  constructor(vault) {
    this.#vault = vault
  }

  async refresh() {
    let more = true
    while (more) {
      const page = await get(`/api/items?since=${this.#rev}`)
      for (const item of page.items) {
        // An entry sealed by a newer version must not hide the others.
        const entry = await this.#vault.open(item).catch(() => null)
        if (entry) this.#set(entry.collection, entry.key, entry.value)
      }
      this.#rev = page.rev
      this.#ahead = page.now - Date.now()
      more = page.more
    }
  }

  #set(collection, key, value) {
    if (!this.#values.has(collection)) this.#values.set(collection, new Map())
    const entries = this.#values.get(collection)
    value === null ? entries.delete(key) : entries.set(key, value)
  }

  /** The devices that play something now. */
  async playing() {
    const { others } = await get('/api/playing')
    const opened = await Promise.all(others.map(async (other) => {
      const entry = await this.#vault.open(other).catch(() => null)
      return entry && { device: other.device, since: other.since, age: other.age, ...entry.value }
    }))
    return opened.filter(Boolean)
  }

  of(collection) {
    return [...(this.#values.get(collection) ?? new Map())]
  }

  /** The name of the source of a key, when there are several. */
  sourceName(key) {
    const sources = this.of('source')
    return sources.length > 1 ? sources.find(([id]) => id === key.split('/')[0])?.[1].name : undefined
  }

  async change(collection, changes) {
    for (let from = 0; from < changes.length; from += PER_PUSH) {
      await this.#push(collection, changes.slice(from, from + PER_PUSH))
    }
  }

  async #push(collection, changes) {
    const at = Date.now() + this.#ahead
    const items = await Promise.all(
      changes.map(async ([key, value]) => ({ ...(await this.#vault.seal(collection, key, value)), at })),
    )
    await post('/api/items', { items })
    for (const [key, value] of changes) this.#set(collection, key, value)
  }
}
