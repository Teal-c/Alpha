import type { IncomingMessage, ServerResponse } from 'node:http'
import type { Accounts, Session, SessionKind } from './accounts.ts'
import type { Admin } from './admin.ts'
import { type Call, credentials, email } from './call.ts'
import type { Changes } from './changes.ts'
import type { Config } from './config.ts'
import { base64, clientAddress, networkOf, readJson, Refusal, sendJson, text } from './http.ts'
import { type Items, readItems } from './items.ts'
import type { Attempt, Journal } from './journal.ts'
import { Limiter } from './limiter.ts'
import { type Playing, readReport } from './playing.ts'
import { readTitle, type Titles } from './titles.ts'

const COOKIE = '__Host-alpha'
const COOKIE_RULES = 'Path=/; Secure; HttpOnly; SameSite=Strict'
const QUARTER_HOUR = 15 * 60_000

type Handler = (call: Call) => unknown
type SignedHandler = (call: Call, session: Session) => unknown

export interface Parts {
  accounts: Accounts
  items: Items
  changes: Changes
  playing: Playing
  journal: Journal
  titles: Titles
  admin: Admin
  config: Config
}

export class Api {
  #accounts: Accounts
  #items: Items
  #changes: Changes
  #journal: Journal
  #admin: Admin
  #config: Config
  #perVisitor = new Limiter(5, QUARTER_HOUR)
  /** Higher: nobody must be able to lock the account of someone else easily. */
  #perAccount = new Limiter(200, QUARTER_HOUR)
  #routes: Record<string, Handler>

