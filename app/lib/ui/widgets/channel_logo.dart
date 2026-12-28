import 'package:material_ui/material_ui.dart';

import '../../core/library.dart';
import '../alpha_theme.dart';
import 'trimmed_logo.dart';

/// The logo of a channel, as large as its place allows, or its first letter.
class ChannelLogo extends StatelessWidget {
  const ChannelLogo(
    this.item, {
    super.key,
    required this.letter,
    this.lit = false,
  });

  final LibraryChannel item;

  /// The height of the plate under the first letter.
  final double letter;

  /// On the light tone of the choice: many logos are white, made for a dark
  /// ground, and would vanish.
  final bool lit;

  @override
  Widget build(BuildContext context) {
    final url = item.channel.logoUrl;
    if (url == null || !url.scheme.startsWith('http')) return _initial();
    return Image(
      image: TrimmedLogo('$url'),
      width: double.infinity,
      height: double.infinity,
      fit: BoxFit.contain,
      filterQuality: FilterQuality.medium,
      excludeFromSemantics: true,
      frameBuilder: (_, logo, frame, _) =>
          lit && frame != null ? _onDark(logo) : logo,
      errorBuilder: (_, _, _) => _initial(),
    );
  }

  Widget _initial() => Center(
        child: Container(
          width: letter,
          height: letter,
          alignment: Alignment.center,
          decoration: BoxDecoration(
            color: Tone.raised,
            borderRadius: BorderRadius.circular(letter * 0.16),
          ),
          child: Text(
            item.name.characters.first.toUpperCase(),
            style: TextStyle(
              color: Tone.text,
              fontSize: letter * 0.46,
              fontWeight: FontWeight.w600,
            ),
          ),
        ),
      );

  /// The plate goes past the logo, which neither moves nor shrinks.
  Widget _onDark(Widget logo) => DecoratedBox(
        decoration: BoxDecoration(
          color: Tone.raised,
          borderRadius: BorderRadius.circular(4),
          boxShadow: const [BoxShadow(color: Tone.raised, spreadRadius: 3)],
        ),
        child: logo,
      );
}

/// The same in a line, [size] high.
class ChannelBadge extends StatelessWidget {
  const ChannelBadge(this.item, {super.key, this.size = 40, this.lit = false});

  final LibraryChannel item;
  final double size;
  final bool lit;

  @override
  Widget build(BuildContext context) => SizedBox(
        width: size * 1.7,
        height: size,
        child: ChannelLogo(item, letter: size, lit: lit),
      );
}
