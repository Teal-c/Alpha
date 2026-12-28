import type { Accounts, Session } from './accounts.ts'
import { type Call, credentials, email } from './call.ts'
import type { Config } from './config.ts'
import { Refusal } from './http.ts'
import type { Journal } from './journal.ts'

type AdminHandler = (call: Call, session: Session) => unknown

/** What only the administrator may ask. */
export class Admin {
  #email: string
  readonly routes: Record<string, AdminHandler>

  constructor(accounts: Accounts, journal: Journal, config: Config) {
    this.#email = config.adminEmail
    const routes: Record<string, AdminHandler> = {
      'GET /api/admin/accounts': () => ({ accounts: accounts.list() }),
      // The password stays in the page of the administrator, as for a sign-in.
      'POST /api/admin/accounts': async ({ body }) => {
        await accounts.create(email(body), credentials(body))
      },
      'POST /api/admin/accounts/remove': ({ body }, session) => {
        const id = Number(body.id)
        if (id === session.userId) throw new Refusal(400, 'compte_admin')
        accounts.remove(id)
      },
      'GET /api/admin/signins': ({ url }) => {
        const before = url.searchParams.get('before')
        const from = before === null ? null : Number(before)
        if (from !== null && !Number.isSafeInteger(from)) throw new Refusal(400, 'ligne_invalide')
        return journal.read(from, url.searchParams.get('failures') === '1')
      },
    }
    this.routes = Object.fromEntries(
      Object.entries(routes).map(([name, handler]) => [name, (call: Call, session: Session) => {
        if (!this.is(session.email)) throw new Refusal(403, 'reserve_admin')
        return handler(call, session)
      }]),
    )
  }

  is(address: string): boolean {
    return this.#email !== '' && address === this.#email
  }
}
