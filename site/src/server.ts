import { createServer, type Server } from 'node:http'
import { fileURLToPath } from 'node:url'
import { Accounts } from './accounts.ts'
import { Admin } from './admin.ts'
import { Api } from './api.ts'
import { Changes } from './changes.ts'
import type { Config } from './config.ts'
import { openDatabase } from './database.ts'
import { Flatpak, REFERENCE } from './flatpak.ts'
import { Refusal, sendJson } from './http.ts'
import { Items } from './items.ts'
import { Journal } from './journal.ts'
import { Pages } from './pages.ts'
import { Playing } from './playing.ts'
import { Titles } from './titles.ts'
import { Versions } from './versions.ts'

const HEADERS = {
  'Content-Security-Policy':
    "default-src 'none'; script-src 'self'; style-src 'self'; img-src 'self'; connect-src 'self'; form-action 'none'; base-uri 'none'; frame-ancestors 'none'",
  'Strict-Transport-Security': 'max-age=31536000',
  'X-Content-Type-Options': 'nosniff',
  'Referrer-Policy': 'no-referrer',
  'Cross-Origin-Opener-Policy': 'same-origin',
  'X-Robots-Tag': 'noindex',
}

export function buildServer(config: Config, db = openDatabase(config.dataPath)): Server {
  const accounts = new Accounts(db)
  const journal = new Journal(db)
  const api = new Api({
    accounts,
    items: new Items(db),
    changes: new Changes(),
    playing: new Playing(),
    journal,
    titles: new Titles(config.tmdbToken),
    admin: new Admin(accounts, journal, config),
    config,
  })
  const pages = new Pages(fileURLToPath(new URL('../web', import.meta.url)))

  const versions = new Versions(config.versionsPath)
  const flatpak = new Flatpak(config.flatpakPath)

  const server = createServer(async (request, response) => {
    for (const [name, value] of Object.entries(HEADERS)) response.setHeader(name, value)
    try {
      const url = new URL(request.url ?? '/', 'http://alpha')
      // The application asks it before it sends anything to an address.
      if (url.pathname === '/healthz') return sendJson(response, 200, { ok: true, service: 'alpha' })
      if (url.pathname.startsWith('/api/')) return await api.handle(request, response, url)
      const reads = request.method === 'GET' || request.method === 'HEAD'
      if (reads && pages.send(url.pathname, request.headers['if-none-match'], response, () => api.signedIn(request))) return
      const version = url.pathname.match(/^\/versions\/([^/]+)$/)?.[1]
      if (reads && version && (await versions.send(version, request, response))) return
      const part = url.pathname.match(/^\/flatpak\/(.+)$/)?.[1]
      if (reads && part && (await flatpak.send(part, request, response))) return
      // For "flatpak install --from", and the button of the site.
      if (reads && url.pathname === '/linux' && (await flatpak.send(REFERENCE, request, response))) return
      const platform = url.pathname.match(/^\/(windows|android)$/)?.[1]
      const latest = reads && platform
        ? await versions.latest(platform)
        : null
      if (latest) return void response.writeHead(302, { Location: latest, 'Cache-Control': 'no-store' }).end()
      throw new Refusal(404, 'inconnu')
    } catch (error) {
      if (response.headersSent) return void response.end()
      if (error instanceof Refusal) return sendJson(response, error.status, { error: error.code })
      console.error(error)
      sendJson(response, 500, { error: 'panne' })
    }
  })
  server.on('close', () => db.close())
  return server
}
