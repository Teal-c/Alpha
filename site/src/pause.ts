/** A call that asks to wait is answered after this at the latest. */
export const HOLD = 20_000

/** Waits [time], or less: [early] receives what ends it at once. */
export function pause(time: number, early?: (end: () => void) => void): Promise<void> {
  return new Promise((done) => {
    const timer = setTimeout(done, time)
    early?.(() => {
      clearTimeout(timer)
      done()
    })
  })
}
