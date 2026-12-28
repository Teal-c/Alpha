import { Refusal } from './http.ts'

/** After [max] failures, refuses everything for [windowMs]. */
export class Limiter {
  #tries = new Map<string, { count: number; until: number }>()
  #max: number
  #windowMs: number

  constructor(max: number, windowMs: number) {
    this.#max = max
    this.#windowMs = windowMs
  }

  check(key: string): void {
    const entry = this.#tries.get(key)
    if (entry && entry.until > Date.now() && entry.count >= this.#max) {
      throw new Refusal(429, 'trop_d_essais')
    }
  }

  /** A try counts before its answer is known: many at once are not more tries. */
  begin(key: string): void {
    const now = Date.now()
    if (this.#tries.size > 10_000) this.#clean(now)
    const entry = this.#tries.get(key)
    if (entry && entry.until > now) entry.count++
    else this.#tries.set(key, { count: 1, until: now + this.#windowMs })
  }

  succeeded(key: string): void {
    const entry = this.#tries.get(key)
    if (entry) entry.count--
  }

  /** True when this one was the last allowed: the wait begins now. */
  failed(key: string): boolean {
    const entry = this.#tries.get(key)
    if (!entry || entry.count < this.#max) return false
    entry.until = Date.now() + this.#windowMs
    return true
  }

  #clean(now: number): void {
    for (const [key, entry] of this.#tries) {
      if (entry.until <= now) this.#tries.delete(key)
    }
  }
}
