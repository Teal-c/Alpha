// Prints the public half of cles/publication.pem, that the application checks
// its updates with.
import { createPublicKey } from 'node:crypto'
import { readFileSync } from 'node:fs'

const key = createPublicKey(readFileSync(new URL('../cles/publication.pem', import.meta.url)))
console.log(Buffer.from(key.export({ format: 'jwk' }).x, 'base64url').toString('base64').replaceAll('+', '-').replaceAll('/', '_'))
