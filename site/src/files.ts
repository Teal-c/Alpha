import { createReadStream } from 'node:fs'
import { open } from 'node:fs/promises'
import type { IncomingMessage, OutgoingHttpHeaders, ServerResponse } from 'node:http'
import { pipeline } from 'node:stream/promises'

/** For a file whose name changes with its content. */
export const FOREVER = 'public, max-age=31536000, immutable'

/** Hands over a file as it is; false if there is none. The path is trusted. */
export async function sendFile(
  path: string,
  headers: OutgoingHttpHeaders,
  request: IncomingMessage,
  response: ServerResponse,
): Promise<boolean> {
  const file = await open(path).catch(() => null)
  if (!file) return false
  try {
    const stat = await file.stat()
    if (!stat.isFile()) return false
    response.writeHead(200, { 'Content-Length': stat.size, ...headers })
    if (request.method === 'HEAD') response.end()
    else await pipeline(createReadStream('', { fd: file, autoClose: false }), response)
  } catch (error) {
    // The visitor left in the middle: nothing to say to them.
    if ((error as NodeJS.ErrnoException).code !== 'ERR_STREAM_PREMATURE_CLOSE') throw error
  } finally {
    await file.close()
  }
  return true
}
