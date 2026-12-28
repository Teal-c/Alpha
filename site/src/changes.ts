import { HOLD, pause } from './pause.ts'

/**
 * Lets a device wait for the changes of its account instead of asking again
 * and again. Says that something changed, never what.
 */
export class Changes {
  #waiting = new Map<number, Set<() => void>>()
  #hold: number

  constructor(hold = HOLD) {
    this.#hold = hold
  }

  /** How many calls wait, for all the accounts. */
  get waiting(): number {
    return [...this.#waiting.values()].reduce((sum, calls) => sum + calls.size, 0)
  }

  tell(userId: number): void {
    for (const wake of [...(this.#waiting.get(userId) ?? [])]) wake()
  }

  /**
   * Ends when [arrived] is true, asked again at each change, or when the time
   * is over. [closed] calls back when the caller hangs up: then, false.
   */
  async wait(userId: number, arrived: () => boolean, closed: (end: () => void) => void): Promise<boolean> {
    const limit = Date.now() + this.#hold
    let gone = false
    let wake = () => {}
    closed(() => {
      gone = true
      wake()
    })
    const calls = this.#waiting.get(userId) ?? new Set()
    this.#waiting.set(userId, calls)
    while (!gone && !arrived() && Date.now() < limit) {
      await pause(limit - Date.now(), (end) => {
        wake = end
        calls.add(end)
      })
      calls.delete(wake)
    }
    if (calls.size === 0 && this.#waiting.get(userId) === calls) this.#waiting.delete(userId)
    return !gone
  }
}
