// Made by scripts/logo.mjs: not to be changed by hand.
import 'dart:ui';

/// The letter, in one stroke around the origin.
const logoLetter =
    'M72,-60 C40,10 8,60 -32,60 C-66,60 -90,33 -90,0 C-90,-33 -66,-60 -32,-60 C4,-60 28,-20 40,18 C50,48 60,61 82,60';
const logoStroke = 26.0;

/// What plays inside the letter.
const logoPlay = 'M-50,-21 L-50,21 L-14,0 Z';

/// From the centre of the letter to its furthest point.
const logoReach = 115.0;

/// The word, on its own baseline.
const logoWord =
    'M0,0 L33,-88 L66,0 M12,-31 L54,-31 M90,-91 L90,0 M116,-58 L116,30 M116,-29 A29,29 0 1,1 174,-29 A29,29 0 1,1 116,-29 Z M200,-91 L200,0 M200,-32 A26,26 0 0,1 252,-32 L252,0 M278,-29 A29,29 0 1,1 336,-29 A29,29 0 1,1 278,-29 Z M336,-58 L336,0';
const logoWordStroke = 15.0;
const logoWordPlace = Offset(134, 56);
const logoWordScale = 1.3;

/// The letter and the word together.
const logoBox = Rect.fromLTWH(-112, -92, 700, 206);
