import 'package:material_ui/material_ui.dart';

import '../../core/models/title_facts.dart';
import '../alpha_theme.dart';
import '../widgets/kept_image.dart';

const _types = {
  'Trailer': 'Bande-annonce',
  'Teaser': 'Teaser',
  'Clip': 'Extrait',
  'Featurette': 'Reportage',
  'Behind the Scenes': 'Coulisses',
  'Bloopers': 'Bêtisier',
  'Opening Credits': 'Générique',
};

const _languages = {
  'fr': 'Français',
  'en': 'Anglais',
  'es': 'Espagnol',
  'de': 'Allemand',
  'it': 'Italien',
  'pt': 'Portugais',
  'ja': 'Japonais',
  'ko': 'Coréen',
  'zh': 'Chinois',
  'cn': 'Cantonais',
  'ru': 'Russe',
  'hi': 'Hindi',
  'tr': 'Turc',
  'ar': 'Arabe',
  'pl': 'Polonais',
  'nl': 'Néerlandais',
  'sv': 'Suédois',
  'da': 'Danois',
  'no': 'Norvégien',
  'fi': 'Finnois',
};

/// "Français, bande-annonce".
String trailerDetail(TitleVideo video) {
  final language = switch ((video.language, video.country)) {
    ('en', 'US') => 'Américain',
    ('fr', 'CA') => 'Français (Québec)',
    ('', _) || ('xx', _) => 'Sans paroles',
    (final code, _) => _languages[code] ?? code.toUpperCase(),
  };
  return '$language, ${(_types[video.type] ?? 'Vidéo').toLowerCase()}';
}

/// A video to choose, with its picture.
class TrailerRow extends StatelessWidget {
  const TrailerRow(this.video, {super.key, required this.lit, required this.onTap});

  static const height = 92.0;

  final TitleVideo video;
  final bool lit;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) => Semantics(
        button: true,
        selected: lit,
        child: InkWell(
          canRequestFocus: false,
          onTap: onTap,
          child: Container(
            height: height - 8,
            margin: const EdgeInsets.symmetric(vertical: 4),
            clipBehavior: Clip.antiAlias,
            decoration: BoxDecoration(
              color: lit ? Tone.lit : Tone.raised,
              borderRadius: BorderRadius.circular(10),
            ),
            child: Row(
              children: [
                AspectRatio(aspectRatio: 16 / 9, child: _picture()),
                const SizedBox(width: 16),
                Expanded(
                  child: Column(
                    mainAxisAlignment: MainAxisAlignment.center,
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        video.name,
                        maxLines: 2,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(
                          fontSize: 17,
                          height: 1.25,
                          color: lit ? Tone.onLit : Tone.text,
                        ),
                      ),
                      const SizedBox(height: 3),
                      Text(
                        trailerDetail(video),
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(
                          fontSize: 15,
                          color: lit ? Tone.onLit : Tone.soft,
                        ),
                      ),
                    ],
                  ),
                ),
                const SizedBox(width: 12),
              ],
            ),
          ),
        ),
      );

  Widget _picture() => Image(
        image: KeptImage.wide(video.picture, 320),
        fit: BoxFit.cover,
        excludeFromSemantics: true,
        errorBuilder: (_, _, _) => const ColoredBox(
          color: Tone.line,
          child: Icon(Icons.play_arrow_rounded, color: Tone.soft),
        ),
      );
}