  constructor({ accounts, items, changes, playing, journal, titles, admin, config }: Parts) {
    this.#accounts = accounts
    this.#items = items
    this.#changes = changes
    this.#journal = journal
    this.#admin = admin
    this.#config = config
    this.#routes = {
      'POST /api/salt': ({ body }) => this.#accounts.saltOf(email(body)),
      'POST /api/login': (call) => this.#signIn(call),
      'POST /api/logout': this.#signed(({ response }, session) => {
        this.#accounts.closeSession(session.userId, session.id)
        response.setHeader('Set-Cookie', `${COOKIE}=; Max-Age=0; ${COOKIE_RULES}`)
      }),
      'GET /api/me': this.#signed((_, { email }) => ({ email, admin: admin.is(email) })),
      'GET /api/devices': this.#signed((_, session) => ({
        devices: this.#accounts.sessions(session),
      })),
      'POST /api/devices/remove': this.#signed(({ body }, session) => {
        this.#accounts.closeSession(session.userId, Number(body.id))
      }),
      'POST /api/password': this.#signed((call, session) => this.#changePassword(call, session)),
      'POST /api/account/remove': this.#signed(async (call, session) => {
        await this.#prove(call, session.email, call.body.authKey, 'remove')
        this.#accounts.remove(session.userId)
        call.response.setHeader('Set-Cookie', `${COOKIE}=; Max-Age=0; ${COOKIE_RULES}`)
      }),
      'GET /api/items': this.#signed((call, session) => this.#read(call, session)),
      'POST /api/items': this.#signed(({ body }, session) => {
        this.#items.push(session.userId, readItems(body.items))
        this.#changes.tell(session.userId)
      }),
      'GET /api/playing': this.#signed((_, session) => ({ others: playing.others(session) })),
      'POST /api/playing': this.#signed(({ body, response }, session) =>
        playing.report(session, readReport(body), (end) => response.once('close', end))),
      // In the body: an address would stay in the journals of the proxies.
      'POST /api/title': this.#signed(async ({ body }) => {
        const { kind, id } = readTitle(body)
        return { title: await titles.of(kind, id) }
      }),
      ...Object.fromEntries(
        Object.entries(admin.routes).map(([name, handler]) => [name, this.#signed(handler)]),
      ),
    }
  }

  async handle(request: IncomingMessage, response: ServerResponse, url: URL): Promise<void> {
    const handler = this.#routes[`${request.method} ${url.pathname}`]
    if (!handler) throw new Refusal(404, 'inconnu')
    const body = request.method === 'POST' ? await readJson(request) : {}
    const result = await handler({ request, response, url, body })
    sendJson(response, 200, result ?? { ok: true })
  }

  #signed(handler: SignedHandler): Handler {
    return (call) => {
      const session = this.#session(call.request)
      if (!session) throw new Refusal(401, 'session_finie')
      return handler(call, session)
    }
  }

  #session(request: IncomingMessage): Session | null {
    const bearer = /^Bearer ([\w-]{43})$/.exec(request.headers.authorization ?? '')?.[1]
    if (bearer) return this.#accounts.session(bearer)
    // A cookie travels by itself: only our own pages may use it.
    const site = request.headers['sec-fetch-site']
    if (site !== undefined && site !== 'same-origin') return null
    return this.#fromCookie(request)
  }

  #fromCookie(request: IncomingMessage): Session | null {
    const cookie = new RegExp(`(?:^|; )${COOKIE}=([\\w-]{43})`).exec(request.headers.cookie ?? '')?.[1]
    return cookie ? this.#accounts.session(cookie) : null
  }

  /** For a page only shown, never for an action: its address may be typed. */
  signedIn(request: IncomingMessage): boolean {
    return this.#fromCookie(request) !== null
  }

  /** With [wait], a device that knows everything is answered at the next change. */
  async #read({ request, response, url }: Call, session: Session): Promise<unknown> {
    const since = Number(url.searchParams.get('since') ?? 0)
    if (!Number.isSafeInteger(since)) throw new Refusal(400, 'since_invalide')
    const read = () => this.#items.since(session.userId, since)
    let page = read()
    if (page.items.length === 0 && url.searchParams.get('wait') === '1') {
      const listens = await this.#changes.wait(
        session.userId,
        () => (page = read()).items.length > 0,
        (end) => response.once('close', end),
      )
      if (!listens) return null
      // Signed out from another device while it waited.
      if (!this.#session(request)) throw new Refusal(401, 'session_finie')
    }
    return { now: Date.now(), ...page }
  }

  async #signIn(call: Call): Promise<unknown> {
    const address = email(call.body)
    const user = await this.#prove(call, address, call.body.authKey, 'login')
    return this.#open(call, address, user)
  }

  async #changePassword(call: Call, session: Session): Promise<void> {
    await this.#prove(call, session.email, call.body.oldAuthKey, 'password')
    await this.#accounts.changePassword(session, credentials(call.body))
  }

  /** Every use of a password goes through here: counted, and written down. */
  async #prove(call: Call, address: string, authKey: unknown, action: Attempt['action']) {
    const { request, body } = call
    const proof = base64(authKey, 'cle', 100)
    const [device, kind] = [deviceOf(body), kindOf(body)]
    const from = clientAddress(request, this.#config.proxyHops)
    const tries = [
      { limiter: this.#perVisitor, key: networkOf(from) },
      { limiter: this.#perAccount, key: address },
    ]
    for (const { limiter, key } of tries) limiter.check(key)
    for (const { limiter, key } of tries) limiter.begin(key)
    const note = (outcome: Attempt['outcome']) => this.#journal.add({
      email: address, action, outcome, address: from, device, kind,
    })
    const user = await this.#accounts.verify(address, proof)
    if (user) {
      for (const { limiter, key } of tries) limiter.succeeded(key)
      note('ok')
      return user
    }
    const locked = tries.map(({ limiter, key }) => limiter.failed(key)).includes(true)
    note(locked ? 'locked' : 'refused')
    throw locked ? new Refusal(429, 'trop_d_essais') : new Refusal(403, 'identifiants_refuses')
  }

  #open({ body, response }: Call, address: string, user: { id: number; wrappedKey: string }): unknown {
    const kind = kindOf(body)
    const token = this.#accounts.openSession(user.id, kind, deviceOf(body))
    const { wrappedKey } = user
    if (kind === 'app') return { token, wrappedKey }
    response.setHeader('Set-Cookie', `${COOKIE}=${token}; Max-Age=${30 * 86_400}; ${COOKIE_RULES}`)
    return { wrappedKey, admin: this.#admin.is(address) }
  }
}

const kindOf = (body: Record<string, unknown>): SessionKind => body.kind === 'web' ? 'web' : 'app'
const deviceOf = (body: Record<string, unknown>): string => text(body.device ?? 'Appareil', 'appareil', 80)
