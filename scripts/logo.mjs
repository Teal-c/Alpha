// The logo, drawn here with a few strokes, and every file made from it: pages
// of the site, Windows icon, Android icon and banner, and the paths that the
// application draws. To have your own, change the strokes and the colours.
//   node scripts/logo.mjs
import { mkdirSync, writeFileSync } from 'node:fs'
import { dirname } from 'node:path'
import { fileURLToPath } from 'node:url'
import { icon } from './logo-ico.mjs'

const BLACK = '#0E1013', WHITE = '#ECE9E4', ACCENT = '#FF3355'

// The letter alpha in one stroke, around the origin, and what plays inside.
const letter = 'M72,-60 C40,10 8,60 -32,60 C-66,60 -90,33 -90,0 C-90,-33 -66,-60 -32,-60 C4,-60 28,-20 40,18 C50,48 60,61 82,60'
const play = 'M-50,-21 L-50,21 L-14,0 Z'
const STROKE = 26, REACH = 115

// The word, on its own baseline.
const word = [
  'M0,0 L33,-88 L66,0 M12,-31 L54,-31',
  'M90,-91 L90,0',
  'M116,-58 L116,30 M116,-29 A29,29 0 1,1 174,-29 A29,29 0 1,1 116,-29 Z',
  'M200,-91 L200,0 M200,-32 A26,26 0 0,1 252,-32 L252,0',
  'M278,-29 A29,29 0 1,1 336,-29 A29,29 0 1,1 278,-29 Z M336,-58 L336,0',
].join(' ')
const WORD = { stroke: 15, x: 134, y: 56, scale: 1.3 }
const BOX = { x: -112, y: -92, width: 700, height: 206 }

const at = (path) => new URL(`../${path}`, import.meta.url)
const write = (path, content) => {
  mkdirSync(dirname(fileURLToPath(at(path))), { recursive: true })
  writeFileSync(at(path), content)
}

const line = (d, width, more = '') =>
  `<path fill="none" stroke="${WHITE}" stroke-width="${width}" stroke-linecap="round" stroke-linejoin="round"${more} d="${d}"/>`
const symbol = `${line(letter, STROKE)}
  <path fill="${ACCENT}" stroke="${ACCENT}" stroke-width="8" stroke-linejoin="round" d="${play}"/>`
const svg = (box, body) => `<svg xmlns="http://www.w3.org/2000/svg" viewBox="${box}">\n  ${body}\n</svg>\n`

const full = svg(Object.values(BOX).join(' '), `${symbol}
  ${line(word, WORD.stroke, ` transform="translate(${WORD.x} ${WORD.y}) scale(${WORD.scale})"`)}`)
const alone = svg('-116 -116 232 232', symbol)
const badge = svg('0 0 64 64', `<rect width="64" height="64" rx="14" fill="${BLACK}"/>
  <g transform="translate(32.8 32) scale(0.232)">
  ${symbol}
  </g>`)
write('ressources/logo/alpha.svg', full)
write('ressources/logo/symbole.svg', alone)
write('ressources/logo/icone.svg', badge)
write('site/web/alpha.svg', full)
write('site/web/symbole.svg', alone)
write('site/web/logo.svg', badge)

// Android: the same shapes, in its own words.
const vector = (width, height, view, body) => `<vector xmlns:android="http://schemas.android.com/apk/res/android" android:width="${width}dp" android:height="${height}dp" android:viewportWidth="${view[0]}" android:viewportHeight="${view[1]}">
${body}
</vector>
`
const fill = (color, data) => `<path android:fillColor="${color}" android:pathData="${data}" />`
const stroke = (color, width, data, more = '') =>
  `<path${more} android:strokeColor="${color}" android:strokeWidth="${width}" android:strokeLineCap="round" android:strokeLineJoin="round" android:pathData="${data}" />`
const group = (x, y, scale, body) => `  <group android:translateX="${x}" android:translateY="${y}" android:scaleX="${scale.toFixed(4)}" android:scaleY="${scale.toFixed(4)}">
    ${body}
  </group>`
const drawn = (x, y, scale) => group(x, y, scale, `${stroke(WHITE, STROKE, letter)}
    ${stroke(ACCENT, 8, play, ` android:fillColor="${ACCENT}"`)}`)
const res = 'app/android/app/src/main/res/drawable'
write(`${res}/mark.xml`, vector(108, 108, [108, 108], drawn(55, 54, 33 / REACH)))
write(`${res}/icon_plain.xml`, vector(48, 48, [64, 64],
  `  ${fill(BLACK, 'M14,0 H50 A14,14 0,0 1,64 14 V50 A14,14 0,0 1,50 64 H14 A14,14 0,0 1,0 50 V14 A14,14 0,0 1,14 0 Z')}\n${drawn(32.8, 32, 0.232)}`))
// The whole logo, 256 wide in a banner of 320 by 180.
const k = 256 / BOX.width
const inBanner = (x, y) => [32 + (x - BOX.x) * k, 90 + y * k].map((n) => +n.toFixed(3))
write(`${res}/banner.xml`, vector(320, 180, [320, 180], `  ${fill(BLACK, 'M0,0 H320 V180 H0 Z')}
${drawn(...inBanner(0, 0), k)}
${group(...inBanner(WORD.x, WORD.y), WORD.scale * k, stroke(WHITE, WORD.stroke, word))}`))

write('app/lib/ui/widgets/logo_paths.dart', `// Made by scripts/logo.mjs: not to be changed by hand.
import 'dart:ui';

/// The letter, in one stroke around the origin.
const logoLetter =
    '${letter}';
const logoStroke = ${STROKE}.0;

/// What plays inside the letter.
const logoPlay = '${play}';

/// From the centre of the letter to its furthest point.
const logoReach = ${REACH}.0;

/// The word, on its own baseline.
const logoWord =
    '${word}';
const logoWordStroke = ${WORD.stroke}.0;
const logoWordPlace = Offset(${WORD.x}, ${WORD.y});
const logoWordScale = ${WORD.scale};

/// The letter and the word together.
const logoBox = Rect.fromLTWH(${BOX.x}, ${BOX.y}, ${BOX.width}, ${BOX.height});
`)
write('app/windows/runner/resources/app_icon.ico', icon({ letter, play, stroke: STROKE, black: BLACK, white: WHITE, accent: ACCENT }))
