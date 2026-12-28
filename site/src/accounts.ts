import { createHash, createHmac, randomBytes, scrypt, timingSafeEqual } from 'node:crypto'
import type { DatabaseSync } from 'node:sqlite'
import { promisify } from 'node:util'
import { serverSecret, transaction } from './database.ts'
import { Refusal } from './http.ts'

const derive = promisify(scrypt) as (key: string, salt: string, size: number) => Promise<Buffer>
const SESSION_DAYS = { web: 30, app: 365 }
const DAY = 86_400_000

export type SessionKind = keyof typeof SESSION_DAYS

/** What a client sends to prove a password it never shows. */
export interface Credentials {
  authKey: string
  salt: string
  iterations: number
  wrappedKey: string
}

export interface Session {
  id: number
  userId: number
  email: string
  device: string
}

export class Accounts {
  #db: DatabaseSync
  #secret: string

  constructor(db: DatabaseSync) {
    this.#db = db
    this.#secret = serverSecret(db)
  }

  /** An unknown address gets an answer too: it must not reveal who has an account. */
  saltOf(email: string): { salt: string; iterations: number } {
    const row = this.#db.prepare('SELECT salt, iterations FROM users WHERE email = ?').get(email)
    if (row) return row as unknown as { salt: string; iterations: number }
    const salt = createHmac('sha256', this.#secret).update(email).digest().subarray(0, 16)
    return { salt: salt.toString('base64'), iterations: 600_000 }
  }

  async create(email: string, given: Credentials): Promise<number> {
    const { salt, hash } = await seal(given.authKey)
    try {
      const { lastInsertRowid } = this.#db.prepare(
        `INSERT INTO users (email, salt, iterations, auth_salt, auth_hash, wrapped_key, created_at)
         VALUES (?, ?, ?, ?, ?, ?, ?)`,
      ).run(email, given.salt, given.iterations, salt, hash, given.wrappedKey, Date.now())
      return Number(lastInsertRowid)
    } catch (error) {
      if (String(error).includes('UNIQUE')) throw new Refusal(409, 'compte_existant')
      throw error
    }
  }

  /** Returns nothing when the address or the password is wrong. */
  async verify(email: string, authKey: string): Promise<{ id: number; wrappedKey: string } | null> {
    const row = this.#db.prepare(
      'SELECT id, auth_salt, auth_hash, wrapped_key FROM users WHERE email = ?',
    ).get(email) as
      | { id: number; auth_salt: string; auth_hash: string; wrapped_key: string }
      | undefined
    // The same work either way: the time taken says nothing.
    const hash = await derive(authKey, row?.auth_salt ?? this.#secret, 32)
    if (!row || !timingSafeEqual(hash, Buffer.from(row.auth_hash, 'base64'))) return null
    return { id: row.id, wrappedKey: row.wrapped_key }
  }

  /** The other devices must sign in again; the data stays. */
  async changePassword(session: Session, given: Credentials): Promise<void> {
    const { salt, hash } = await seal(given.authKey)
    transaction(this.#db, () => {
      this.#db.prepare(
        `UPDATE users SET salt = ?, iterations = ?, auth_salt = ?, auth_hash = ?, wrapped_key = ?
         WHERE id = ?`,
      ).run(given.salt, given.iterations, salt, hash, given.wrappedKey, session.userId)
      this.#db.prepare('DELETE FROM sessions WHERE user_id = ? AND id <> ?')
        .run(session.userId, session.id)
    })
  }

  /** For the administrator: who has an account, never what is in it. */
  list(): unknown[] {
    return this.#db.prepare(
      `SELECT u.id, u.email, u.created_at AS createdAt,
         COUNT(s.id) AS devices, MAX(s.seen_at) AS seenAt
       FROM users u LEFT JOIN sessions s ON s.user_id = u.id
       GROUP BY u.id ORDER BY u.email`,
    ).all()
  }

  remove(userId: number): void {
    this.#db.prepare('DELETE FROM users WHERE id = ?').run(userId)
  }

  openSession(userId: number, kind: SessionKind, device: string): string {
    const token = randomBytes(32).toString('base64url')
    const now = Date.now()
    this.#db.prepare(
      `INSERT INTO sessions (user_id, token_hash, device, kind, created_at, seen_at)
       VALUES (?, ?, ?, ?, ?, ?)`,
    ).run(userId, digest(token), device, kind, now, now)
    return token
  }

  session(token: string): Session | null {
    const row = this.#db.prepare(
      `SELECT s.id, s.kind, s.device, s.seen_at, s.user_id, u.email FROM sessions s
       JOIN users u ON u.id = s.user_id WHERE s.token_hash = ?`,
    ).get(digest(token)) as
      | { id: number; kind: SessionKind; device: string; seen_at: number; user_id: number; email: string }
      | undefined
    if (!row) return null
    const idle = Date.now() - row.seen_at
    if (idle > SESSION_DAYS[row.kind] * DAY) {
      this.#db.prepare('DELETE FROM sessions WHERE id = ?').run(row.id)
      return null
    }
    if (idle > 60_000) {
      this.#db.prepare('UPDATE sessions SET seen_at = ? WHERE id = ?').run(Date.now(), row.id)
    }
    return { id: row.id, userId: row.user_id, email: row.email, device: row.device }
  }

  sessions(current: Session): unknown[] {
    return this.#db.prepare(
      `SELECT id, device, kind, created_at AS createdAt, seen_at AS seenAt, id = ? AS current
       FROM sessions WHERE user_id = ? ORDER BY seen_at DESC`,
    ).all(current.id, current.userId)
  }

  closeSession(userId: number, id: number): void {
    this.#db.prepare('DELETE FROM sessions WHERE user_id = ? AND id = ?').run(userId, id)
  }
}

const digest = (token: string) => createHash('sha256').update(token).digest('base64')

async function seal(authKey: string): Promise<{ salt: string; hash: string }> {
  const salt = randomBytes(16).toString('base64')
  return { salt, hash: (await derive(authKey, salt, 32)).toString('base64') }
}
