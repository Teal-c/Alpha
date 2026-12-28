/*
 * What was watched, put in order: one line per film or series, the episodes of
 * a series under their season. The account only knows the videos that were
 * watched or marked as seen, never the whole series.
 */

/** The end credits do not count: the same share as in the application. */
const END = 0.94
const EPISODE = /^(.*), S(\d+) É(\d+)$/s

export const KINDS = { all: 'Tous', film: 'Films', series: 'Séries' }

export const isSeen = ({ at, length, marked }) => Boolean(marked) || at / length > END

/** The key of a title says it: "a1/film:12", "a1/series:7". */
export const kindOf = (title) => (/^[^/]+\/series:/.test(title) ? 'series' : 'film')

export const isKind = (kind, title) => kind === 'all' || kindOf(title) === kind

/** The name of an episode holds its place: "Ma série, S2 É3". */
function opened([key, value]) {
  const [, series, season, number] = EPISODE.exec(value.name ?? '') ?? []
  return { key, ...value, series, season: season && Number(season), number: number && Number(number) }
}

/** What was watched comes before what was only marked, then the latest. */
const latestOf = (videos) => videos.reduce((last, video) =>
  Boolean(video.marked) === Boolean(last.marked)
    ? (video.when > last.when ? video : last)
    : (last.marked ? video : last))

/** The episodes whose place is unknown go last, under no number. */
function seasonsOf(videos) {
  const seasons = Map.groupBy(videos, ({ season }) => season)
  return [...seasons]
    .sort(([a], [b]) => (a ?? Infinity) - (b ?? Infinity))
    .map(([number, episodes]) => ({
      number,
      episodes: episodes.sort((a, b) => (a.number ?? 0) - (b.number ?? 0) || a.when - b.when),
    }))
}

/** Films and series, the latest first. */
export function titlesOf(watched) {
  const titles = Map.groupBy(watched.map(opened), ({ title }) => title)
  return [...titles].map(([key, videos]) => {
    const kind = kindOf(key)
    const last = latestOf(videos)
    const name = kind === 'film' ? last.name : last.series ?? videos.find(({ series }) => series)?.series ?? last.name
    return { key, kind, name: name || 'Titre sans nom', last, videos, seasons: kind === 'series' ? seasonsOf(videos) : [] }
  }).sort((a, b) => b.last.when - a.last.when)
}
