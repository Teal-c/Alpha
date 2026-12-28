import { join } from 'node:path'

export interface Config {
  port: number
  dataPath: string
  /** Where the published versions of the application are. */
  versionsPath: string
  /** Where the repository of the Linux version is. */
  flatpakPath: string
  /** The account that adds the others and reads the journal. Empty: nobody. */
  adminEmail: string
  /** Proxies in front of the service, each adding one address. */
  proxyHops: number
  /** Reads the films and series on TMDB. Empty: no such pages. */
  tmdbToken: string
}

export function readConfig(env: NodeJS.ProcessEnv): Config {
  const dataPath = env.ALPHA_DATA_PATH ?? './data'
  return {
    port: Number(env.PORT ?? 3000),
    dataPath,
    versionsPath: join(dataPath, 'versions'),
    flatpakPath: join(dataPath, 'flatpak'),
    adminEmail: (env.ADMIN_EMAIL ?? '').trim().toLowerCase(),
    proxyHops: Number(env.TRUST_PROXY_HOPS ?? 0),
    tmdbToken: (env.TMDB_TOKEN ?? '').trim(),
  }
}
