import assert from 'node:assert/strict'
import { mkdirSync, mkdtempSync, rmSync, writeFileSync } from 'node:fs'
import { tmpdir } from 'node:os'
import { join } from 'node:path'
import { after, test } from 'node:test'
import { startService } from './helpers.ts'

const data = mkdtempSync(join(tmpdir(), 'alpha-flatpak-'))
const folder = join(data, 'flatpak')
const OBJECT = `objects/ab/${'c'.repeat(62)}.filez`
const DELTA = 'deltas/Qg/7cc2D0miOwoNuWhCDtVP1cMrB+lm_iLc7aXW29IU8/superblock'
for (const [name, content] of Object.entries({
  config: '[core]', summary: 'list', 'summary.idx.sig': 'signature', 'alpha.flatpakref': '[Flatpak Ref]',
  [OBJECT]: 'object', [DELTA]: 'delta', 'state/key': 'non', '../secret.txt': 'non',
})) {
  mkdirSync(join(folder, name, '..'), { recursive: true })
  writeFileSync(join(folder, name), content)
}
const service = await startService({ flatpakPath: folder })
after(() => {
  service.stop()
  rmSync(data, { recursive: true })
})
const ask = (path: string) => fetch(service.base + path)

test('what changes is never kept, what cannot change always is', async () => {
  for (const [name, content] of [['config', '[core]'], ['summary', 'list'], ['summary.idx.sig', 'signature']]) {
    const answer = await ask(`/flatpak/${name}`)
    assert.equal(answer.headers.get('cache-control'), 'no-store')
    assert.equal(await answer.text(), content)
  }
  for (const [name, content] of [[OBJECT, 'object'], [DELTA, 'delta'], [DELTA.replace('+', '%2B'), 'delta']]) {
    const answer = await ask(`/flatpak/${name}`)
    assert.match(answer.headers.get('cache-control')!, /immutable/)
    assert.equal(await answer.text(), content)
  }
})

test('one short address installs Alpha', async () => {
  const answer = await ask('/linux')
  assert.equal(answer.headers.get('content-type'), 'application/vnd.flatpak.ref')
  assert.equal(await answer.text(), '[Flatpak Ref]')
})

test('nothing else is read from the disk', async () => {
  for (const name of ['state/key', '..%2Fsecret.txt', 'objects/..%2F..%2F..%2Fsecret.txt', 'objects/ab', 'objects/%ZZ', 'refs/heads/x', '']) {
    assert.equal((await ask(`/flatpak/${name}`)).status, 404, name)
  }
})
