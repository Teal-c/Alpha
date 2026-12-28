// Draws the letter of the logo as a Windows icon, without any other program.
import { crc32, deflateSync } from 'node:zlib'

/** The points along a path made of M, L, C and Z. */
function pointsOf(path) {
  const points = []
  let x = 0, y = 0
  for (const part of path.match(/[MLCZ][^MLCZ]*/g)) {
    const n = (part.slice(1).match(/-?[\d.]+/g) ?? []).map(Number)
    if (part[0] === 'Z') continue
    if (part[0] === 'C') {
      const [a, b, c, d, e, f] = n
      for (let i = 1; i <= 16; i++) {
        const t = i / 16, u = 1 - t
        points.push([u ** 3 * x + 3 * u * u * t * a + 3 * u * t * t * c + t ** 3 * e, u ** 3 * y + 3 * u * u * t * b + 3 * u * t * t * d + t ** 3 * f])
      }
      ;[x, y] = [e, f]
      continue
    }
    ;[x, y] = n
    points.push([x, y])
  }
  return points
}

function isIn(points, x, y) {
  let inside = false
  for (let i = 0, j = points.length - 1; i < points.length; j = i++) {
    const [ax, ay] = points[i], [bx, by] = points[j]
    if (ay > y !== by > y && x < ((bx - ax) * (y - ay)) / (by - ay) + ax) inside = !inside
  }
  return inside
}

/** Whether (x, y) is at most [reach] away from the line through [points]. */
function isNear(points, x, y, reach) {
  for (let i = 1; i < points.length; i++) {
    const [ax, ay] = points[i - 1], [bx, by] = points[i]
    const dx = bx - ax, dy = by - ay
    const t = Math.min(1, Math.max(0, ((x - ax) * dx + (y - ay) * dy) / (dx * dx + dy * dy || 1)))
    if (Math.hypot(x - ax - t * dx, y - ay - t * dy) <= reach) return true
  }
  return false
}

const rgb = (hex) => [1, 3, 5].map((at) => parseInt(hex.slice(at, at + 2), 16))

function chunk(type, data) {
  const body = Buffer.concat([Buffer.from(type), data]), out = Buffer.alloc(body.length + 8)
  out.writeUInt32BE(data.length, 0)
  body.copy(out, 4)
  out.writeUInt32BE(crc32(body), body.length + 4)
  return out
}

function png(size, colour) {
  const rows = Buffer.alloc(size * (size * 4 + 1)), n = size > 64 ? 4 : 8
  for (let y = 0; y < size; y++) for (let x = 0; x < size; x++) {
    const sum = [0, 0, 0]
    let seen = 0
    for (let i = 0; i < n * n; i++) {
      const c = colour((x + (i % n + 0.5) / n) / size, (y + (Math.floor(i / n) + 0.5) / n) / size)
      if (!c) continue
      seen++
      for (let k = 0; k < 3; k++) sum[k] += c[k]
    }
    const at = y * (size * 4 + 1) + 1 + x * 4
    for (let k = 0; k < 3; k++) rows[at + k] = seen ? Math.round(sum[k] / seen) : 0
    rows[at + 3] = Math.round((seen * 255) / (n * n))
  }
  const head = Buffer.alloc(13)
  head.writeUInt32BE(size, 0)
  head.writeUInt32BE(size, 4)
  head[8] = 8
  head[9] = 6
  return Buffer.concat([Buffer.from([137, 80, 78, 71, 13, 10, 26, 10]), chunk('IHDR', head), chunk('IDAT', deflateSync(rows)), chunk('IEND', Buffer.alloc(0))])
}

export function icon({ letter, play, stroke, black, white, accent }) {
  const line = pointsOf(letter), inner = pointsOf(play)
  const edge = [...inner, inner[0]]
  const [dark, light, warm] = [black, white, accent].map(rgb)
  const images = [16, 20, 24, 32, 40, 48, 64, 128, 256].map((size) => {
    // Small, the letter takes more of the place, with a thicker stroke.
    const small = size < 40
    const scale = 1 / (small ? 0.0042 : 0.232 / 64), reach = (small ? stroke * 1.15 : stroke) / 2
    return {
      size,
      data: png(size, (u, v) => {
        const dx = Math.max(0.22 - u, u - 0.78, 0), dy = Math.max(0.22 - v, v - 0.78, 0)
        if (Math.hypot(dx, dy) > 0.22) return null
        const x = (u - 0.512) * scale, y = (v - 0.5) * scale
        if (isIn(inner, x, y) || isNear(edge, x, y, 4)) return warm
        return isNear(line, x, y, reach) ? light : dark
      }),
    }
  })
  const header = Buffer.alloc(6 + 16 * images.length)
  header.writeUInt16LE(1, 2)
  header.writeUInt16LE(images.length, 4)
  let offset = header.length
  images.forEach(({ size, data }, i) => {
    const at = 6 + 16 * i
    header[at] = header[at + 1] = size % 256
    header.writeUInt16LE(1, at + 4)
    header.writeUInt16LE(32, at + 6)
    header.writeUInt32LE(data.length, at + 8)
    header.writeUInt32LE(offset, at + 12)
    offset += data.length
  })
  return Buffer.concat([header, ...images.map(({ data }) => data)])
}
