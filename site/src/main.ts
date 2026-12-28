import { readConfig } from './config.ts'
import { buildServer } from './server.ts'

const config = readConfig(process.env)
const server = buildServer(config)
server.listen(config.port, () => console.log(`Alpha : port ${config.port}`))

for (const signal of ['SIGINT', 'SIGTERM'] as const) {
  process.once(signal, () => {
    server.close()
    server.closeAllConnections()
  })
}
