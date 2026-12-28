import { readFile } from 'node:fs/promises'
import type { IncomingMessage, ServerResponse } from 'node:http'
import { join } from 'node:path'
import { FOREVER, sendFile } from './files.ts'

/** The only names ever read from the disk. */
const SHEET = /^(windows|android|linux)\.json$/
const PACKAGE = /^alpha-(windows|android|linux)-\d+\.\d+\.\d+\.(exe|apk|flatpak)$/

const TYPES: Record<string, string> = {
  apk: 'application/vnd.android.package-archive',
  exe: 'application/octet-stream',
  flatpak: 'application/vnd.flatpak',
}

/**
 * The application itself, for its updates and for new devices. The files are
 * signed where they are built: this service only hands them over.
 */
export class Versions {
  #folder: string

  constructor(folder: string) {
    this.#folder = folder
  }

  /** Where the latest package is, for an address short enough for a remote. */
  async latest(platform: string): Promise<string | null> {
    const sheet = await readFile(join(this.#folder, `${platform}.json`), 'utf8').catch(() => null)
    if (!sheet) return null
    const { file } = JSON.parse(JSON.parse(sheet).payload)
    return PACKAGE.test(file) ? `/versions/${file}` : null
  }

  async send(name: string, request: IncomingMessage, response: ServerResponse): Promise<boolean> {
    const sheet = SHEET.test(name)
    if (!sheet && !PACKAGE.test(name)) return false
    return sendFile(join(this.#folder, name), sheet
      ? { 'Content-Type': 'application/json; charset=utf-8', 'Cache-Control': 'no-store' }
      : {
          'Content-Type': TYPES[name.split('.').at(-1)!]!,
          'Content-Disposition': `attachment; filename="${name}"`,
          'Cache-Control': FOREVER,
        }, request, response)
  }
}
