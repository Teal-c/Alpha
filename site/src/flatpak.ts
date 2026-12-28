import type { IncomingMessage, ServerResponse } from 'node:http'
import { join } from 'node:path'
import { FOREVER, sendFile } from './files.ts'

/** What Flatpak opens to install Alpha and to know where its updates are. */
export const REFERENCE = 'alpha.flatpakref'

const ENTRY = /^(config|summary(\.idx)?(\.sig)?|alpha\.flatpakref)$/
/** Never a name that starts with a dot: nothing above the folder. */
const CONTENT = /^(objects|deltas|delta-indexes|summaries)(\/[\w+-][\w.+-]*){1,3}$/

/**
 * The repository of the Linux version, read by Flatpak itself. Everything in
 * it is signed where it is built: this service only hands it over.
 */
export class Flatpak {
  #folder: string

  constructor(folder: string) {
    this.#folder = folder
  }

  async send(encoded: string, request: IncomingMessage, response: ServerResponse): Promise<boolean> {
    let name: string
    try {
      name = decodeURIComponent(encoded)
    } catch {
      return false
    }
    const entry = ENTRY.test(name)
    if (!entry && !CONTENT.test(name)) return false
    // An index of deltas keeps its name when a delta is added.
    const kept = !entry && !name.startsWith('delta-indexes/')
    return sendFile(join(this.#folder, name), {
      'Content-Type': name === REFERENCE ? 'application/vnd.flatpak.ref' : 'application/octet-stream',
      'Cache-Control': kept ? FOREVER : 'no-store',
      ...(name === REFERENCE && { 'Content-Disposition': `attachment; filename="${REFERENCE}"` }),
    }, request, response)
  }
}
