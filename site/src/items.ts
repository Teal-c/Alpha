import type { DatabaseSync } from 'node:sqlite'
import { transaction } from './database.ts'
import { base64, Refusal } from './http.ts'

const PAGE = 1000
const PER_PUSH = 1000
const PER_USER = 20_000
const DATA_MAX = 24_000

export interface Item {
  id: string
  at: number
  data: string
}

/** Sealed entries: the service cannot read them. The latest change wins. */
export class Items {
  #db: DatabaseSync

  constructor(db: DatabaseSync) {
    this.#db = db
  }

  since(userId: number, rev: number): { rev: number; more: boolean; items: unknown[] } {
    const items = this.#db.prepare(
      'SELECT id, at, rev, data FROM items WHERE user_id = ? AND rev > ? ORDER BY rev LIMIT ?',
    ).all(userId, rev, PAGE) as unknown as (Item & { rev: number })[]
    const more = items.length === PAGE
    return { rev: items.at(-1)?.rev ?? rev, more, items }
  }

  push(userId: number, items: Item[]): void {
    const now = Date.now()
    transaction(this.#db, () => {
      const { rev } = this.#db.prepare('SELECT rev FROM users WHERE id = ?')
        .get(userId) as { rev: number }
      const write = this.#db.prepare(
        `INSERT INTO items (user_id, id, at, rev, data) VALUES (?, ?, ?, ?, ?)
         ON CONFLICT (user_id, id) DO UPDATE
         SET at = excluded.at, rev = excluded.rev, data = excluded.data
         WHERE excluded.at > items.at`,
      )
      // One number per entry: a page never cuts a push in two unseen halves.
      let next = rev
      for (const item of items) {
        write.run(userId, item.id, Math.min(item.at, now), ++next, item.data)
      }
      this.#db.prepare('UPDATE users SET rev = ? WHERE id = ?').run(next, userId)
      const { count } = this.#db.prepare('SELECT count(*) AS count FROM items WHERE user_id = ?')
        .get(userId) as { count: number }
      if (count > PER_USER) throw new Refusal(413, 'compte_plein')
    })
  }
}

export function readItems(value: unknown): Item[] {
  if (!Array.isArray(value) || value.length > PER_PUSH) throw new Refusal(400, 'items_invalide')
  return value.map((entry: Record<string, unknown> | null) => {
    const id = entry?.id
    const at = entry?.at
    if (typeof id !== 'string' || !/^[0-9a-f]{32}$/.test(id)) throw new Refusal(400, 'items_invalide')
    if (!Number.isSafeInteger(at) || (at as number) < 0) throw new Refusal(400, 'items_invalide')
    return { id, at: at as number, data: base64(entry?.data, 'items', DATA_MAX) }
  })
}
