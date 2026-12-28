/// The languages offered for the sound and the subtitles, with the codes the
/// player looks for, the best first. The place in this list is written in the
/// settings, from 1: add at the end only.
const preferredLanguages = [
  (name: 'Français', codes: 'fr,fre,fra'),
  // French channels call the original version "qaa".
  (name: 'Anglais', codes: 'en,eng,qaa'),
  (name: 'Espagnol', codes: 'es,spa'),
  (name: 'Allemand', codes: 'de,ger,deu'),
  (name: 'Italien', codes: 'it,ita'),
  (name: 'Portugais', codes: 'pt,por'),
  (name: 'Arabe', codes: 'ar,ara'),
];

/// Nothing chosen: the first track of the video.
const anyLanguage = 0;

/// Only the few lines said in another language. Often told by the name alone,
/// which the player does not read.
bool isForcedName(String? title) =>
    title != null && RegExp('forc(ed|é)', caseSensitive: false).hasMatch(title);

/// What the player expects, empty for [anyLanguage].
String languageCodes(int choice) => choice == anyLanguage
    ? ''
    : preferredLanguages[choice - 1].codes;
