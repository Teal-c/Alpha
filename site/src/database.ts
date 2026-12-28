import { randomBytes } from 'node:crypto'
import { mkdirSync } from 'node:fs'
import { join } from 'node:path'
import { DatabaseSync } from 'node:sqlite'

/** Each entry runs once, in order. Never change one that was deployed. */
const MIGRATIONS = [
  `CREATE TABLE meta (key TEXT PRIMARY KEY, value TEXT NOT NULL) STRICT;
   CREATE TABLE users (
     id INTEGER PRIMARY KEY,
     email TEXT NOT NULL UNIQUE,
     salt TEXT NOT NULL,
     iterations INTEGER NOT NULL,
     auth_salt TEXT NOT NULL,
     auth_hash TEXT NOT NULL,
     wrapped_key TEXT NOT NULL,
     rev INTEGER NOT NULL DEFAULT 0,
     created_at INTEGER NOT NULL
   ) STRICT;
   CREATE TABLE sessions (
     id INTEGER PRIMARY KEY,
     user_id INTEGER NOT NULL REFERENCES users(id) ON DELETE CASCADE,
     token_hash TEXT NOT NULL UNIQUE,
     device TEXT NOT NULL,
     kind TEXT NOT NULL,
     created_at INTEGER NOT NULL,
     seen_at INTEGER NOT NULL
   ) STRICT;
   CREATE INDEX sessions_user ON sessions(user_id);
   CREATE TABLE items (
     user_id INTEGER NOT NULL REFERENCES users(id) ON DELETE CASCADE,
     id TEXT NOT NULL,
     at INTEGER NOT NULL,
     rev INTEGER NOT NULL,
     data TEXT NOT NULL,
     PRIMARY KEY (user_id, id)
   ) STRICT, WITHOUT ROWID;
   CREATE INDEX items_rev ON items(user_id, rev);`,
  // Without a link to the users: what was tried on an unknown address counts.
  `CREATE TABLE signins (
     id INTEGER PRIMARY KEY,
     at INTEGER NOT NULL,
     email TEXT NOT NULL,
     action TEXT NOT NULL,
     outcome TEXT NOT NULL,
     device TEXT NOT NULL,
     kind TEXT NOT NULL,
     address TEXT NOT NULL
   ) STRICT;
   CREATE INDEX signins_at ON signins(at);`,
]

export function openDatabase(folder: string): DatabaseSync {
  if (folder !== ':memory:') mkdirSync(folder, { recursive: true })
  const db = new DatabaseSync(
    folder === ':memory:' ? folder : join(folder, 'alpha.sqlite'),
  )
  db.exec('PRAGMA journal_mode = WAL; PRAGMA foreign_keys = ON; PRAGMA busy_timeout = 5000;')
  const row = db.prepare('PRAGMA user_version').get() as { user_version: number }
  for (let version = row.user_version; version < MIGRATIONS.length; version++) {
    transaction(db, () => {
      db.exec(MIGRATIONS[version]!)
      db.exec(`PRAGMA user_version = ${version + 1}`)
    })
  }
  return db
}

export function transaction<T>(db: DatabaseSync, work: () => T): T {
  db.exec('BEGIN IMMEDIATE')
  try {
    const result = work()
    db.exec('COMMIT')
    return result
  } catch (error) {
    db.exec('ROLLBACK')
    throw error
  }
}

/** A secret of this installation, made at the first start. */
export function serverSecret(db: DatabaseSync): string {
  db.prepare("INSERT OR IGNORE INTO meta (key, value) VALUES ('secret', ?)")
    .run(randomBytes(32).toString('base64'))
  const row = db.prepare("SELECT value FROM meta WHERE key = 'secret'").get()
  return (row as { value: string }).value
}
