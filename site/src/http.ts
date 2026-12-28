import type { IncomingMessage, ServerResponse } from 'node:http'

const BODY_LIMIT = 2 * 1024 * 1024

/** An answer for the person: [code] is read by the clients. */
export class Refusal extends Error {
  status: number
  code: string

  constructor(status: number, code: string) {
    super(code)
    this.status = status
    this.code = code
  }
}

export async function readJson(request: IncomingMessage): Promise<Record<string, unknown>> {
  if (!request.headers['content-type']?.startsWith('application/json')) {
    throw new Refusal(415, 'json_attendu')
  }
  const chunks: Buffer[] = []
  let size = 0
  for await (const chunk of request) {
    size += (chunk as Buffer).length
    if (size > BODY_LIMIT) throw new Refusal(413, 'trop_gros')
    chunks.push(chunk as Buffer)
  }
  try {
    const value: unknown = JSON.parse(Buffer.concat(chunks).toString('utf8'))
    if (value !== null && typeof value === 'object' && !Array.isArray(value)) {
      return value as Record<string, unknown>
    }
  } catch {
    // Falls through to the refusal.
  }
  throw new Refusal(400, 'json_invalide')
}

export function sendJson(response: ServerResponse, status: number, value: unknown): void {
  response.writeHead(status, {
    'Content-Type': 'application/json; charset=utf-8',
    'Cache-Control': 'no-store',
  })
  response.end(JSON.stringify(value))
}

/** The address of the person, behind [hops] trusted proxies. */
export function clientAddress(request: IncomingMessage, hops: number): string {
  const direct = request.socket.remoteAddress ?? ''
  const header = request.headers['x-forwarded-for']
  if (hops < 1 || header === undefined) return direct
  const chain = String(header).split(',').map((part) => part.trim())
  return chain[Math.max(0, chain.length - hops)] ?? direct
}

/**
 * One visitor, to count failures: a home has a whole network of IPv6 addresses,
 * told by its first four groups.
 */
export function networkOf(address: string): string {
  const plain = address.replace(/^::ffff:(?=\d+\.)/i, '')
  if (!plain.includes(':')) return plain
  const [head = '', tail] = plain.toLowerCase().split('::')
  const start = head ? head.split(':') : []
  const end = tail ? tail.split(':') : []
  const zeros = tail === undefined ? 0 : Math.max(0, 8 - start.length - end.length)
  const groups = [...start, ...Array<string>(zeros).fill('0'), ...end]
  return groups.slice(0, 4).map((group) => group.replace(/^0+(?=.)/, '')).join(':')
}

const BASE64 = /^[A-Za-z0-9+/]+={0,2}$/

export function text(value: unknown, field: string, max: number, min = 1): string {
  if (typeof value !== 'string' || value.length < min || value.length > max) {
    throw new Refusal(400, `${field}_invalide`)
  }
  return value
}

export function base64(value: unknown, field: string, max: number): string {
  const clean = text(value, field, max)
  if (!BASE64.test(clean)) throw new Refusal(400, `${field}_invalide`)
  return clean
}
