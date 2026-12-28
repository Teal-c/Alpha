import type { Session } from './accounts.ts'
import { Refusal } from './http.ts'
import { type Item, readItems } from './items.ts'
import { HOLD, pause } from './pause.ts'

/** Between two calls, or after a cut, a device still counts as playing. */
const GRACE = 10_000
/** How long the device that takes over waits for the others to stop. */
const RELEASE = 3_000
/** A device asleep since then has nothing to be told any more. */
const FORGET = 12 * 3_600_000

type Sealed = Pick<Item, 'id' | 'data'>

interface Entry {
  session: number
  device: string
  what: Sealed
  /** When this device began to play. */
  since: number
  /** When it last told [what]. */
  told: number
  seen: number
  /** The device that goes on instead of this one. */
  taken: string | null
  /** Ends the call that waits, if any. */
  wake: (() => void) | null
}

export interface Report {
  what: Sealed | null
  /** The devices to stop. Present, even empty, when a device begins to play. */
  take: number[] | null
  wait: boolean
}

/**
 * Which devices of an account are playing, and handing over from one to
 * another. What they play is sealed. In memory only: devices tell it again.
 */
export class Playing {
  #users = new Map<number, Map<number, Entry>>()
  #hold: number

  constructor(hold = HOLD) {
    this.#hold = hold
  }

  others(session: Session): unknown[] {
    const now = Date.now()
    return [...(this.#users.get(session.userId)?.values() ?? [])]
      .filter((entry) => entry.session !== session.id && live(entry, now))
      .map(({ session, device, what, since, told }) =>
        ({ session, device, ...what, since, age: now - told }))
  }

  /** [closed] calls back when the caller hangs up. */
  async report(session: Session, report: Report, closed: (end: () => void) => void): Promise<unknown> {
    const entries = this.#entriesOf(session.userId)
    const known = entries.get(session.id)
    // One call at a time: a newer one ends the one that waits.
    known?.wake?.()
    if (report.take?.length) await this.#stop(entries, report.take, session)
    if (!report.what) {
      if (entries.get(session.id) === known) entries.delete(session.id)
      return this.#answer(session, null)
    }
    const begins = report.take !== null || !known
    if (!begins && known.taken !== null) return this.#answer(session, known)
    const now = Date.now()
    const entry: Entry = {
      session: session.id,
      device: session.device,
      what: report.what,
      since: begins ? now : known.since,
      told: now,
      seen: now,
      taken: null,
      wake: null,
    }
    entries.set(session.id, entry)
    if (report.wait) {
      await pause(this.#hold, (wake) => {
        entry.wake = wake
        closed(wake)
      })
      entry.wake = null
      entry.seen = Date.now()
    }
    return this.#answer(session, entry)
  }

  async #stop(entries: Map<number, Entry>, sessions: number[], by: Session): Promise<void> {
    const stopped = sessions.flatMap((id) => {
      const entry = id === by.id ? undefined : entries.get(id)
      return entry && live(entry, Date.now()) ? [entry] : []
    })
    for (const entry of stopped) {
      entry.taken = by.device
      entry.wake?.()
    }
    const end = Date.now() + RELEASE
    while (Date.now() < end && stopped.some((entry) => entries.get(entry.session) === entry)) {
      await pause(50)
    }
  }

  #answer(session: Session, entry: Entry | null): unknown {
    return { taken: entry?.taken ?? null, since: entry?.since ?? null, others: this.others(session) }
  }

  #entriesOf(userId: number): Map<number, Entry> {
    const old = Date.now() - FORGET
    for (const [user, entries] of this.#users) {
      for (const [id, entry] of entries) if (!entry.wake && entry.seen < old) entries.delete(id)
      if (entries.size === 0) this.#users.delete(user)
    }
    const entries = this.#users.get(userId) ?? new Map<number, Entry>()
    this.#users.set(userId, entries)
    return entries
  }
}

const live = (entry: Entry, now: number) =>
  entry.taken === null && (entry.wake !== null || now - entry.seen < GRACE)

export function readReport(body: Record<string, unknown>): Report {
  const { what, take, wait } = body
  const ids = take ?? null
  if (ids !== null && !(Array.isArray(ids) && ids.length <= 50 && ids.every(Number.isSafeInteger))) {
    throw new Refusal(400, 'appareils_invalide')
  }
  if (what === null || what === undefined) return { what: null, take: ids, wait: false }
  const [{ id, data }] = readItems([{ ...(what as object), at: 0 }]) as [Item]
  return { what: { id, data }, take: ids, wait: wait === true }
}
