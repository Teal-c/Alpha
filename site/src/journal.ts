import type { DatabaseSync } from 'node:sqlite'

const PER_PAGE = 50
const KEPT_DAYS = 90
const DAY = 86_400_000

export interface Attempt {
  email: string
  /** What the password was asked for. */
  action: 'login' | 'password' | 'remove'
  /** "locked" is the failure that blocks the next ones for a while. */
  outcome: 'ok' | 'refused' | 'locked'
  device: string
  kind: string
  address: string
}

/** Who signed in, or tried to. Old lines go by themselves. */
export class Journal {
  #db: DatabaseSync

  constructor(db: DatabaseSync) {
    this.#db = db
  }

  add({ email, action, outcome, device, kind, address }: Attempt): void {
    const now = Date.now()
    this.#db.prepare('DELETE FROM signins WHERE at < ?').run(now - KEPT_DAYS * DAY)
    this.#db.prepare(
      `INSERT INTO signins (at, email, action, outcome, device, kind, address)
       VALUES (?, ?, ?, ?, ?, ?, ?)`,
    ).run(now, email, action, outcome, device, kind, address)
  }

  /** The latest first, from the line [before] when it is given. */
  read(before: number | null, failuresOnly: boolean): { lines: unknown[]; more: boolean } {
    const lines = this.#db.prepare(
      `SELECT id, at, email, action, outcome, device, kind, address,
         EXISTS (SELECT 1 FROM users u WHERE u.email = s.email) AS known
       FROM signins s
       WHERE id < ? AND (? = 0 OR outcome <> 'ok')
       ORDER BY id DESC LIMIT ?`,
    ).all(before ?? Number.MAX_SAFE_INTEGER, failuresOnly ? 1 : 0, PER_PAGE + 1)
    return { lines: lines.slice(0, PER_PAGE), more: lines.length > PER_PAGE }
  }
}
