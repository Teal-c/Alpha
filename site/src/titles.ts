import { Refusal } from './http.ts'

export type TitleKind = 'film' | 'series'

export interface Person {
  name: string
  role: string
  photo: string | null
}

export interface Video {
  /** On YouTube. */
  id: string
  name: string
  type: string
  language: string
  country: string
}

export interface TitleSheet {
  plot: string
  rating: number
  votes: number
  backdrop: string | null
  makers: string[]
  cast: Person[]
  videos: Video[]
}

/** What we read of the answers of TMDB. */
interface Found {
  overview?: string
  vote_average?: number
  vote_count?: number
  backdrop_path?: string | null
  original_language?: string
  created_by?: { name: string }[]
  credits?: { cast?: FoundPerson[]; crew?: { name: string; job: string }[] }
  aggregate_credits?: { cast?: (FoundPerson & { roles?: { character: string }[] })[] }
  videos?: { results?: FoundVideo[] }
}
interface FoundPerson {
  name: string
  character?: string
  profile_path?: string | null
}
interface FoundVideo {
  key: string
  name: string
  site: string
  type: string
  official: boolean
  iso_639_1: string
  iso_3166_1: string
}

const API = 'https://api.themoviedb.org/3'
const PICTURES = 'https://image.tmdb.org/t/p'
const DAY = 24 * 3_600_000
const MOST_KEPT = 2000
const MOST_PEOPLE = 20
const MOST_VIDEOS = 40
const PATIENCE = 10_000

/** TMDB only gives the videos of the languages that are named. */
const LANGUAGES =
  'fr,en,null,es,de,it,pt,ja,ko,zh,cn,ru,hi,ta,te,tr,ar,he,fa,pl,nl,sv,da,no,fi,is,cs,hu,ro,el,uk,th,id,vi'

/** The first ones first in the list, inside a language. */
const TYPES = ['Trailer', 'Teaser', 'Clip', 'Featurette', 'Behind the Scenes', 'Bloopers', 'Opening Credits']

/** French first, then American, then the others: that of the title before. */
function placeOf(video: FoundVideo, original: string): number {
  if (video.iso_639_1 === 'fr') return video.iso_3166_1 === 'FR' ? 0 : 1
  if (video.iso_639_1 === 'en') return video.iso_3166_1 === 'US' ? 2 : 3
  return video.iso_639_1 === original ? 4 : 5
}

const typeOf = (video: FoundVideo): number => {
  const place = TYPES.indexOf(video.type)
  return place < 0 ? TYPES.length : place
}

export function sortVideos(videos: FoundVideo[], original: string): Video[] {
  return videos
    .filter((video) => video.site === 'YouTube' && /^[\w-]{6,20}$/.test(video.key))
    .sort((a, b) =>
      placeOf(a, original) - placeOf(b, original) ||
      typeOf(a) - typeOf(b) ||
      Number(b.official) - Number(a.official))
    .slice(0, MOST_VIDEOS)
    .map((video) => ({
      id: video.key,
      name: video.name,
      type: video.type,
      language: video.iso_639_1,
      country: video.iso_3166_1,
    }))
}

const picture = (path: string | null | undefined, size: string): string | null =>
  path ? `${PICTURES}/${size}${path}` : null

export function readSheet(found: Found): TitleSheet {
  const cast = found.aggregate_credits?.cast ?? found.credits?.cast ?? []
  const directors = (found.credits?.crew ?? []).filter(({ job }) => job === 'Director')
  return {
    plot: found.overview?.trim() ?? '',
    rating: found.vote_count ? found.vote_average ?? 0 : 0,
    votes: found.vote_count ?? 0,
    backdrop: picture(found.backdrop_path, 'w1280'),
    makers: [...new Set([...(found.created_by ?? []), ...directors].map(({ name }) => name))],
    cast: cast.slice(0, MOST_PEOPLE).map((person) => ({
      name: person.name,
      role: ('roles' in person ? person.roles?.[0]?.character : person.character) ?? '',
      photo: picture(person.profile_path, 'w185'),
    })),
    videos: sortVideos(found.videos?.results ?? [], found.original_language ?? ''),
  }
}

/**
 * Asks TMDB about a film or a series, for the applications: our key stays here.
 * Kept in the memory for a day, and never written: who asked is not known.
 */
export class Titles {
  #token: string
  #fetch: typeof fetch
  #kept = new Map<string, { until: number; sheet: Promise<TitleSheet | null> }>()

  constructor(token: string, ask: typeof fetch = fetch) {
    this.#token = token
    this.#fetch = ask
  }

  /** Null when TMDB does not have it. */
  of(kind: TitleKind, id: number): Promise<TitleSheet | null> {
    if (!this.#token) throw new Refusal(503, 'tmdb_absent')
    const key = `${kind}/${id}`
    const known = this.#kept.get(key)
    if (known && known.until > Date.now()) return known.sheet
    this.#kept.delete(key)
    for (const oldest of this.#kept.keys()) {
      if (this.#kept.size < MOST_KEPT) break
      this.#kept.delete(oldest)
    }
    const sheet = this.#ask(kind, id)
    this.#kept.set(key, { until: Date.now() + DAY, sheet })
    // A failure is not an answer: asked again the next time.
    sheet.catch(() => this.#kept.delete(key))
    return sheet
  }

  async #ask(kind: TitleKind, id: number): Promise<TitleSheet | null> {
    const film = kind === 'film'
    const wanted = new URLSearchParams({
      language: 'fr-FR',
      append_to_response: film ? 'credits,videos' : 'aggregate_credits,videos',
      include_video_language: LANGUAGES,
    })
    try {
      const response = await this.#fetch(`${API}/${film ? 'movie' : 'tv'}/${id}?${wanted}`, {
        headers: { Authorization: `Bearer ${this.#token}` },
        signal: AbortSignal.timeout(PATIENCE),
      })
      if (response.status === 404) return null
      if (response.ok) return readSheet(await response.json() as Found)
      console.error(`TMDB : réponse ${response.status}`)
    } catch (error) {
      console.error(`TMDB : ${error instanceof Error ? error.name : 'panne'}`)
    }
    throw new Refusal(502, 'tmdb_muet')
  }
}

export function readTitle(body: Record<string, unknown>): { kind: TitleKind; id: number } {
  const { kind, id } = body
  if (kind !== 'film' && kind !== 'series') throw new Refusal(400, 'genre_invalide')
  if (!Number.isSafeInteger(id) || (id as number) < 1) throw new Refusal(400, 'titre_invalide')
  return { kind, id: id as number }
}
