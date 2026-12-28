import { readdirSync, readFileSync } from 'node:fs'
import type { ServerResponse } from 'node:http'
import { extname, join, relative } from 'node:path'
import { createHash } from 'node:crypto'

const TYPES: Record<string, string> = {
  '.html': 'text/html; charset=utf-8',
  '.css': 'text/css; charset=utf-8',
  '.js': 'text/javascript; charset=utf-8',
  '.svg': 'image/svg+xml',
}

const FRONT = '/index.html'
const SPACE = '/espace.html'

const tagOf = (body: Buffer | string) => createHash('sha256').update(body).digest('base64url').slice(0, 22)

/**
 * The pages, read once: no path given by a visitor ever reaches the disk.
 * Cloudflare makes browsers keep scripts for hours whatever we answer, so the
 * pages ask for them under an address that changes with their content.
 */
export class Pages {
  #files = new Map<string, { type: string; body: Buffer; tag: string }>()
  #version: string
  /** Only for someone signed in: under no other address than "/". */
  #front: Buffer

  constructor(folder: string) {
    for (const entry of readdirSync(folder, { recursive: true, withFileTypes: true })) {
      if (!entry.isFile()) continue
      const path = join(entry.parentPath, entry.name)
      const type = TYPES[extname(path)]
      if (!type) continue
      const body = readFileSync(path)
      this.#files.set(`/${relative(folder, path).replaceAll('\\', '/')}`, { type, body, tag: `"${tagOf(body)}"` })
    }
    const all = [...this.#files].map(([path, { tag }]) => path + tag).sort()
    this.#version = tagOf(all.join('\n'))
    for (const path of [FRONT, SPACE]) {
      const page = this.#files.get(path)
      if (!page) continue
      const whole = page.body.toString().replace(/<!-- scene:([\w-]+) -->/g, (_, name) => {
        const scene = this.#files.get(`/scenes/${name}.svg`)
        if (!scene) throw new Error(`Dessin absent : ${name}`)
        return scene.body.toString()
      })
      page.body = Buffer.from(whole.replace(/(href|src)="\/(?=[\w-]+\.(?:css|js|svg)")/g, `$1="/v/${this.#version}/`))
      page.tag = `"${tagOf(page.body)}"`
    }
    this.#front = this.#files.get(FRONT)!.body
    for (const path of [...this.#files.keys()]) {
      if (path === FRONT || path.startsWith('/scenes/')) this.#files.delete(path)
    }
  }

  /** [signedIn] is asked for the front page: a stranger only gets the sign-in. */
  send(path: string, known: string | undefined, response: ServerResponse, signedIn: () => boolean): boolean {
    if (path === '/') {
      const body = signedIn() ? this.#front : this.#files.get(SPACE)!.body
      // The same address says two things: nobody may keep one for the other.
      response.writeHead(200, { 'Content-Type': TYPES['.html'], 'Cache-Control': 'private, no-store', Vary: 'Cookie' }).end(body)
      return true
    }
    const [, version, inside] = /^\/v\/([\w-]+)(\/.+)$/.exec(path) ?? []
    const file = this.#files.get(path === '/espace' ? SPACE : (inside ?? path))
    if (!file) return false
    // Under an old address, today's file must not be kept.
    const keep = version === undefined
      ? 'no-cache'
      : version === this.#version ? 'public, max-age=31536000, immutable' : 'no-store'
    const headers = { 'Content-Type': file.type, 'Cache-Control': keep, ETag: file.tag }
    if (known === file.tag) response.writeHead(304, headers).end()
    else response.writeHead(200, headers).end(file.body)
    return true
  }
}
