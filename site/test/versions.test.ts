import assert from 'node:assert/strict'
import { mkdtempSync, rmSync, writeFileSync } from 'node:fs'
import { tmpdir } from 'node:os'
import { join } from 'node:path'
import { after, test } from 'node:test'
import { startService } from './helpers.ts'

const folder = mkdtempSync(join(tmpdir(), 'alpha-versions-'))
const bytes = Buffer.alloc(300_000, 7)
writeFileSync(join(folder, 'windows.json'), '{"payload":"{}"}')
writeFileSync(join(folder, 'alpha-windows-1.2.3.exe'), bytes)
writeFileSync(join(folder, 'secret.txt'), 'non')
const service = await startService({ versionsPath: folder })
after(() => {
  service.stop()
  rmSync(folder, { recursive: true })
})

test('a version is handed over whole, its sheet never kept', async () => {
  const sheet = await fetch(`${service.base}/versions/windows.json`)
  assert.equal(sheet.headers.get('cache-control'), 'no-store')
  assert.deepEqual(await sheet.json(), { payload: '{}' })
  const file = await fetch(`${service.base}/versions/alpha-windows-1.2.3.exe`)
  assert.match(file.headers.get('content-disposition')!, /alpha-windows-1\.2\.3\.exe/)
  assert.ok(Buffer.from(await file.arrayBuffer()).equals(bytes))
  const head = await fetch(`${service.base}/versions/alpha-windows-1.2.3.exe`, { method: 'HEAD' })
  assert.equal(head.headers.get('content-length'), '300000')
})

test('a short address leads to the latest package', async () => {
  const sheet = (file: string) => JSON.stringify({ payload: JSON.stringify({ file }) })
  const ask = (path: string) => fetch(service.base + path, { redirect: 'manual' })
  assert.equal((await ask('/android')).status, 404)
  writeFileSync(join(folder, 'android.json'), sheet('alpha-android-1.2.3.apk'))
  const answer = await ask('/android')
  assert.equal(answer.status, 302)
  assert.equal(answer.headers.get('location'), '/versions/alpha-android-1.2.3.apk')
  writeFileSync(join(folder, 'android.json'), sheet('//ailleurs.example/x.apk'))
  assert.equal((await ask('/android')).status, 404)
  rmSync(join(folder, 'android.json'))
  writeFileSync(join(folder, 'windows.json'), sheet('alpha-windows-1.2.3.exe'))
  assert.equal((await ask('/windows')).headers.get('location'), '/versions/alpha-windows-1.2.3.exe')
  writeFileSync(join(folder, 'windows.json'), '{"payload":"{}"}')
})

test('nothing else is read from the disk', async () => {
  for (const name of ['secret.txt', 'android.json', 'alpha-windows-9.9.9.exe', '..%2Fsecret.txt', '%2e%2e/secret.txt', '']) {
    assert.equal((await fetch(`${service.base}/versions/${name}`)).status, 404, name)
  }
  const sent = await fetch(`${service.base}/versions/windows.json`, { method: 'POST' })
  assert.equal(sent.status, 404)
})
