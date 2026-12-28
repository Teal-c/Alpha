// Local test server: a fake Xtream account and an M3U playlist, with test
// patterns made by ffmpeg. No real channel. Usage: node scripts/faux-serveur.mjs
import { spawn } from 'node:child_process'
import { createServer } from 'node:http'
import { gzipSync } from 'node:zlib'
import { catalogue, serveCatalogue } from './faux-catalogue.mjs'

const PORT = 8090
const ACCOUNT = { username: 'demo', password: 'demo' }
const CHANNELS = [
  { id: 1, name: 'Mire couleur', group: '1', video: 'testsrc2=size=1280x720:rate=25', tone: 330, logo: 'marge' },
  { id: 2, name: 'Barres étalon', group: '1', video: 'smptehdbars=size=1280x720:rate=25', tone: 440, logo: 'blanc' },
  { id: 3, name: 'Jardin fractal', group: '2', video: 'mandelbrot=size=960x540:rate=25', tone: 220, logo: 'petit' },
  { id: 4, name: 'Chaîne muette', group: '2', video: null, logo: 'fond' },
]
const GROUPS = { 1: 'Mires', 2: 'Expériences' }
const TITLES = ['Le grand réglage', 'Nuances du soir', 'Atelier des pixels', 'Lignes et contrastes']

/** Until then the channels are refused, as when a connection is still counted. */
let refusedUntil = 0

const stamp = (date) => `${date.toISOString().replace(/[-:T]/g, '').slice(0, 14)} +0000`

function guide() {
  const start = Math.floor(Date.now() / 1800e3) * 1800e3 - 72 * 3600e3
  // As real guides do, half of the slots are announced twice, a minute apart.
  // The last channel is left out, as real guides do: only asked alone it answers.
  const items = CHANNELS.slice(0, 3).flatMap(({ id }) => Array.from({ length: 6 * 96 }, (_, n) => {
    const i = Math.floor(n / 2)
    const again = n % 2
    if (again && i % 2) return ''
    const from = new Date(start + i * 1800e3 + again * 60e3)
    const to = new Date(start + (i + 1) * 1800e3)
    return `<programme start="${stamp(from)}" stop="${stamp(to)}" channel="essai.${id}"><title>${TITLES[(i + id) % 4]}</title><desc>Programme fictif, créé pour les essais d’Alpha.</desc></programme>`
  }))
  return gzipSync(`<?xml version="1.0" encoding="UTF-8"?><tv>${items.join('')}</tv>`)
}

/** The programmes of one channel, texts in base 64. */
function listings(id) {
  const start = Math.floor(Date.now() / 1800e3) * 1800 - 72 * 3600
  const pack = (text) => Buffer.from(text).toString('base64')
  return Array.from({ length: 6 * 48 }, (_, i) => ({ title: pack(TITLES[(i + id) % 4]), description: pack('Programme fictif, demandé pour cette chaîne.'),
    start_timestamp: String(start + i * 1800), stop_timestamp: String(start + (i + 1) * 1800) }))
}

/** As many subscriptions do, a second connection to a past programme cuts both. */
let watched = null

function past(channel, request, response) {
  if (watched) {
    watched.destroy()
    return response.writeHead(403).end()
  }
  watched = response
  response.on('close', () => { watched = null })
  const from = Number(request.headers.range?.match(/\d+/)?.[0] ?? 0)
  // The other address is slow to answer, as a server that looks for the file.
  const wait = request.url.startsWith('/streaming/') ? 7000 : 0
  setTimeout(() => {
    if (response.destroyed) return
    stream(channel, response, { 'Accept-Ranges': 'bytes', 'Content-Length': 9e8 - from })
  }, wait)
}

