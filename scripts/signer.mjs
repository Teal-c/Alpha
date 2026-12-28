// Writes the signed sheet of a version, next to its package. Usage:
//   node scripts/signer.mjs windows|android|linux package version build notes.md
// [notes.md] holds one "## version" title per version, with its list.
import { createHash, createPrivateKey, sign } from 'node:crypto'
import { readFileSync, writeFileSync } from 'node:fs'
import { basename, dirname, join } from 'node:path'

const [, , platform, path, version, build, notesPath] = process.argv
const content = readFileSync(path)
const section = readFileSync(notesPath, 'utf8')
  .replaceAll('\r', '')
  .split(/^## /m)
  .find((part) => part.split('\n')[0].trim() === version)
const notes = [...(section ?? '').matchAll(/^- (.+)$/gm)].map((match) => match[1].trim())
if (!notes.length) throw new Error(`Aucune nouveauté écrite pour ${version} dans ${notesPath}`)

const payload = JSON.stringify({
  app: 'alpha',
  platform,
  version,
  build: Number(build),
  file: basename(path),
  size: content.length,
  sha256: createHash('sha256').update(content).digest('hex'),
  notes,
})
const key = createPrivateKey(readFileSync(new URL('../cles/publication.pem', import.meta.url)))
const signature = sign(null, Buffer.from(payload), key).toString('base64')
writeFileSync(join(dirname(path), `${platform}.json`), JSON.stringify({ payload, signature }))
console.log(`${basename(path)}, ${(content.length / 1e6).toFixed(1)} Mo, signé`)
