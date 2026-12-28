// Fake films and series for the local test server, made by ffmpeg.
import { spawnSync } from 'node:child_process'
import { createReadStream, existsSync, mkdirSync, readFileSync, statSync } from 'node:fs'
import { tmpdir } from 'node:os'
import { join } from 'node:path'

const folder = join(tmpdir(), 'alpha-faux-catalogue')
const FILMS = ['La Mire et le Phare', 'Bruit blanc', 'Sept lignes', 'Le Dernier Pixel', 'Contre-jour', 'Trame de nuit',
  'Les Barres de juillet', 'Vingt-cinq images', 'Hors champ', 'Le Signal', 'Fondu au noir', 'Grand écran']
const SERIES = ['Régie finale', 'Les Fréquences', 'Studio 4']
const HUES = [12, 200, 95, 280, 35, 160, 320, 60, 230, 0, 180, 300]

function make(file, options) {
  const path = join(folder, file)
  if (existsSync(path)) return path
  mkdirSync(folder, { recursive: true })
  spawnSync('ffmpeg', ['-loglevel', 'error', '-y', ...options, path], { stdio: 'inherit' })
  return path
}

const video = () => make('video.mp4', ['-f', 'lavfi', '-i', 'testsrc2=size=640x360:rate=12', '-f', 'lavfi', '-i', 'sine=frequency=300',
  '-t', '600', '-c:v', 'libx264', '-preset', 'ultrafast', '-g', '24', '-pix_fmt', 'yuv420p', '-c:a', 'aac', '-af', 'volume=0.05', '-movflags', '+faststart'])
const poster = (index) => make(`affiche-${index}.jpg`, ['-f', 'lavfi', '-i',
  `gradients=size=300x450:c0=0xffffff:c1=0x203040:n=2:seed=${index + 1},hue=h=${HUES[index % 12]}:s=3,colorbalance=rs=${(index % 3) / 3}:bs=${((index + 1) % 3) / 3}`, '-frames:v', '1'])

const still = (index) => make(`vignette-${index}.jpg`, ['-f', 'lavfi', '-i',
  `gradients=size=400x225:c0=0xf0e0c0:c1=0x102030:n=2:seed=${index + 40},hue=h=${HUES[index % 12]}:s=2`, '-frames:v', '1'])

const box = (x, y, width, height, color) => `drawbox=${x}:${y}:${width}:${height}:${color}:fill:replace=1`
const LOGOS = {
  // White on nothing, as many real logos: lost on a light ground.
  blanc: ['black@0:s=160x80', box(0, 20, 160, 14, 'white'), box(0, 46, 110, 14, 'white')],
  // Small in the middle of a large empty square, clear or white.
  marge: ['black@0:s=500x500', box(200, 225, 100, 24, '0xff8800'), box(200, 255, 100, 20, 'white')],
  fond: ['white:s=400x400', box(150, 180, 100, 40, '0x0055cc')],
  petit: ['black@0:s=40x24', box(0, 0, 40, 10, '0x33cc66'), box(0, 14, 40, 10, 'white')],
}
const logo = (name) => {
  const [ground, ...boxes] = LOGOS[name]
  return make(`logo-${name}.png`, ['-f', 'lavfi', '-i', `color=c=${ground},format=rgba,${boxes.join(',')}`, '-frames:v', '1'])
}

// Ready before the first request.
video()
for (const name of Object.keys(LOGOS)) logo(name)
for (const index of FILMS.keys()) poster(index)
for (let index = 1; index <= 7; index++) still(index)

const image = (index) => `http://127.0.0.1:8090/affiches/${index}.jpg`
const film = (name, index) => ({ stream_id: 100 + index, name, category_id: index % 2 ? '11' : '10', stream_icon: index === 9 ? '' : image(index),
  rating: String(5 + (index % 5) * 0.9), added: String(1700000000 + index * 1000), container_extension: 'mp4', year: String(2015 + index) })
const show = (name, index) => ({ series_id: 200 + index, name, category_id: '20', cover: image(index + 4), rating: 7.5, releaseDate: `${2020 + index}-05-01`, last_modified: String(1700000000 + index * 1000) })
const episode = (serie, season, number) => ({ id: String(serie * 100 + season * 10 + number), episode_num: number, season, title: `Prise ${number}`,
  container_extension: 'mp4', info: { duration_secs: 600,
    plot: 'Épisode fictif : la régie perd une ligne, puis la retrouve là où personne ne la cherchait. Rien ne dit encore qui l’avait débranchée.',
    // As on a real server: one without picture, one gone, a season without any.
    ...(season === 1 && { movie_image: number === 3 ? '' : number === 4 ? 'http://127.0.0.1:8090/vignettes/absente.jpg' : `http://127.0.0.1:8090/vignettes/${number}.jpg` }) } })

export function catalogue(action, query) {
  switch (action) {
    case 'get_vod_categories': return [{ category_id: '10', category_name: 'Longs réglages' }, { category_id: '11', category_name: 'Essais' }]
    case 'get_vod_streams': return FILMS.map(film)
    case 'get_series_categories': return [{ category_id: '20', category_name: 'Feuilletons' }]
    case 'get_series': return SERIES.map(show)
    case 'get_vod_info': return { info: { plot: 'Un technicien règle une mire, une ligne après l’autre. Film fictif, créé pour les essais d’Alpha.',
      genre: 'Expérimental', director: 'Personne', cast: 'Une mire, un phare', duration_secs: 600, backdrop_path: [image(Number(query.get('vod_id')) - 100)] } }
    case 'get_series_info': {
      const id = Number(query.get('series_id'))
      return { info: { plot: 'Série fictive, créée pour les essais d’Alpha.', genre: 'Drame', backdrop_path: [] },
        episodes: { 1: [1, 2, 3, 4, 5, 6, 7].map((n) => episode(id, 1, n)), 2: [1, 2].map((n) => episode(id, 2, n)) } }
    }
  }
}

/** Sends a file, whole or in part: seeking in a film needs ranges. */
function send(path, type, request, response) {
  const { size } = statSync(path)
  const range = request.headers.range?.match(/bytes=(\d+)-(\d*)/)
  const start = range ? Number(range[1]) : 0
  const end = range?.[2] ? Number(range[2]) : size - 1
  response.writeHead(range ? 206 : 200, { 'Content-Type': type, 'Accept-Ranges': 'bytes', 'Content-Length': end - start + 1,
    ...(range && { 'Content-Range': `bytes ${start}-${end}/${size}` }) })
  createReadStream(path, { start, end }).pipe(response)
}

export function serveCatalogue(path, request, response) {
  if (/^\/(movie|series)\/demo\/demo\/\d+\.mp4$/.test(path)) send(video(), 'video/mp4', request, response)
  else if (/^\/affiches\/\d+\.jpg$/.test(path)) response.writeHead(200, { 'Content-Type': 'image/jpeg' }).end(readFileSync(poster(Number(path.match(/\d+/)[0]))))
  else if (/^\/vignettes\/[1-7]\.jpg$/.test(path)) response.writeHead(200, { 'Content-Type': 'image/jpeg' }).end(readFileSync(still(Number(path.match(/\d+/)[0]))))
  else if (LOGOS[path.match(/^\/logos\/(\w+)\.png$/)?.[1]]) response.writeHead(200, { 'Content-Type': 'image/png' }).end(readFileSync(logo(path.slice(7, -4))))
  else return false
  return true
}