function stream(channel, response, headers = {}) {
  if (!channel?.video) return response.writeHead(404).end()
  response.writeHead(200, { 'Content-Type': 'video/mp2t', ...headers })
  const ffmpeg = spawn('ffmpeg', ['-loglevel', 'error', '-re', '-f', 'lavfi', '-i', channel.video,
    '-f', 'lavfi', '-i', `sine=frequency=${channel.tone}:sample_rate=48000`,
    '-c:v', 'libx264', '-preset', 'ultrafast', '-tune', 'zerolatency', '-g', '25', '-pix_fmt', 'yuv420p',
    '-c:a', 'aac', '-af', 'volume=0.05', '-f', 'mpegts', 'pipe:1'], { stdio: ['ignore', 'pipe', 'inherit'] })
  ffmpeg.stdout.pipe(response)
  response.on('close', () => ffmpeg.kill())
}

function api(action, query) {
  const titles = catalogue(action, query)
  if (titles) return titles
  if (action === 'get_live_categories') {
    return Object.entries(GROUPS).map(([category_id, category_name]) => ({ category_id, category_name }))
  }
  if (action === 'get_live_streams') {
    return CHANNELS.map(({ id, name, group, logo }) => ({ num: id, stream_id: id, name, category_id: group, stream_icon: `http://127.0.0.1:${PORT}/logos/${logo}.png`, epg_channel_id: `essai.${id}`, tv_archive: id === 3 ? 0 : 1, tv_archive_duration: id === 3 ? 0 : 3 }))
  }
  if (action === 'get_simple_data_table') return { epg_listings: listings(Number(query.get('stream_id'))) }
  // The clock runs one hour ahead of UTC, as a server in Paris would.
  const now = Math.floor(Date.now() / 1000)
  return {
    user_info: { auth: 1, status: 'Active' },
    server_info: { timestamp_now: now, time_now: new Date((now + 3600) * 1000).toISOString().slice(0, 19).replace('T', ' ') },
  }
}

createServer((request, response) => {
  const url = new URL(request.url, `http://127.0.0.1:${PORT}`)
  const allowed = url.searchParams.get('username') === ACCOUNT.username && url.searchParams.get('password') === ACCOUNT.password
  const live = url.pathname.match(/^\/live\/demo\/demo\/(\d+)\.ts$/)
  // The second channel only knows the other address.
  const path = url.pathname.match(/^\/timeshift\/demo\/demo\/\d+\/\d{4}-\d{2}-\d{2}:\d{2}-\d{2}\/([134])\.ts$/)
  const query = url.pathname === '/streaming/timeshift.php' && allowed && /^\d{4}-\d{2}-\d{2}:\d{2}-\d{2}$/.test(url.searchParams.get('start'))
  const asked = path?.[1] ?? (query && url.searchParams.get('stream'))
  if (asked) return past(CHANNELS.find(({ id }) => id === Number(asked)), request, response)
  if (live && Date.now() < refusedUntil) return response.writeHead(403).end()
  if (live) return stream(CHANNELS.find(({ id }) => id === Number(live[1])), response)
  if (url.pathname === '/essai/refuser') {
    refusedUntil = Date.now() + Number(url.searchParams.get('secondes')) * 1000
    return response.end()
  }
  if (serveCatalogue(url.pathname, request, response)) return
  if (url.pathname === '/player_api.php') {
    response.setHeader('Content-Type', 'application/json')
    return response.end(JSON.stringify(allowed ? api(url.searchParams.get('action'), url.searchParams) : { user_info: { auth: 0 } }))
  }
  if (url.pathname === '/xmltv.php' && allowed) return response.end(guide())
  if (url.pathname === '/liste.m3u') {
    const lines = CHANNELS.map(({ id, name, group }) => `#EXTINF:-1 tvg-id="essai.${id}" group-title="${GROUPS[group]}",${name}\nhttp://127.0.0.1:${PORT}/live/demo/demo/${id}.ts`)
    return response.end(`#EXTM3U url-tvg="http://127.0.0.1:${PORT}/xmltv.php?username=demo&password=demo"\n${lines.join('\n')}\n`)
  }
  response.writeHead(404).end()
}).listen(PORT, '127.0.0.1', () => console.log(`Faux serveur prêt : http://127.0.0.1:${PORT} (demo / demo)`))
