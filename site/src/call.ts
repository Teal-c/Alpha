import type { IncomingMessage, ServerResponse } from 'node:http'
import type { Credentials } from './accounts.ts'
import { base64, Refusal, text } from './http.ts'

/** A request, read. */
export interface Call {
  request: IncomingMessage
  response: ServerResponse
  url: URL
  body: Record<string, unknown>
}

export function email(body: Record<string, unknown>): string {
  const value = text(body.email, 'email', 200).trim().toLowerCase()
  if (!/^[^\s@]+@[^\s@]+\.[^\s@]+$/.test(value)) throw new Refusal(400, 'email_invalide')
  return value
}

export function credentials(body: Record<string, unknown>): Credentials {
  const iterations = body.iterations
  if (!Number.isSafeInteger(iterations) || (iterations as number) < 600_000 || (iterations as number) > 5_000_000) {
    throw new Refusal(400, 'iterations_invalide')
  }
  return {
    authKey: base64(body.authKey, 'cle', 100),
    salt: base64(body.salt, 'sel', 100),
    iterations: iterations as number,
    wrappedKey: base64(body.wrappedKey, 'cle', 200),
  }
}
